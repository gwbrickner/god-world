extends RefCounted
## Whether a village lives on by itself (#351): who is how old at the end of each year, and how few
## there ever were who could farm or have children.

const GROUPS := {"small": 6, "child": 16, "to 30": 30, "to 50": 50, "to 60": 60, "elder": 1000}

var years := []
var fewest_adults := 1000
var fewest_couples_after_first := 1000
var days_without_young_adults := 0  # nobody between 16 and 50
var died_at := []  # [cause, age, day]
var gone_on := -1  # the day the last one died

var first_days := {}  # building, or "everyone has a home" -> the day of the first one, from 1

var _happened: Dictionary[String, int] = {}
var _couples_ever := false


func _init(world: RefCounted) -> void:
	world.died.connect(_on_died)
	world.happened.connect(_on_happened)


func end_day(world: RefCounted, days_per_year: int) -> void:
	var people: Array = world.entities_of("villager")
	var day: int = world.calendar.days_elapsed(world.tick)
	var adults := people.filter(func(v: RefCounted) -> bool: return v.age >= 16).size()
	var young := people.filter(func(v: RefCounted) -> bool: return v.age >= 16 and v.age < 50)
	fewest_adults = mini(fewest_adults, adults)
	days_without_young_adults += int(young.is_empty())
	var couples := _couples_with_time(world)
	_couples_ever = _couples_ever or couples > 0
	if _couples_ever:
		fewest_couples_after_first = mini(fewest_couples_after_first, couples)
	if people.is_empty() and gone_on < 0:
		gone_on = day
	var homeless := people.any(
		func(v: RefCounted) -> bool: return not world.entities[v.house].shelter.is_empty()
	)
	if not homeless and not people.is_empty() and "everyone has a home" not in first_days:
		first_days["everyone has a home"] = day
	if day % days_per_year == 0:
		_end_year(people, couples, world)


func _on_died(world: RefCounted, one: Dictionary, _mourners: Array) -> void:
	died_at.append([one["cause"], one.get("age", -1), world.calendar.days_elapsed(world.tick)])


func _on_happened(w: RefCounted, one: Dictionary, _memory: String, _heard: Dictionary) -> void:
	_happened[one["kind"]] = _happened.get(one["kind"], 0) + 1
	if one["kind"] in ["built", "first"] and one["where"] in w.entities:
		var building: String = w.entities[one["where"]].building
		if building not in first_days:
			first_days[building] = w.calendar.days_elapsed(w.tick) + 1


func report() -> void:
	for i in years.size():
		print("LIFE year %d: %s" % [i + 1, JSON.stringify(years[i])])
	print(
		(
			"LIFE fewest adults %d, fewest couples after the first %d, days without young adults %d"
			% [fewest_adults, fewest_couples_after_first, days_without_young_adults]
		)
	)
	print("LIFE deaths (cause, age, day): %s" % JSON.stringify(died_at))
	print("LIFE first days: %s" % JSON.stringify(first_days))
	print("LIFE gone on day %d (-1: it lives)" % gone_on)


func _end_year(people: Array, couples: int, world: RefCounted) -> void:
	var year := {"people": people.size()}
	for group: String in GROUPS:
		year[group] = 0
	for villager: RefCounted in people:
		for group: String in GROUPS:
			if villager.age < GROUPS[group]:
				year[group] += 1
				break
	year["couples who can have children"] = couples
	year["days of food"] = snappedf(world.farming.days_of_food(world), 0.1)
	year["fields"] = world.farming.fields(world).size()
	year["trees"] = 0  # wood that still stands
	year["wild food"] = 0  # berries, nuts, mushrooms, fish and shells that nobody took
	for place: RefCounted in world.entities_of("place"):
		if place.resource.get("item") == "wood":
			year["trees"] += int(place.left)
		elif place.resource.get("item") == "food":
			year["wild food"] += int(place.left)
	for kind: String in ["birth", "wedding", "arrival", "cold_house"]:
		year[kind] = _happened.get(kind, 0)
	_happened.clear()
	years.append(year)


static func _couples_with_time(world: RefCounted) -> int:
	var found := 0
	for row: Array in world.relationships.save_stage_rows():
		var older: float = maxf(world.entities[row[0]].age, world.entities[row[1]].age)
		found += int(row[2] == "married" and older < 50)
	return found
