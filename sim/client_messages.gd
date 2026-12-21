extends RefCounted
## Message bodies of the sim-client contract (docs/contracts/sim-client.md).
## Only reads the world.

const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const DOING_TEXT := {"idle": "idle", "eat": "eating", "sleep": "sleeping", "talk": "talking"}

## The world only runs at normal speed until phase 2 adds the others.
const NORMAL_SPEED := {"mode": "normal", "until_tick": null}


static func welcome(world: RefCounted, max_snapshots_per_second: float) -> Dictionary:
	return {
		"world_id": world.world_id,
		"sim_version": str(ProjectSettings.get_setting("application/config/version")),
		"time_text": world.time_text(),
		"max_snapshots_per_second": max_snapshots_per_second,
		"speed": NORMAL_SPEED,
	}


static func world_static(world: RefCounted) -> Dictionary:
	var places := []
	for place: Place in world.entities_of("place"):
		var state := place.save_state()
		state["id"] = place.id
		places.append(state)
	var villagers := []
	for villager: Villager in world.entities_of("villager"):
		villagers.append({"id": villager.id, "name": villager.name, "family": villager.family})
	return {"island_radius": world.island_radius, "places": places, "villagers": villagers}


static func snapshot(world: RefCounted) -> Dictionary:
	var villagers := []
	for villager: Villager in world.entities_of("villager"):
		var moving := _current_state(villager, world)
		moving["x"] = villager.position.x
		moving["z"] = villager.position.y
		villagers.append(moving)
	return {"time_text": world.time_text(), "speed": NORMAL_SPEED, "villagers": villagers}


## The answer to the `inspect` message with id `re`.
static func villager_detail(world: RefCounted, re: String, villager_id: String) -> Dictionary:
	var villager := world.entities.get(villager_id) as Villager
	if villager == null:
		return {"re": re, "found": false}
	var details := _current_state(villager, world)
	details["name"] = villager.name
	details["family"] = villager.family
	details["house"] = villager.house
	details["age"] = villager.age
	details["traits"] = villager.traits
	return {"re": re, "found": true, "villager": details}


## A short line for a label, such as "sleeping" or "walking to the food store".
static func activity_text(villager: Villager, world: RefCounted) -> String:
	if villager.is_walking():
		if villager.destination == villager.house:
			return "walking home"
		var place: Place = world.entities[villager.destination]
		return "walking to the %s" % place.label.to_lower().trim_prefix("the ")
	if villager.talk_partner in world.entities:
		return "talking to %s" % world.entities[villager.talk_partner].name
	return DOING_TEXT.get(villager.activity, villager.activity)


static func _current_state(villager: Villager, world: RefCounted) -> Dictionary:
	return {
		"id": villager.id,
		"place": null if villager.place.is_empty() else villager.place,
		"activity": activity_text(villager, world),
		"needs": villager.needs,
	}
