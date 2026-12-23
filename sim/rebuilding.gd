extends RefCounted
## Families rebuild their homes one by one (#535, decision 0060). Nothing changes by itself when a
## new era begins: a family that can afford it, and has somebody who wants it, has its straw roof
## and small windows made new. Builders do it as they do a building site, after every real one, and
## the family lives in it meanwhile. By rule, without a thought. The numbers are `rebuilding` in
## the config.
##
## `rebuild` of a home has what it becomes, `era` and `building`, and the rest as in a `project`
## of a building site: see construction.gd.

const Construction := preload("res://construction.gd")
const Families := preload("res://families.gd")
const Households := preload("res://households.gd")
const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Shelter := preload("res://shelter.gd")
const Villager := preload("res://villager.gd")

const HOUSE := "house"

## Whoever is younger than this wants something new as much as they ever will, and from the other
## age on nobody does. Placeholders.
const YOUNG := 30.0
const TOO_OLD := 65.0

var is_on := true

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["rebuilding"]
	is_on = _rules["on"]


## Every morning at most one family begins.
func step(world: RefCounted) -> void:
	if not is_on or world.routine == null:
		return
	if world.calendar.minute_of_day(world.tick) != world.calendar.MORNING_MINUTE:
		return
	var going_on := 0
	for house: Place in world.entities_of("place"):
		if house.rebuild.is_empty():
			continue
		going_on += 1
		if Households.residents(house, world).is_empty():
			_give_up(house, world)
	if going_on < int(_rules["most_at_once"]) and world.eras.current != Place.FIRST_ERA:
		_begin_one(world)


func _begin_one(world: RefCounted) -> void:
	var best: Place = null
	var strongest: float = _rules["wish_from"]
	for house: Place in Light.homes(world):
		var is_old: bool = house.era != world.eras.current and house.rebuild.is_empty()
		if not is_old or Shelter.is_shelter(house):
			continue
		if world.wealth.of(house, world) < _rules["wealth_from"]:
			continue
		var wish := wish_of(house, world)
		if wish >= strongest and (best == null or wish > strongest):
			best = house
			strongest = wish
	if best != null and _has_material(HOUSE, world):
		_begin(best, HOUSE, world)


## How much the one of them who wants it most wants something new, 0 to 1.
static func wish_of(house: Place, world: RefCounted) -> float:
	var strongest := 0.0
	for villager: Villager in Households.residents(house, world):
		if world.ageing.stage_of(villager) == "child":
			continue
		var likes: float = (villager.traits["driven"] + villager.traits["curious"]) / 2.0
		var age := clampf(villager.age, YOUNG, TOO_OLD)
		strongest = maxf(strongest, likes * remap(age, YOUNG, TOO_OLD, 1.0, 0.0))
	return strongest


## Whether the stores have all of it, and more than what others need: see Construction.spare().
func _has_material(becomes: String, world: RefCounted) -> bool:
	var cost: Dictionary = _rules["costs"][becomes]
	return cost.keys().all(
		func(item: String) -> bool: return Construction.spare(item, world) >= int(cost[item])
	)


func _begin(house: Place, becomes: String, world: RefCounted) -> void:
	house.rebuild = {
		"era": world.eras.current,
		"building": becomes,
		"delivered": {},
		"minutes": 0.0,
		"cost": _rules["costs"][becomes].duplicate(),
		"hours": float(_rules["hours"][becomes]),
		"self_started": true,  # as in a project: nobody ordered it
	}
	world.routine.work.hand_out_again(world)
	var line := "%s began to rebuild their home" % _who(house, world)
	world.happenings.tell("rebuilding", line, _ids(house, world), world, {"where": house.id})


## Nobody lives there any more: what was brought goes back.
static func _give_up(house: Place, world: RefCounted) -> void:
	world.stores.give_back(house, house.rebuild["delivered"], world)
	house.rebuild = {}


## The last stroke of work.
static func finish(house: Place, world: RefCounted) -> void:
	house.era = house.rebuild["era"]
	house.building = house.rebuild["building"]
	var footprint: Dictionary = Construction.kind(house.building)["footprint"]
	house.w = footprint["w"]
	house.d = footprint["d"]
	house.since = world.tick
	house.rebuild = {}
	var line := "%s finished their home, with tiles and glass" % _who(house, world)
	world.happenings.tell("rebuilt", line, _ids(house, world), world, {"where": house.id})
	print("world: %s" % line)


## As `rebuilding` of a house in a snapshot, or {}.
static func describe(house: Place) -> Dictionary:
	if house.rebuild.is_empty():
		return {}
	var done: float = house.rebuild["minutes"] / (house.rebuild["hours"] * 60.0)
	return {
		"era": house.rebuild["era"],
		"building": house.rebuild["building"],
		"progress": clampf(done, 0.0, 1.0),
	}


## "The Holts", by whoever lives there the longest.
static func _who(house: Place, world: RefCounted) -> String:
	var people := Households.residents(house, world)
	if people.is_empty():
		return "The village"
	return "The %s" % Families.plural(people[0].name.get_slice(" ", 1))


static func _ids(house: Place, world: RefCounted) -> Array:
	return (
		Households
		. residents(house, world)
		. map(func(villager: Villager) -> String: return villager.id)
		. slice(0, 10)
	)
