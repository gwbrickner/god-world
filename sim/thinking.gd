extends RefCounted
## A scholar's work (decision 0034): thinking, at a quiet spot. They make nothing, but
## get a few extra thoughts a day for ideas (see ideas.gd).

const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const THINK := "think"


static func task_for(villager: Villager, world: RefCounted) -> Dictionary:
	return {"id": THINK, "target": _spot(villager, world), "until_tick": 0}


## Where the trouble is that they think about (studies.gd). Without one, the nearest place that
## isn't there for anything else, like the well. Home if there's none.
static func _spot(villager: Villager, world: RefCounted) -> String:
	var trouble: String = world.studies.spot_for(villager, world)
	if not trouble.is_empty():
		return trouble
	var is_quiet := func(place: Place) -> bool:
		return place.provides.is_empty() and place.resource.is_empty() and place.building.is_empty()
	var spot := Place.nearest(world.entities_of("place").filter(is_quiet), villager, world)
	return villager.house if spot == null else spot.id


## One tick of it. Puts away what they still hold from other work first.
static func step(villager: Villager, task: Dictionary, is_time_up: bool, world: RefCounted) -> bool:
	if not villager.carrying.is_empty():
		return world.stores.put_away(villager, world)
	if is_time_up:
		return false
	var trouble: String = world.studies.spot_for(villager, world)
	if not trouble.is_empty():  # a question can come while they're on their way to the well
		task["target"] = trouble
	return villager.place == task["target"] or villager.walk_to(task["target"], world)


## The minutes of the day at which a scholar gets a thought: `count` of them, spread over
## the working day.
static func times(count: int, start: int, end: int) -> Array[int]:
	var found: Array[int] = []
	for i in count:
		found.append(start + int((i + 0.5) * (end - start) / count))
	return found
