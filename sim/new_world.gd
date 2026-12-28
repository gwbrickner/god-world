extends RefCounted
## Fills a new world from content/: the places and the starting villagers. A world
## that already has them gets the places that content/ has gained since.

const Content := preload("res://content.gd")
const Entity := preload("res://entity.gd")
const Families := preload("res://families.gd")
const Looks := preload("res://looks.gd")
const Gathering := preload("res://gathering.gd")
const OldForests := preload("res://old_forests.gd")
const Relationships := preload("res://relationships.gd")
const Routine := preload("res://routine.gd")
const Shelter := preload("res://shelter.gd")
const Starts := preload("res://starts.gd")
const World := preload("res://world.gd")


## An empty world that follows the rules in content/.
static func create(config: Dictionary, content_dir := Content.default_dir()) -> World:
	var world := World.new(config)
	var schedule := Content.load_object("schedules", "default", content_dir)
	world.routine = Routine.new(Content.load_all("needs", content_dir), schedule, config)
	return world


## Returns an error message if the content can't make a working island. `start` is a file in
## content/starts/.
static func populate(
	world: World, content_dir := Content.default_dir(), start := Starts.VILLAGE
) -> String:
	world.start = start
	if start != Starts.VILLAGE:
		if not Starts.exists(start, content_dir):
			return "there's no start called %s" % start
		world.stores.starting_stock = Starts.stock(start, content_dir)
	var about := (
		{} if start == Starts.VILLAGE else Content.load_object("starts", start, content_dir)
	)
	for data in Starts.places(start, content_dir):
		data["label"] = about.get("names", {}).get(data["id"], data["label"])
		world.spawn("place", data["id"]).setup(data)
	var problem := _check_places(world)
	if not problem.is_empty():
		return problem

	Shelter.begin(about, world)
	world.ground.make(world)
	world.wilds.make(world)
	world.stores.add_starting_stock(world)
	var starting_needs := {}
	for data in Content.load_all("needs", content_dir):
		starting_needs[data["id"]] = data["start"]
	for data in Content.load_all("villagers", content_dir):
		var villager := world.spawn("villager", data["id"])
		villager.setup(data, starting_needs.merged(data.get("start_needs", {}), true))
		if villager.house not in world.entities:
			villager.house = Shelter.of(world).id
		# Everyone starts at home, on the side that faces the island center.
		villager.position = world.free_spot_at(villager.house, Vector2.ZERO, villager)
		villager.place = villager.house
		world.ageing.set_birth_tick(villager, world)
	world.relationships.load_stage_rows(_married_in_content(content_dir))
	Looks.give_all(world)
	Families.number_all(world)
	Shelter.tell(world)
	return ""


## Fills in what a save from an older version doesn't know, before World.restore().
## Villagers from before #286 have no families: see below.
## Places from before #186 don't say whether they're stores. That comes from content/
## this once, and is part of the save from then on.
static func upgrade(saved: Dictionary, content_dir := Content.default_dir()) -> void:
	var are_stores := {}
	for data in Content.load_all("places", content_dir):
		are_stores[data["id"]] = data.get("stores", false)
	for row: Dictionary in saved["entities"]:
		if row["kind"] == "place" and "stores" not in row["state"]:
			row["state"]["stores"] = are_stores.get(row["id"], false)
	_add_families(saved, content_dir)


## Before v7 nobody had parents or a partner. The first villagers get theirs from content/.
static func _add_families(saved: Dictionary, content_dir: String) -> void:
	if "stages" in saved:
		return
	var parents := {}
	for data in Content.load_all("villagers", content_dir):
		parents[data["id"]] = data.get("parents", [])
	var ids := []
	for row: Dictionary in saved["entities"]:
		if row["kind"] == "villager":
			ids.append(row["id"])
			row["state"]["parents"] = parents.get(row["id"], [])
	saved["stages"] = _married_in_content(content_dir).filter(
		func(pair: Array) -> bool: return pair[0] in ids and pair[1] in ids
	)


## The couples of the first villagers, as in Relationships.save_stage_rows().
static func _married_in_content(content_dir: String) -> Array:
	var rows := []
	for data in Content.load_all("villagers", content_dir):
		if data.get("partner", "") > data["id"]:
			rows.append([data["id"], data["partner"], Relationships.MARRIED])
	return rows


## Adds the places that a loaded world doesn't have yet. What it has stays as it is, also if
## content/ says otherwise by now: the world is permanent. Only whose job it is to gather
## somewhere, and what kind of food is there, always come from content/. Returns an error
## message if a new place would break the island.
static func add_new_places(world: World, content_dir := Content.default_dir()) -> String:
	var added := PackedStringArray()
	if not Starts.ids(content_dir).is_empty() and not Starts.exists(world.start, content_dir):
		push_error("this world began as a %s, and content/starts/ has no such file" % world.start)
	for data in Starts.places(world.start, content_dir):
		var id: String = data["id"]
		if id not in world.entities and id == Starts.shelter(world.start, content_dir):
			# They took it apart. A wreck only comes when the world begins, and its beach stays (#593).
			Shelter.leave_landing(Vector2(data["x"], data["z"]), data["radius"], world)
			continue
		if id not in world.entities:
			world.spawn("place", id).setup(data)
			added.append(id)
		elif world.entities[id].kind != "place":
			return "the new place %s has the same id as a %s" % [id, world.entities[id].kind]
		elif "wild" in data and world.entities[id].wild.is_empty():
			world.entities[id].become_wild(data)  # new in #727
			world.forget_paths()
		elif "job" in data.get("resource", {}) and Gathering.is_spot(world.entities[id]):
			world.entities[id].resource["job"] = data["resource"]["job"]  # new in #303
		if "food_source" in data.get("resource", {}) and Gathering.is_spot(world.entities[id]):
			world.entities[id].resource["food_source"] = data["resource"]["food_source"]  # and #317
	OldForests.become_trees(world)
	OldForests.fish_elsewhere(world)
	world.wilds.harvest.recount(world)
	if added.is_empty():
		world.stores.add_starting_stock(world)
		return ""
	var problem := _check_places(world)
	if not problem.is_empty():
		return "%s (new in content: %s)" % [problem, ", ".join(added)]
	for villager in world.entities_of("villager"):
		villager.make_way(world)
	for id in added:
		print("world: added place %s from content" % id)
	world.stores.add_starting_stock(world)
	return ""


static func _check_places(world: World) -> String:
	var places := world.entities_of("place").filter(
		func(place: Entity) -> bool: return place.wild.is_empty()
	)
	for place in places:
		if place.position.length() + place.radius > world.island_radius:
			return "place %s reaches past the shore" % place.id
		if world.spots_at(place.id).is_empty():
			return "place %s has nowhere to stand next to it" % place.id
	# Every spot, since villagers go to whichever is free. If all can be reached from
	# one of them, they can be reached from each other.
	for place in places:
		for spot in world.spots_at(place.id):
			if world.find_path(world.spots_at(places[0].id)[0], spot).is_empty():
				return "there's no way to walk from %s to all of %s" % [places[0].id, place.id]
	return ""
