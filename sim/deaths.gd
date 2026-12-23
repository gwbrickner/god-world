extends RefCounted
## How lives end, and what comes after (decisions 0039 and 0040): hunger that goes on for
## days, or old age (see ageing.gd). The village buries them the next morning, and whoever
## was close to them mourns for some days.
##
## The dead aren't entities anymore, so that nothing in the world can be about them by
## mistake. Each is a Dictionary, and that's also how it's saved: `id`, `name`, `family`,
## `parents`, `partner` ("" for none), `age`, `birth_tick`, `tick`, `cause`, `trade` (new in #533),
## `funeral_tick`, and from the beginning of their funeral `x` and `z`, their grave. `is_open` is
## true until the funeral is over (#470).

const Ageing := preload("res://ageing.gd")
const Families := preload("res://families.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const OLD_AGE := "old_age"
const HUNGER := "hunger"

## How each cause reads in "Hanne died of hunger at 34".
const SICKNESS := "sickness"
const STRUCK := "struck"  # by the god (punishments.gd)
const CAUSE_WORDS := {
	OLD_AGE: "died of old age",
	HUNGER: "died of hunger",
	SICKNESS: "died of sickness",
	STRUCK: "was struck by lightning"
}

## Where the village comes together, and buries its dead.
const MEETING_PLACE := "well"

## Everyone who likes someone this much mourns them, and so does their family.
const CLOSE_FRIENDS := 0.6

const MINUTES_PER_DAY := 1440

## Graves stand in circles around the meeting place, in meters.
const FIRST_CIRCLE := 6.0
const GRAVE_GAP := 2.0
const CIRCLES := 12

## People stand around a grave in rings, in meters.
const FIRST_RING := 1.5
const RING_GAP := 0.8
const RINGS := 4

## So many minutes before a funeral the grave is dug, and everybody sets off.
const COMES_EARLY := 15

## All of them, in the order they died.
var dead: Array[Dictionary] = []

## The few of them who aren't buried yet, so that a tick doesn't have to go through everyone
## who ever died.
var _waiting: Array[Dictionary] = []

var _rules: Dictionary
var _funeral_minute := 0


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["death"]
	var start: String = config["work_hours"]["start"]
	_funeral_minute = int(start.get_slice(":", 0)) * 60 + int(start.get_slice(":", 1))


## Once a tick.
func step(world: RefCounted) -> void:
	for villager: Villager in world.entities_of("villager"):
		_starve(villager, world)
		for name: String in villager.mourning.keys():
			if world.tick >= villager.mourning[name]:
				villager.mourning.erase(name)
	for villager: Villager in world.entities_of("villager"):
		if villager.is_dying:
			die(villager, OLD_AGE, world)
		elif villager.is_starving and _hungry_for(villager, world) >= _days("sick_days", true):
			die(villager, HUNGER, world)
	for one in _waiting.duplicate():
		if world.tick + COMES_EARLY >= one["funeral_tick"] and "x" not in one:
			_dig_grave(one, world)
			one["is_open"] = true
		if world.tick >= one["funeral_tick"] + int(_rules["funeral_minutes"]):
			one.erase("is_open")
			var line := "The village buried %s" % one["name"]
			world.happenings.tell("burial", line, [one["id"]], world)
			_waiting.erase(one)


## Whoever is being buried right now, or in the next `ahead` minutes.
func funeral_of(world: RefCounted, ahead := 0) -> Array:
	return _waiting.filter(
		func(one: Dictionary) -> bool: return world.tick + ahead >= one["funeral_tick"]
	)


## Everybody comes to the grave and stands around it. Returns false if there's no way there.
func gather(villager: Villager, world: RefCounted) -> bool:
	for one: Dictionary in funeral_of(world, COMES_EARLY):
		if "x" not in one:
			continue
		for ring in RINGS:
			var away := FIRST_RING + ring * RING_GAP
			if villager.walk_beside(Vector2(one["x"], one["z"]), away, world):
				return true
	return false


## As `funeral` in a snapshot, from when people set off, or {}.
func describe_funeral(world: RefCounted) -> Dictionary:
	for one: Dictionary in funeral_of(world, COMES_EARLY):
		var until: int = one["funeral_tick"] + int(_rules["funeral_minutes"])
		return {"villager_id": one["id"], "until_tick": until}
	return {}


func count_buried() -> int:
	return dead.size() - _waiting.size()


## Everybody who has a grave, also while their funeral goes on.
func buried() -> Array:
	return dead.filter(func(one: Dictionary) -> bool: return "x" in one)


## One of the dead, or {}.
func find(id: String) -> Dictionary:
	for one in dead:
		if one["id"] == id:
			return one
	return {}


## Whom one of the dead was married to when they died, or until that one died before them. "" for
## nobody.
func partner_of(one: Dictionary) -> String:
	if not one["partner"].is_empty():
		return one["partner"]
	for i in range(dead.size() - 1, -1, -1):
		if dead[i]["partner"] == one["id"]:
			return dead[i]["id"]
	return ""


func save_rows() -> Array:
	return dead.duplicate(true)


func load_rows(rows: Array) -> void:
	dead.clear()
	_waiting.clear()
	for row: Dictionary in rows:
		var one := row.duplicate(true)
		for field: String in ["age", "birth_tick", "tick", "funeral_tick"]:
			one[field] = int(one[field])
		if "x" in one:  # as 32-bit floats, see entity.gd
			var spot := Vector2(one["x"], one["z"])
			one["x"] = spot.x
			one["z"] = spot.y
		if "x" not in one or one.get("is_open", false):  # is_open: new in #470
			_waiting.append(one)
		dead.append(one)


## Hunger at 0 for days makes them sick, until they eat.
func _starve(villager: Villager, world: RefCounted) -> void:
	if villager.needs.get("hunger", 1.0) > 0.0:
		if villager.is_starving:
			villager.is_starving = false
			world.requests.close_help(villager.id, world.requests.FOOD)
		villager.starving_since = -1
		return
	if villager.starving_since == -1:
		villager.starving_since = world.tick
	if not villager.is_starving and _hungry_for(villager, world) >= _days("starving_days"):
		Ageing.take_to_bed(villager, world)
		villager.is_starving = true
		world.requests.ask_for_help(villager, world.requests.FOOD, world)


func _hungry_for(villager: Villager, world: RefCounted) -> int:
	return world.tick - villager.starving_since


## In minutes. With `is_after_starving`, counted from when their hunger was first at 0.
func _days(rule: String, is_after_starving := false) -> int:
	var days: float = _rules[rule] + (_rules["starving_days"] if is_after_starving else 0.0)
	return roundi(days * MINUTES_PER_DAY)


## `cause` is one of CAUSE_WORDS.
func die(villager: Villager, cause: String, world: RefCounted) -> void:
	Ageing.take_to_bed(villager, world)
	var minute: int = world.calendar.minute_of_day(world.tick)
	var wait := posmod(_funeral_minute - minute - 1, MINUTES_PER_DAY) + 1
	var one := {
		"id": villager.id,
		"name": villager.name,
		"family": villager.family,
		"parents": villager.parents.duplicate(),
		"partner": "",
		"age": floori(villager.age),
		"birth_tick": villager.birth_tick,
		"tick": world.tick,
		"cause": cause,
		"trade": villager.trade,
		"funeral_tick": world.tick + wait,
	}
	if world.relationships.stage_of(villager.id) == world.relationships.MARRIED:
		one["partner"] = world.relationships.partner_of(villager.id)
	var mourners := _close_to(villager, world)
	world.stores.leave_everything(villager, world)
	for what: String in [world.requests.FOOD, world.requests.CARE]:
		world.requests.close_help(villager.id, what)
	world.requests.forget(villager.id)
	world.courting.forget(villager.id)
	world.relationships.set_stage(villager.id, world.relationships.partner_of(villager.id), "")
	world.relationships.forget(villager.id)
	world.feuds.forget(villager.id)
	world.planting.forget(villager.id)
	world.entities.erase(villager.id)
	dead.append(one)
	_waiting.append(one)
	for other: Villager in world.entities_of("villager"):
		_let_go_of(villager.id, other)
	for mourner: Villager in mourners:
		mourner.mourning[villager.name] = world.tick + _days("mourning_days")
	for child: Villager in world.entities_of("villager"):
		if villager.id in child.parents and world.ageing.stage_of(child) == "child":
			child.house = Families.home_for(child, world)
	world.died.emit(world, one, mourners)
	var line := "%s %s at %d" % [one["name"], CAUSE_WORDS[cause], one["age"]]
	var where := villager.house if villager.place.is_empty() else villager.place
	var from := "god" if cause == STRUCK else "nature"
	var more := {"where": where, "cause": from, "them": mourners}
	world.happenings.tell("death", line, [one["id"]], world, more)
	world.belongings.tell_the_news(world)


## Family, and close friends.
func _close_to(villager: Villager, world: RefCounted) -> Array:
	var kin := Families.kin(villager, world).map(
		func(one: Dictionary) -> String: return one["villager_id"]
	)
	return world.entities_of("villager").filter(
		func(other: Villager) -> bool:
			if other == villager:
				return false
			return other.id in kin or world.relationships.score(villager, other) >= CLOSE_FRIENDS
	)


## Nobody goes looking for them anymore.
static func _let_go_of(id: String, other: Villager) -> void:
	other.goals = other.goals.filter(
		func(goal: Dictionary) -> bool: return goal["target"] == null or goal["target"] != id
	)
	if other.order.get("target") == id:
		other.order = {}
		other.activity = "idle"


## A grave of their own near the meeting place, clear of buildings and other graves.
func _dig_grave(one: Dictionary, world: RefCounted) -> void:
	var place := world.entities.get(MEETING_PLACE) as Place
	var center := Vector2.ZERO if place == null else place.position
	for circle in CIRCLES:
		var first := maxf(FIRST_CIRCLE, world.self_build.square + GRAVE_GAP)  # outside the square
		var radius := first + circle * GRAVE_GAP
		var count := floori(TAU * radius / GRAVE_GAP)
		for i in count:
			var at := center + Vector2.from_angle(TAU * i / count) * radius
			if _is_free(at, world):
				one["x"] = at.x
				one["z"] = at.y
				return
	one["x"] = center.x  # no room anywhere
	one["z"] = center.y


func _is_free(at: Vector2, world: RefCounted) -> bool:
	if world.terraform.has_stream(at, GRAVE_GAP, world):
		return false
	return world.can_stand_on(at) and not has_grave(at, GRAVE_GAP * 0.9)


## Whether anyone is buried within so many meters. Nothing gets built there.
func has_grave(at: Vector2, within: float) -> bool:
	return buried().any(
		func(one: Dictionary) -> bool: return at.distance_to(Vector2(one["x"], one["z"])) < within
	)
