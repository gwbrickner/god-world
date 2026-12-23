extends RefCounted
## Where shipwrecked people sleep until they have a home (#385, decision 0063): the wreck on the
## beach, with poor beds under the sail and a small store. Families move out as soon as a house has
## room for them. Once nobody sleeps there and the village has a store of its own, they take the
## ship apart. The beach stays for good as a place without a use, "The landing", since the story
## began there. The numbers are `shelter` in content/starts/.

const Clearing := preload("res://clearing.gd")
const Families := preload("res://families.gd")
const Households := preload("res://households.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const LANDING := "landing"
const MINUTES_PER_HOUR := 60

## As many as a line in the history can be about.
const MOST_NAMED := 10


## The wreck, as long as it's there, or null.
static func of(world: RefCounted) -> Place:
	for place: Place in world.entities_of("place"):
		if is_shelter(place):
			return place
	return null


static func is_shelter(place: Place) -> bool:
	return not place.shelter.is_empty()


## When a world begins: gives the wreck its beds. Who lives there is up to new_world.gd.
static func begin(start: Dictionary, world: RefCounted) -> void:
	if "shelter" not in start:
		return
	var about: Dictionary = start["shelter"]
	var place: Place = world.entities[about["place"]]
	place.shelter = {
		"beds": int(about["beds"]),
		"rest_share": float(about["rest_share"]),
		"gives": {},
	}
	for item: String in about["gives"]:
		place.shelter["gives"][item] = int(about["gives"][item])


## The first line of their history, once everybody is there.
static func tell(world: RefCounted) -> void:
	var wreck := of(world)
	if wreck == null:
		return
	var people: Array = world.entities_of("villager")
	var ids := people.map(func(villager: Villager) -> String: return villager.id)
	var line := "A storm threw their ship onto the beach. All %d came ashore alive" % ids.size()
	var more := {"where": wreck.id, "cause": world.happenings.NATURE}
	world.happenings.tell("shipwreck", line, ids.slice(0, MOST_NAMED), world, more)


## How much an hour of sleep gives back there, as a share of that in a house.
static func rest_share(villager: Villager, world: RefCounted) -> float:
	var place := world.entities.get(villager.place) as Place
	return place.shelter["rest_share"] if place != null and is_shelter(place) else 1.0


## Once an hour.
static func step(world: RefCounted) -> void:
	if world.tick % MINUTES_PER_HOUR != 0:
		return
	var wreck := of(world)
	if wreck == null:
		return
	_move_out(wreck, world)
	if Households.residents(wreck, world).is_empty() and _has_other_store(wreck, world):
		_take_apart(wreck, world)


static func _has_other_store(wreck: Place, world: RefCounted) -> bool:
	return world.entities_of("place").any(
		func(place: Place) -> bool: return place != wreck and place.is_store and place.is_built()
	)


## The biggest family that fits goes first. They stay together.
static func _move_out(wreck: Place, world: RefCounted) -> void:
	var families := {}
	for villager: Villager in Households.residents(wreck, world):
		families.get_or_add(villager.family, []).append(villager)
	var names := families.keys()
	names.sort_custom(
		func(a: String, b: String) -> bool:
			return [-families[a].size(), a] < [-families[b].size(), b]
	)
	for name: String in names:
		for house: Place in Households.houses(world):
			if world.births.free_beds(house, world) < families[name].size():
				continue
			for villager: Villager in families[name]:
				villager.house = house.id
			var ids: Array = families[name].map(func(v: Villager) -> String: return v.id)
			var line := (
				"The %s moved from the wreck into their first house" % (Families.plural(name))
			)
			world.happenings.tell("first_home", line, ids, world, {"where": house.id})
			break


## Where the wreck lay. It has no footprint, so people walk right across, but nothing gets built or
## dug there: the app keeps the bay in front of it open.
static func leave_landing(at: Vector2, open_ground: float, world: RefCounted) -> void:
	if LANDING in world.entities:
		return
	var landing: Place = world.spawn("place", LANDING)
	landing.setup({"label": "The landing", "x": at.x, "z": at.y, "radius": 0.0, "provides": []})
	landing.open_ground = open_ground


## What's left in it goes to the nearest store, and the ship itself is good wood.
static func _take_apart(wreck: Place, world: RefCounted) -> void:
	Clearing.empty(wreck, wreck.shelter["gives"], world)
	Clearing.remove(wreck, world)
	leave_landing(wreck.position, wreck.radius, world)
	var line := "They took the ship apart. Nobody is leaving"
	world.happenings.tell("ship_gone", line, [], world)
