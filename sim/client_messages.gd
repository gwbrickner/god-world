extends RefCounted
## Message bodies of the sim-client contract (docs/contracts/sim-client.md).
## Only reads the world.

const Place := preload("res://place.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")

const DOING_TEXT := {
	"idle": "idle",
	"wander": "idle",
	"eat": "eating",
	"sleep": "sleeping",
	"talk": "talking",
}


static func welcome(world: RefCounted, speed: Speed, max_snapshots_per_second: float) -> Dictionary:
	return {
		"world_id": world.world_id,
		"sim_version": str(ProjectSettings.get_setting("application/config/version")),
		"time_text": world.time_text(),
		"max_snapshots_per_second": max_snapshots_per_second,
		"speed": speed.to_message(world.calendar),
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


static func snapshot(world: RefCounted, speed: Speed) -> Dictionary:
	var villagers := []
	for villager: Villager in world.entities_of("villager"):
		var moving := _current_state(villager, world)
		moving["x"] = villager.position.x
		moving["z"] = villager.position.y
		villagers.append(moving)
	return {
		"time_text": world.time_text(),
		"speed": speed.to_message(world.calendar),
		"villagers": villagers
	}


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


## A short line for a label, such as "sleeping", "walking to the food store",
## "wandering to the well" or "at the well".
static func activity_text(villager: Villager, world: RefCounted) -> String:
	if not villager.order.is_empty():
		return "%s (ordered)" % _order_text(villager, world)
	if villager.is_walking():
		return _walking_text(villager, world)
	if villager.activity == "wander" and not villager.place.is_empty():
		if villager.place == villager.house:
			return "at home"
		return "at %s" % _place_text(villager.place, world)
	if villager.talk_partner in world.entities:
		return "talking to %s" % world.entities[villager.talk_partner].name
	return DOING_TEXT.get(villager.activity, villager.activity)


static func _walking_text(villager: Villager, world: RefCounted) -> String:
	var verb := "wandering" if villager.activity == "wander" else "walking"
	if villager.destination == villager.house:
		return "%s home" % verb
	return "%s to %s" % [verb, _place_text(villager.destination, world)]


static func _order_text(villager: Villager, world: RefCounted) -> String:
	var target: String = villager.order["target"]
	if target.is_empty():
		return "going home" if villager.is_walking() else "staying home"
	var other := world.entities.get(target) as Villager
	var where := _place_text(target, world) if other == null else other.name
	if villager.is_walking():
		return "going to %s" % where
	return "waiting %s %s" % ["at" if other == null else "with", where]


static func _place_text(place_id: String, world: RefCounted) -> String:
	var place: Place = world.entities[place_id]
	return "the %s" % place.label.to_lower().trim_prefix("the ")


static func _current_state(villager: Villager, world: RefCounted) -> Dictionary:
	return {
		"id": villager.id,
		"place": null if villager.place.is_empty() else villager.place,
		"activity": activity_text(villager, world),
		"needs": villager.needs,
	}
