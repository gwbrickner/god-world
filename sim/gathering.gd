extends RefCounted
## Gathering, for a gather order (#190) or as work (work.gd): they work at a place
## until they have a load and bring it to the nearest store. With an order that has an
## end time they go back for more until then, otherwise it's one load.
##
## Everything happens on ticks, so it's the same at both detail levels. The task
## itself carries `work_until`, the tick they finish the unit they're working on.

const DepositWorks := preload("res://deposit_works.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const WildPlanting := preload("res://wild_planting.gd")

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
	var is_at_it: bool = here == spot and world.wilds.harvest.is_at(villager, spot, world)
	if not is_at_it and _has_room(villager, item, world):
		if is_time_up or not spot.has_some():  # the bush was empty just then, say (#727)
			return not villager.carrying.is_empty() and _go_to_store(villager, task, world)
		world.carts.take(villager, spot, world)
		return _go(villager, task, spot, world)

	if is_at_it:
		var pace: float = 1.0 if world.routine == null else world.routine.work_pace(villager, world)
		work_a_minute(villager, task, spot, pace, world)
	if is_time_up or not spot.has_some() or not _has_room(villager, item, world):
		return not villager.carrying.is_empty() and _go_to_store(villager, task, world)
	return true


## A minute of work at a spot. Finishes the unit they're on if it's time, and starts
## the next. If someone else got the last one first, they've worked for nothing. At a
## `pace` of 0.5 a unit takes twice as long, and with a tool it's quicker.
static func work_a_minute(
	villager: Villager, task: Dictionary, spot: Place, pace: float, world: RefCounted
) -> void:
	if not spot.wild.is_empty():
		_harvest_a_minute(villager, task, spot, pace, world)
		return
	if world.tick >= task.get("work_until", world.tick + 1):
		task.erase("work_until")
		if spot.take_one():
			var source: String = spot.resource.get("food_source", "")
			world.stores.make(villager, spot.resource["item"], 1, source)
			world.tools.wear(villager, 1.0, world)
	if "work_until" not in task:
		var speed: float = pace * world.tools.speed_of(villager)
		speed *= DepositWorks.factor(spot, world)
		task["work_until"] = world.tick + ceili(spot.resource["minutes_per_unit"] / speed)


## At a single thing (#727). A tree has to fall before anybody carries off its logs, and what's
## chopped stays chopped, whoever goes on with it.
static func _harvest_a_minute(
	villager: Villager, task: Dictionary, spot: Place, pace: float, world: RefCounted
) -> void:
	if not world.wilds.harvest.is_at(villager, spot, world):
		return
	var kind: Dictionary = world.wilds.kind_of(villager.thing)
	var speed: float = pace * world.tools.speed_of(villager)
	var minutes: float = kind["minutes_per_unit"]
	if world.wilds.is_tree(villager.thing):
		world.tools.wear(villager, speed / minutes, world)
		if world.wilds.chop(villager.thing, speed):
			var stood: Vector2 = world.wilds.spot_of(villager.thing)
			villager.thing = world.wilds.fell(villager.thing, villager.id, world)
			if WildPlanting.plant_again(stood, world):
				world.planting.tell(villager, spot, world)
		task.erase("work_until")
		return
	if world.tick >= task.get("work_until", world.tick + 1):
		task.erase("work_until")
		if world.wilds.take(villager.thing, 1, villager.id) > 0:
			spot.take_one()
			world.stores.make(villager, kind["item"], 1, kind.get("food_source", ""))
			world.tools.wear(villager, 1.0, world)
	if "work_until" not in task:
		task["work_until"] = world.tick + ceili(minutes / speed)


## Something else in their hands has to go to a store first.
static func _has_room(villager: Villager, item: String, world: RefCounted) -> bool:
	for carried in villager.carrying:
		if carried != item:
			return false
	return villager.carrying.get(item, 0) < world.carts.load_of(villager, item, world)


static func _go(villager: Villager, task: Dictionary, place: Place, world: RefCounted) -> bool:
	task.erase("work_until")
	return villager.walk_to(place.id, world)


## The one closest to them.
static func _go_to_store(villager: Villager, task: Dictionary, world: RefCounted) -> bool:
	var is_store := func(place: Place) -> bool: return place.is_store
	var closest := (
		Place.nearest(world.entities_of("place").filter(is_store), villager, world) as Place
	)
	return closest != null and _go(villager, task, closest, world)
