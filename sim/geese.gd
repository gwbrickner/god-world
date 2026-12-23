extends RefCounted
## The goose mafia (#347): one wild flock that visits the village once a day and takes one small
## thing. It all ends up in a nest somewhere quiet. Every season that nobody finds it they get
## bolder. Whoever comes by the nest finds everything, and the flock stays away for a while.
## They never take the last food. Once they stole a few times, a farmer waits for them at the
## store, and they turn back. The numbers are `geese` in the config.

const Ageing := preload("res://ageing.gd")
const Animal := preload("res://animal.gd")
const Farming := preload("res://farming.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Tide := preload("res://tide.gd")
const Villager := preload("res://villager.gd")

## A task (see work.gd).
const GUARD := "guard_store"

const FOOD := "food"
const TOOL := "tool"
const OIL := "lamp_oil"

const MINUTES_PER_HOUR := 60
const VISIT_FROM := 9
const VISIT_HOURS := 8

## The nest is at least this far from every place, in metres, and this often tried.
const NEST_APART := 6.0
const RING := 1.2  # how far the flock stands from its middle
const NEST_TRIES := 60

## Thefts are forgotten after this many days.
const REMEMBERED := 10

const WORDS := {FOOD: "a basket of food", TOOL: "a tool", OIL: "a jar of lamp oil"}

var is_on := true

var nest := Vector2.INF
var stash: Dictionary = {}  # item -> how many
var treasures: Array = []  # [whose, what]
var since_day := 0  # when they began to use this nest
var calm_until := 0  # they stay away until this day
var visiting := ""  # the store that they're at right now
var theft_days: Array[int] = []

var _told_season := -1  # when the village last heard that they were chased away
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["geese"]
	is_on = _rules["on"]


static func flock(world: RefCounted) -> Array:
	return world.entities_of("animal").filter(
		func(animal: Animal) -> bool: return animal.species == Animal.GOOSE
	)


## Once a tick. Everything happens on the hour.
func step(world: RefCounted) -> void:
	if not is_on or world.routine == null or world.tick % MINUTES_PER_HOUR != 0:
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	if nest == Vector2.INF:
		_settle_down(today, world)
		return
	_may_be_found(today, world)
	if today < calm_until:
		return
	var hour: int = world.calendar.minute_of_day(world.tick) / MINUTES_PER_HOUR
	var visit := VISIT_FROM + floori(_roll("visit %d" % today, world) * VISIT_HOURS)
	if hour == visit:
		var target := _whom_to_visit(today, world)
		if target != null:
			visiting = target.id
			_all_go(target.position + Vector2(target.radius + 1.5, 0), world)
	elif hour == visit + 1:
		if not _is_chased_off(world):
			_steal(today, world)
		visiting = ""
		_all_go(nest, world)


func _roll(about: String, world: RefCounted) -> float:
	return Ageing.roll("geese", about, world)


## Somewhere on the island that's away from every place, but not out of reach.
func _settle_down(today: int, world: RefCounted) -> void:
	var middle: Array = world.entities_of("place")
	if middle.is_empty():
		return
	for i in NEST_TRIES:
		var turn := _roll("nest turn %d %d" % [today, i], world) * TAU
		var far: float = lerpf(0.45, 0.85, _roll("nest far %d %d" % [today, i], world))
		var spot: Vector2 = Vector2.from_angle(turn) * far * world.island_radius
		var is_quiet: bool = middle.all(
			func(place: Place) -> bool:
				return spot.distance_to(place.position) > place.room() + NEST_APART
		)
		if (
			is_quiet
			and world.can_stand_on(spot)
			and not world.find_path(spot, world.spots_at(middle[0].id)[0]).is_empty()
		):
			nest = spot
			since_day = today
			break
	if nest != Vector2.INF and flock(world).is_empty():
		_hatch(world)


func _hatch(world: RefCounted) -> void:
	var size: Array = _rules["flock"]
	var count := roundi(lerpf(size[0], size[1], _roll("flock", world)))
	for i in count:
		var goose: Animal = world.spawn("animal", "goose_%d" % (i + 1))
		goose.species = Animal.GOOSE
		goose.position = _beside(nest, i, count, world)


func _all_go(spot: Vector2, world: RefCounted) -> void:
	var birds := flock(world)
	for i in birds.size():
		var own := _beside(spot, i, birds.size(), world)
		birds[i].go_to(own, world)
		if not birds[i].is_walking() and birds[i].position != own:
			birds[i].go_to(spot, world)  # no way to its own spot, but one to where the others are


## In a ring, so that they don't all stand on one point.
static func _beside(spot: Vector2, i: int, count: int, world: RefCounted) -> Vector2:
	var beside := spot + Vector2.from_angle(TAU * i / count) * RING
	return beside if world.can_stand_on(beside) else spot


## A store with something to take.
func _whom_to_visit(today: int, world: RefCounted) -> Place:
	var stores: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return place.is_store and not _loot(place, world).is_empty()
	)
	if stores.is_empty():
		return null
	return stores[floori(_roll("store %d" % today, world) * stores.size())]


## What they could take there: never the last food, or the last tool.
func _loot(store: Place, world: RefCounted) -> Array:
	var found := []
	if Farming.days_of_food(world) >= _rules["food_from_days"]:
		if world.stores.available(store.id, FOOD, world) > 0:
			found.append(FOOD)
	if world.stores.available(store.id, TOOL, world) > 1:
		found.append(TOOL)
	if world.stores.available(store.id, OIL, world) > 0:
		found.append(OIL)
	return found


## One thing a day, and one more for every season that nobody found the nest.
func things_today(today: int) -> int:
	var bolder := (today - since_day) / int(_rules["bolder_after_days"])
	return mini(int(_rules["things_a_day"]) + bolder, int(_rules["most_a_day"]))


func _steal(today: int, world: RefCounted) -> void:
	var store := world.entities.get(visiting) as Place
	var taken := PackedStringArray()
	for i in things_today(today):
		var from_someone: bool = (
			_roll("whose %d %d" % [today, i], world) < _rules["treasure_chance"]
		)
		if from_someone and _take_treasure(today, taken, world):
			continue
		var loot: Array = [] if store == null else _loot(store, world)
		if loot.is_empty():
			break
		var item: String = loot[floori(_roll("what %d %d" % [today, i], world) * loot.size())]
		world.stores.use(store, item, 1)  # until someone finds the nest
		stash[item] = stash.get(item, 0) + 1
		taken.append(WORDS[item])
	if not taken.is_empty():
		theft_days.append(today)
	if taken.is_empty() or _roll("told %d" % today, world) >= _rules["told_chance"]:
		return
	var line := "The geese made off with %s" % _list(taken)
	world.happenings.tell("geese", line, [], world)


## For a farmer, once it happened too often: the geese are here, and somebody has to go. {} if not.
func task_for(villager: Villager, world: RefCounted) -> Dictionary:
	if visiting.is_empty() or villager.job != Jobs.farmer():
		return {}
	var today: int = world.calendar.days_elapsed(world.tick)
	theft_days = theft_days.filter(func(day: int) -> bool: return today - day < REMEMBERED)
	if theft_days.size() < int(_rules["guard_after"]) or _guard(world) != null:
		return {}
	return {"id": GUARD, "target": visiting, "minutes": 0}


## One tick of it. Returns false once the geese are gone, or the day is over.
func step_work(villager: Villager, task: Dictionary, is_time_up: bool, world: RefCounted) -> bool:
	if is_time_up or visiting != task["target"]:
		return false
	return villager.place == visiting or villager.walk_to(visiting, world)


func _guard(world: RefCounted) -> Villager:
	for villager: Villager in world.entities_of("villager"):
		if villager.task.get("id") == GUARD:
			return villager
	return null


func _is_chased_off(world: RefCounted) -> bool:
	var guard := _guard(world)
	if guard == null or guard.place != visiting or guard.is_walking():
		return false
	var season: int = world.calendar.seasons_elapsed(world.tick)
	if season != _told_season:  # it happens every few days, and that isn't news
		_told_season = season
		var line := "%s chased the geese away from the store" % guard.name.get_slice(" ", 0)
		world.happenings.tell("geese_chased", line, [guard.id], world)
	return true


func _take_treasure(today: int, taken: PackedStringArray, world: RefCounted) -> bool:
	var rich: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return not villager.treasures.is_empty()
	)
	if rich.is_empty():
		return false
	var victim: Villager = rich[floori(_roll("victim %d" % today, world) * rich.size())]
	var what: String = victim.treasures.pop_back()
	treasures.append([victim.id, what])
	taken.append("what %s found on the beach: %s" % [victim.name.get_slice(" ", 0), what])
	return true


static func _list(things: PackedStringArray) -> String:
	if things.size() < 2:
		return "" if things.is_empty() else things[0]
	return "%s and %s" % [", ".join(things.slice(0, -1)), things[-1]]


## Someone comes by. Everything goes back to where it belongs.
func _may_be_found(today: int, world: RefCounted) -> void:
	if stash.is_empty() and treasures.is_empty():
		return
	for villager: Villager in world.entities_of("villager"):
		if villager.position.distance_to(nest) > _rules["found_within"]:
			continue
		if world.ageing.stays_home(villager):
			continue
		_give_back(villager, world)
		calm_until = today + int(_rules["calm_days"])
		nest = Vector2.INF  # they find another one
		return


func _give_back(finder: Villager, world: RefCounted) -> void:
	var things := PackedStringArray()
	for item: String in stash:
		var plural: String = {FOOD: "baskets of food", TOOL: "tools", OIL: "jars of lamp oil"}[item]
		things.append(WORDS[item] if stash[item] == 1 else "%d %s" % [stash[item], plural])
	world.stores.give_back(finder, stash, world)
	for row: Array in treasures:
		var whose := world.entities.get(row[0]) as Villager
		Tide.keep(finder if whose == null else whose, row[1])
		things.append(row[1])
	stash.clear()
	treasures.clear()
	var line := "%s found the geese's nest: %s" % [finder.name.get_slice(" ", 0), _list(things)]
	world.happenings.tell("nest_found", line, [finder.id], world)


func save_state() -> Dictionary:
	return {
		"nest": [] if nest == Vector2.INF else [nest.x, nest.y],
		"stash": stash.duplicate(),
		"treasures": treasures.duplicate(true),
		"since_day": since_day,
		"calm_until": calm_until,
		"visiting": visiting,
		"theft_days": theft_days.duplicate(),
		"told_season": _told_season,
	}


func load_state(saved: Dictionary) -> void:
	var spot: Array = saved.get("nest", [])
	nest = Vector2.INF if spot.is_empty() else Vector2(spot[0], spot[1])
	stash.clear()
	for item: String in saved.get("stash", {}):
		stash[item] = int(saved["stash"][item])
	treasures = saved.get("treasures", []).duplicate(true)
	since_day = int(saved.get("since_day", 0))
	calm_until = int(saved.get("calm_until", 0))
	_told_season = int(saved.get("told_season", -1))  # new in #494
	visiting = saved.get("visiting", "")  # these two: new in #351
	theft_days.assign(saved.get("theft_days", []).map(func(day: float) -> int: return int(day)))
