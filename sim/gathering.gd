extends RefCounted
## Gathering, for a gather order (#190) or as work (work.gd): they work at a place
## until they have a load and bring it to the nearest store. With an order that has an
## end time they go back for more until then, otherwise it's one load.
##
## Everything happens on ticks, so it's the same at both detail levels. The task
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


## One tick of gathering, for someone who isn't on the way to do it. `task` is a
## gather order, or work (see work.gd). `is_time_up` is whether to bring in what they
## have and stop, `is_interrupted` whether something else comes first. Returns false
## once it's over. What they carry then stays in their hands.
static func step(
	villager: Villager, task: Dictionary, is_time_up: bool, is_interrupted: bool, world: RefCounted
) -> bool:
	var spot: Place = world.entities[task["target"]]
	var item: String = spot.resource["item"]
	var here := world.entities.get(villager.place) as Place
	if here != null and here.is_store and not villager.carrying.is_empty():
		var has_brought := item in villager.carrying
		for carried: String in villager.carrying.keys():
			world.stores.put(villager, carried, villager.carrying[carried], world)
		if has_brought and task["until_tick"] == 0:
			return false
	if is_interrupted:
		return false
	if here != spot and _has_room(villager, item):
		return not is_time_up and spot.has_some() and _go(villager, task, spot, world)

	if here == spot:
		_work(villager, task, spot, world)
	if is_time_up or not spot.has_some() or not _has_room(villager, item):
		return not villager.carrying.is_empty() and _go_to_store(villager, task, world)
	if "work_until" not in task:
		task["work_until"] = world.tick + int(spot.resource["minutes_per_unit"])
	return true


## Finishes the unit they're working on, if it's time. If someone else got the last
## one first, they've worked for nothing.
static func _work(villager: Villager, task: Dictionary, spot: Place, world: RefCounted) -> void:
	if world.tick < task.get("work_until", world.tick + 1):
		return
	task.erase("work_until")
	if spot.take_one():
		world.stores.make(villager, spot.resource["item"], 1)


## Something else in their hands has to go to a store first.
static func _has_room(villager: Villager, item: String) -> bool:
	for carried in villager.carrying:
		if carried != item:
			return false
	return villager.carrying.get(item, 0) < Items.carry(item)


static func _go(villager: Villager, task: Dictionary, place: Place, world: RefCounted) -> bool:
	task.erase("work_until")
	return villager.walk_to(place.id, world)


## The one closest to them.
static func _go_to_store(villager: Villager, task: Dictionary, world: RefCounted) -> bool:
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
	return closest != null and _go(villager, task, closest, world)
