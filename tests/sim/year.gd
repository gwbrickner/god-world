extends SceneTree
## What a hazard does to the village of 15 in big_village.gd, without a model (Living world,
## decision 0046). Not a test: it takes minutes. Run it with the hazard on and off.
##
##   godot --headless --path sim -s <this file> -- <game years> '<changes to the config>'
##       [<any word, for other luck> [<villagers, 15 without it> [<days of food> [<fields>]]]]
## With the word `life` at the very end, they get older, die of old age, marry and have children as
## in the real config, with matchmaker.gd choosing in place of the model.
## Then the first year also has a DAY line for each day (day_book.gd).
## With days of food to start with, they also have fields, as if they had been here for a while.
##
## The last line starts with DATA and has the result as JSON, for infra/phase75_check.py.
## The changes are JSON, like '{"accidents": {"on": false}}'.

const DAY := 1440
const DAYS_PER_YEAR := 40
const DAYS_PER_SEASON := 10
const PEOPLE_PER_FIELD := 2  # unless a number of fields is given

var _at_first := 0
var _deaths: Dictionary[String, int] = {}
var _events: Dictionary[String, int] = {}
var _outbreaks := 0
var _land: Dictionary[String, int] = {}
var _last_tick := -1
var _size := []  # at the end of each season: [people, fields]
var _wealth := []  # at the end of each year: the richest home as so many times the middle one
var _born_into_debt := 0
var _happened: Dictionary[String, int] = {}  # kind of happening -> how often


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var lives := args[args.size() - 1] == "life"
	if lives:
		args.resize(args.size() - 1)
	var years := args[0].to_float()
	var changes: Dictionary = JSON.parse_string(args[1]) if args.size() > 1 else {}
	# Loaded here because it isn't part of the project folder.
	var here: String = get_script().resource_path.get_base_dir()
	var village: RefCounted = load(here.path_join("big_village.gd")).new(
		changes,
		args[2] if args.size() > 2 else "big village",
		args[3].to_int() if args.size() > 3 else 15,
		lives
	)
	var world: RefCounted = village.world
	_at_first = world.entities_of("villager").size()
	if args.size() > 4:
		var fields: int = args[5].to_int() if args.size() > 5 else _at_first / PEOPLE_PER_FIELD
		_stock_up(args[4].to_float(), fields, world)
	world.died.connect(
		func(_w: RefCounted, one: Dictionary, _m: Array) -> void: _add(_deaths, one["cause"])
	)
	if world.has_signal("was_hurt"):
		world.was_hurt.connect(func(_w: RefCounted, _v: RefCounted) -> void: _add(_events, "hurt"))
	world.happened.connect(
		func(_w: RefCounted, one: Dictionary, _s: String, _h: Dictionary) -> void:
			_add(_happened, one["kind"])
	)
	world.child_born.connect(
		func(w: RefCounted, child: RefCounted) -> void:
			_born_into_debt += int(_has_work_debt(child.house, w))
	)
	var books: RefCounted = load(here.path_join("food_books.gd")).new(village.config)
	books.take_over(world)
	if lives:
		books.day_book = load(here.path_join("day_book.gd")).new()
	var society: RefCounted = load(here.path_join("society.gd")).new(world)
	var matchmaker: RefCounted = load(here.path_join("matchmaker.gd")).new()
	var life: RefCounted = load(here.path_join("life_books.gd")).new(world)
	var tech_books: RefCounted = load(here.path_join("tech_books.gd")).new(world)
	var gifts_a_day := int(changes.get("favor", {}).get("gifts_a_day", 0))
	var helper: RefCounted = load(here.path_join("helping_god.gd")).new(world, gifts_a_day)
	var food := []
	var was_outbreak := false
	var most_tired := 0.0
	var away := 0
	var sick := {}
	var diets := {}
	var stepping := 0  # microseconds in ticks, without the counting here
	while world.tick < years * DAYS_PER_YEAR * DAY:
		var before := Time.get_ticks_usec()
		world.step()
		stepping += Time.get_ticks_usec() - before
		if lives:
			books.day_book.step(world)
		if world.calendar.minute_of_day(world.tick) != 0:
			continue
		village.hold_ages()
		books.end_day(world)
		life.end_day(world, DAYS_PER_YEAR)
		if lives:
			books.day_book.end_day(world)
			matchmaker.morning(world)
		if world.calendar.days_elapsed(world.tick) % DAYS_PER_SEASON == 0:
			var people: int = world.entities_of("villager").size()
			_size.append([people, world.farming.fields(world).size()])
		if world.calendar.days_elapsed(world.tick) % DAYS_PER_YEAR == 0:
			_wealth.append(_most_wealth(world))
		society.count(world, world.chronicle.lines_since(_last_tick, 100))
		for line: String in world.chronicle.lines_since(_last_tick, 100):
			if "Too much" in line or "recovered" in line or "seed" in line:
				_add(_land, line)
		_last_tick = world.tick
		_outbreaks += int(world.sickness.is_outbreak and not was_outbreak)
		was_outbreak = world.sickness.is_outbreak
		food.append(world.farming.days_of_food(world))
		for villager: RefCounted in world.entities_of("villager"):
			most_tired = maxf(
				most_tired, villager.get("tiredness") if "tiredness" in villager else 0.0
			)
			away += int(world.ageing.stays_home(villager))
			if villager.sick_until > 0 and villager.id not in sick:
				_add(_events, "sick")
				sick[villager.id] = true
			elif villager.sick_until == 0:
				sick.erase(villager.id)
			var diet: String = world.diet.kind_of(villager, world)
			diets[diet] = diets.get(diet, 0) + 1
	var sorted := food.duplicate()
	sorted.sort()
	print("RESULT %s %s" % [JSON.stringify(changes), world.world_id])
	print(
		(
			"  villagers: %d -> %d, deaths %s"
			% [_at_first, world.entities_of("villager").size(), _deaths]
		)
	)
	print(
		(
			"  days of food: lowest %.1f, middle %.1f, at the end %.1f"
			% [sorted[0], sorted[sorted.size() / 2], food[-1]]
		)
	)
	var years_low := []
	for first in range(0, food.size(), DAYS_PER_YEAR):
		years_low.append(snappedf(food.slice(first, first + DAYS_PER_YEAR).min(), 0.1))
	print("  lowest days of food in each year: %s" % [years_low])
	print("  hazards: %s, most tired %.2f" % [_events, most_tired])
	print("  days in bed or too small to leave home, all together: %d" % away)
	print(
		(
			"  food made %d, used %d"
			% [world.stores.made.get("food", 0), world.stores.used.get("food", 0)]
		)
	)
	print("  diets, in villager days: %s" % [diets])
	print("  outbreaks: %d" % _outbreaks)
	print("  land: %s" % [_land])
	print(
		(
			"  fields now %d, seed for %d (-1: enough)"
			% [world.farming.fields(world).size(), world.farming.fields_with_seed]
		)
	)
	for i in books.years.size():
		if books.years[i].size() > 0:
			print("  food, year %d: %s" % [i + 1, JSON.stringify(books.years[i])])
	society.report(world)
	life.report()
	var data := {
		"seed": world.world_id,
		"years": years,
		"changes": changes,
		"people": [_at_first, world.entities_of("villager").size()],
		"deaths": _deaths,
		"lowest_food": years_low,
		"people_and_fields": _size,
		"food_books":
		books.years.filter(func(year: Dictionary) -> bool: return not year.is_empty()),
		"wealth": _wealth,
		"born_into_debt": _born_into_debt,
		"happened": _happened,
		"life": life.years,
		"first_days": life.first_days,
		"techs": tech_books.learned(world),
		"tech_years": tech_books.years,
		"techs_under_way": tech_books.under_way(world),
		"help": helper.report(),
		"open_farewells": world.farewells.save_state(),
		"longest_ill": _longest_ill(world),
		"animals": _animals(world),
		"ms_per_tick": snappedf(stepping / 1000.0 / world.tick, 0.001),
	}
	print("DATA %s" % JSON.stringify(data))
	quit()


## For how many minutes the one who's been ill the longest should have been well or gone.
static func _longest_ill(world: RefCounted) -> int:
	var longest := 0
	for villager: RefCounted in world.entities_of("villager"):
		if villager.ill_until > 0:
			longest = maxi(longest, world.tick - villager.ill_until)
	return longest


static func _most_wealth(world: RefCounted) -> float:
	var found: Array = world.wealth.all(world)  # the poorest first
	var middle: float = world.wealth.middle(found)
	return snappedf(found[-1][0] / middle, 0.1) if middle > 0.0 else 0.0


## Whether anyone in a house has work to do for someone else.
static func _has_work_debt(house: String, world: RefCounted) -> bool:
	return world.debts.loans.any(
		func(loan: Dictionary) -> bool:
			var debtor: RefCounted = world.entities.get(loan["debtor"])
			return debtor != null and debtor.house == house and loan["days"] > 0
	)


static func _animals(world: RefCounted) -> int:
	return world.animals.count_all(world) + world.entities_of("animal").size()


## As if they had been here for a while: a village doesn't get this big in a day, so it also has
## the fields it would have put up by then.
static func _stock_up(days: float, fields: int, world: RefCounted) -> void:
	var building: GDScript = load("res://construction.gd")
	# Only about 15 fit around the store, so the others go near any other place, as villagers do it.
	for near: RefCounted in [world.entities["food_store"]] + world.entities_of("place"):
		while world.farming.fields(world).size() < fields:
			var spot: Vector2 = building.find_site("field", near, world)
			if not spot.is_finite():
				break
			building.begin("field", spot, world).finish(building.kind("field")["place"])
	assert(world.farming.fields(world).size() == fields, "no room for so many fields")
	var more := roundi(maxf(days - world.farming.days_of_food(world), 0.0) * _eaten_a_day(world))
	for counts: Dictionary in [world.entities["food_store"].stock, world.stores.made]:
		counts["food"] = counts.get("food", 0) + more


static func _eaten_a_day(world: RefCounted) -> float:
	var there: int = world.stores.totals(world).get("food", 0)
	return there / maxf(world.farming.days_of_food(world), 0.01)


static func _add(to: Dictionary, what: String) -> void:
	to[what] = to.get(what, 0) + 1
