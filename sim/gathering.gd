extends RefCounted
## Carrying out a gather order (#190): they work at a place until they have a load,
## bring it to the nearest store, and go back for more until the order's end time.
## Without one they bring one load.
##
## Everything happens on ticks, so it's the same at both detail levels. The order
## itself carries `work_until`, the tick they finish the unit they're working on.

const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const GATHER := "gather"


## Whether villagers can gather at a place, even if there's nothing left right now.
static func is_spot(place: Place) -> bool:
	return place != null and not place.resource.is_empty()


## Why a gather order for a place can't be given, or "".
static func problem_with(place: Place, world: RefCounted) -> String:
	if not is_spot(place):
		return "there's nothing to gather at %s" % place.label
	if not place.has_some():
		return "there's nothing left to gather at %s" % place.label
	if not world.entities_of("place").any(func(p: Place) -> bool: return p.is_store):
		return "there's no store to bring anything to"
	return ""


## One tick of a gather order, for someone who isn't walking. `is_interrupted` is
## whether bed or a need comes first. Returns false once the order is over. What
## they carry then stays in their hands.
static func step(villager: Villager, is_interrupted: bool, world: RefCounted) -> bool:
	var spot: Place = world.entities[villager.order["target"]]
	var item: String = spot.resource["item"]
	var until: int = villager.order["until_tick"]
	var is_time_up: bool = until > 0 and world.tick >= until
	var here := world.entities.get(villager.place) as Place
	if here != null and here.is_store and not villager.carrying.is_empty():
		var has_brought := item in villager.carrying
		for carried: String in villager.carrying.keys():
			world.stores.put(villager, carried, villager.carrying[carried], world)
		if has_brought and until == 0:
			return false
	if is_interrupted:
		return false
	if here != spot:
		return not is_time_up and spot.has_some() and _go(villager, spot, world)

	_work(villager, spot, world)
	if is_time_up or not spot.has_some() or not _has_room(villager, item):
		return not villager.carrying.is_empty() and _go_to_store(villager, world)
	if "work_until" not in villager.order:
		villager.order["work_until"] = world.tick + int(spot.resource["minutes_per_unit"])
	return true


## Finishes the unit they're working on, if it's time. If someone else got the last
## one first, they've worked for nothing.
static func _work(villager: Villager, spot: Place, world: RefCounted) -> void:
	if world.tick < villager.order.get("work_until", world.tick + 1):
		return
	villager.order.erase("work_until")
	if spot.take_one():
		world.stores.make(villager, spot.resource["item"], 1)


## Something else in their hands has to go to a store first.
static func _has_room(villager: Villager, item: String) -> bool:
	for carried in villager.carrying:
		if carried != item:
			return false
	return villager.carrying.get(item, 0) < Items.carry(item)


static func _go(villager: Villager, place: Place, world: RefCounted) -> bool:
	villager.order.erase("work_until")
	return villager.walk_to(place.id, world)


## The one closest to them.
static func _go_to_store(villager: Villager, world: RefCounted) -> bool:
	var closest: Place = null
	for place: Place in world.entities_of("place"):
		if not place.is_store:
			continue
		if (
			closest == null
			or (
				villager.position.distance_to(place.position)
				< villager.position.distance_to(closest.position)
			)
		):
			closest = place
	return closest != null and _go(villager, closest, world)
