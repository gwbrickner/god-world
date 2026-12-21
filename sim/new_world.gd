extends RefCounted
## Fills a new world from content/: the places and the starting villagers.

const Content := preload("res://content.gd")
const Routine := preload("res://routine.gd")
const World := preload("res://world.gd")


## An empty world that follows the rules in content/.
static func create(config: Dictionary, content_dir := Content.default_dir()) -> World:
	var world := World.new(config)
	var schedule := Content.load_object("schedules", "default", content_dir)
	world.routine = Routine.new(Content.load_all("needs", content_dir), schedule, config)
	return world


## Returns an error message if the content can't make a working island.
static func populate(world: World, content_dir := Content.default_dir()) -> String:
	for data in Content.load_all("places", content_dir):
		world.spawn("place", data["id"]).setup(data)
	var problem := _check_places(world)
	if not problem.is_empty():
		return problem

	var starting_needs := {}
	for data in Content.load_all("needs", content_dir):
		starting_needs[data["id"]] = data["start"]
	for data in Content.load_all("villagers", content_dir):
		var villager := world.spawn("villager", data["id"])
		villager.setup(data, starting_needs.merged(data.get("start_needs", {}), true))
		# Everyone starts at home, on the side that faces the island center.
		villager.position = world.free_spot_at(villager.house, Vector2.ZERO, villager)
		villager.place = villager.house
	return ""


static func _check_places(world: World) -> String:
	var places := world.entities_of("place")
	for place in places:
		if place.position.length() + place.radius > world.island_radius:
			return "place %s reaches past the shore" % place.id
		if world.spots_at(place.id).is_empty():
			return "place %s has nowhere to stand next to it" % place.id
	for a in places:
		for b in places:
			if world.find_path(world.spots_at(a.id)[0], world.spots_at(b.id)[0]).is_empty():
				return "there's no way to walk from %s to %s" % [a.id, b.id]
	return ""
