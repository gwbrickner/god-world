extends RefCounted
## How children come into the world (decision 0040). A married couple with a free bed at home
## can start one, if the village has the food for it. The parents name it in a morning plan
## while they're expecting, so it costs no thought of its own.
##
## A child on the way is a Dictionary, and that's also how it's saved: `parents` (two ids),
## `due_tick`, `name` ("" until they have picked one), `house`, `traits`, `family` and
## `surname`. It's all there from the start, so the child also comes if a parent dies.

const Content := preload("res://content.gd")
const Families := preload("res://families.gd")
const Households := preload("res://households.gd")
const Looks := preload("res://looks.gd")
const Place := preload("res://place.gd")
const Traits := preload("res://traits.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

const MINUTES_PER_DAY := 1440

## All of them, the first to be born first.
var on_the_way: Array[Dictionary] = []

var _rules: Dictionary

## Every first name a child can get.
var _names: Array = []


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["births"]
	_names = Content.load_object("names", "first")["names"]


## Once a tick.
func step(world: RefCounted) -> void:
	for child: Dictionary in on_the_way.duplicate():
		if world.tick >= child["due_tick"]:
			on_the_way.erase(child)
			_be_born(child, world)
	if world.calendar.minute_of_day(world.tick) == 0:
		for couple: Array in Households.couples(world):
			_maybe_start(couple[0], couple[1], world)


## The child a villager is expecting, or {}.
func expected_by(villager: Villager) -> Dictionary:
	for child in on_the_way:
		if villager.id in child["parents"]:
			return child
	return {}


## As `expecting` in the messages to clients, or {}.
func describe(villager: Villager) -> Dictionary:
	var child := expected_by(villager)
	if child.is_empty():
		return {}
	var other: String = child["parents"][int(child["parents"][0] == villager.id)]
	return {"partner": other, "due_tick": child["due_tick"]}


## The names a parent can choose from this morning. Empty if there's nothing to name. Always
## the same ones for a child, except for those that somebody else got in the meantime.
func names_for(villager: Villager, world: RefCounted) -> Array:
	var child := expected_by(villager)
	if child.is_empty() or not child["name"].is_empty():
		return []
	return _free_names(child, world).slice(0, int(_rules["names_offered"]))


## Returns whether the child has this name now.
func choose_name(villager: Villager, name: String, world: RefCounted) -> bool:
	if name not in names_for(villager, world):
		return false
	expected_by(villager)["name"] = name
	return true


func save_rows() -> Array:
	return on_the_way.duplicate(true)


func load_rows(rows: Array) -> void:
	on_the_way.clear()
	for row: Dictionary in rows:
		var child := row.duplicate(true)
		child["due_tick"] = int(child["due_tick"])
		on_the_way.append(child)


func _maybe_start(a: Villager, b: Villager, world: RefCounted) -> void:
	if not _can_start(a, b, world):
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	if (
		world.ageing.roll(a.id, "child with %s %d" % [b.id, today], world)
		>= _rules["chance_per_day"]
	):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s %s %s %d" % [world.world_id, a.id, b.id, world.tick]).hash()
	var named_after := _whose_name(a, b, world)
	(
		on_the_way
		. append(
			{
				"parents": [a.id, b.id],
				"due_tick": world.tick + roundi(_rules["days"] * MINUTES_PER_DAY),
				"name": "",
				"house": a.house,
				"traits": Traits.inherit(a.traits, b.traits, rng),
				"family": named_after.family,
				"surname":
				named_after.name.get_slice(" ", named_after.name.get_slice_count(" ") - 1),
			}
		)
	)
	world.child_expected.emit(world, a, b)
	var names := [Wording.name_of(a, world), Wording.name_of(b, world)]
	var line := "%s and %s are expecting a child" % names
	world.happenings.tell("expecting", line, [a.id, b.id], world)


## Whether these two could still have a child, going by their age.
func are_young_enough(a: Villager, b: Villager) -> bool:
	return maxf(a.age, b.age) < _rules["max_parent_age"]


func _can_start(a: Villager, b: Villager, world: RefCounted) -> bool:
	if a.house != b.house or a.house not in world.entities or world.routine == null:
		return false
	for parent: Villager in [a, b]:
		if parent.is_ill or parent.age >= _rules["max_parent_age"]:
			return false
	if not expected_by(a).is_empty() or not expected_by(b).is_empty():
		return false
	if world.entities_of("villager").size() + on_the_way.size() >= int(_rules["max_villagers"]):
		return false
	if free_beds(world.entities[a.house], world) < 1:
		return false
	var has_food: bool = world.farming.days_of_food(world) >= _rules["min_food_days"]
	return has_food and world.food_year.has_room_for(1, world)


## Without those that a child on the way will need.
## The most villagers the village grows to.
func most_villagers() -> int:
	return int(_rules["max_villagers"])


## A first name that nobody alive has.
func unused_name(about: String, world: RefCounted) -> String:
	return (_free_names({"parents": [], "due_tick": world.tick, "name": about}, world) + _names)[0]


## How many more people a house has room for, with the children on the way.
func free_beds(house: Place, world: RefCounted) -> int:
	if not house.shelter.is_empty():
		return 0  # nobody moves into a wreck, and no child is born there
	var taken := Households.residents(house, world).size()
	for child in on_the_way:
		taken += int(child["house"] == house.id)
	return Families.beds_in(house) - taken


## The parent whose family the house belongs to, such as a Holt in the Holt house. In any
## other house it's the older one, so that brothers and sisters have the same name.
static func _whose_name(a: Villager, b: Villager, world: RefCounted) -> Villager:
	for parent: Villager in [a, b]:
		if world.entities[a.house].label.to_lower().begins_with("%s " % parent.family):
			return parent
	return b if b.birth_tick < a.birth_tick else a


## The ones that nobody alive has and no other child on the way will get, in an order that
## depends on the child.
func _free_names(child: Dictionary, world: RefCounted) -> Array:
	var taken := on_the_way.map(func(other: Dictionary) -> String: return other["name"])
	for villager: Villager in world.entities_of("villager"):
		taken.append(villager.name.get_slice(" ", 0))
	var free := _names.filter(func(name: String) -> bool: return name not in taken)
	var rank := {}
	for name: String in free:
		rank[name] = (
			("%s %s %d %s" % [world.world_id, child["parents"], child["due_tick"], name]).md5_text()
		)
	free.sort_custom(func(x: String, y: String) -> bool: return rank[x] < rank[y])
	return free


func _be_born(child: Dictionary, world: RefCounted) -> void:
	var first: String = child["name"]
	if first.is_empty():
		first = (_free_names(child, world) + _names)[0]
	var id := first.to_lower()
	var number := 1
	while id in world.entities or not world.deaths.find(id).is_empty():
		number += 1
		id = "%s_%d" % [first.to_lower(), number]
	var newborn: Villager = world.spawn("villager", id)
	newborn.name = "%s %s" % [first, child["surname"]]
	newborn.family = child["family"]
	newborn.parents.assign(child["parents"])
	newborn.traits = child["traits"].duplicate()
	newborn.birth_tick = world.tick
	Looks.give(newborn, world)
	newborn.house = child["house"]
	var here := Families.parents_of(newborn, world)
	newborn.house = Families.home_for(newborn, world) if here.is_empty() else here[0].house
	newborn.place = newborn.house
	newborn.position = world.free_spot_at(newborn.house, Vector2.ZERO, newborn)
	world.child_born.emit(world, newborn)
	if not here.is_empty():
		world.belongings.may_make_keepsake(here[0], "the birth of %s" % child["name"], world)
	var names := Families.parents_of(newborn, world).map(
		func(parent: Villager) -> String: return Wording.name_of(parent, world)
	)
	names.sort()
	var line := "%s was born" % newborn.name
	if not names.is_empty():
		line += " to %s" % " and ".join(names)
	var more := {"where": newborn.house, "cause": "nature"}
	world.happenings.tell("birth", line, [newborn.id], world, more)
