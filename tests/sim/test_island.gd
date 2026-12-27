extends GutTest
## The island, its places and its villagers, made from the real content files.

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_island_saves"


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _empty_world() -> World:
	return World.new(Content.load_object("config", "world"))


func _new_world() -> World:
	var world := _empty_world()
	assert_eq(NewWorld.populate(world), "")
	return world


func _add_place(world: World, id: String, x: float, z: float, radius: float) -> void:
	var data := {"label": id, "x": x, "z": z, "radius": radius, "provides": []}
	world.spawn("place", id).setup(data)


func _ids(objects: Array) -> Array:
	return objects.map(func(object: Variant) -> String: return object["id"])


## Why a villager isn't allowed to be where they are, or "" if it's fine.
func _bad_position(world: World, villager: Villager) -> String:
	if villager.position.length() > world.island_radius:
		return "%s is off the island at %s" % [villager.id, villager.position]
	for place: Place in world.entities_of("place"):
		var is_solid := place.wild.is_empty()  # and not only a name (#727)
		if is_solid and villager.position.distance_to(place.position) < place.radius:
			return "%s is inside %s at %s" % [villager.id, place.id, villager.position]
	return ""


func _states(world: World) -> Dictionary:
	var states := {}
	for id in world.entities:
		states[id] = world.entities[id].save_state()
	return states


func test_new_world_has_exactly_the_content() -> void:
	var world := _new_world()
	var places: Array = Content.load_object("starts", "village")["places"]
	assert_eq(_ids(world.entities_of("place")), places, "what its start lists, and no wreck")
	assert_eq(_ids(world.entities_of("villager")), _ids(Content.load_all("villagers")))
	assert_eq(world.entities_of("villager").size(), 8)
	for data in Content.load_all("villagers"):
		var villager: Villager = world.entities[data["id"]]
		assert_eq(villager.name, data["name"])
		assert_eq(villager.family, data["family"])
		assert_eq(villager.traits, data["traits"])
		assert_eq(villager.needs.keys(), _ids(Content.load_all("needs")))


func test_everyone_starts_at_home_on_their_own_spot() -> void:
	var world := _new_world()
	var spots := {}
	for villager: Villager in world.entities_of("villager"):
		assert_eq(_bad_position(world, villager), "")
		assert_eq(villager.place, villager.house)
		spots[villager.position] = true
	assert_eq(spots.size(), 8)


func test_walks_between_all_places_stay_on_the_island_and_out_of_buildings() -> void:
	var world := _new_world()
	world.walk_speed = 0.25  # look at every 25 cm of every walk
	var villager: Villager = world.entities["ana"]
	var places := world.entities_of("place")
	for from in places:
		for to in places:
			for target in [from.id, to.id]:
				assert_true(villager.walk_to(target, world), "%s to %s" % [from.id, to.id])
				var steps := 0
				while villager.is_walking() and steps < 2000:
					villager.step(world)
					steps += 1
					var problem := _bad_position(world, villager)
					if not problem.is_empty():
						fail_test(problem)
						return
				assert_eq(villager.place, target)
				assert_eq(villager.destination, "")


func test_walks_at_walking_speed() -> void:
	var world := _new_world()
	world.walk_speed = 2.0
	var villager: Villager = world.entities["ana"]
	villager.walk_to("well", world)
	assert_eq(villager.place, "")
	assert_eq(villager.destination, "well")
	var before := villager.position
	world.step()
	assert_almost_eq(villager.position.distance_to(before), 2.0, 0.001)


func test_a_building_in_the_way_is_walked_around() -> void:
	var world := _empty_world()
	_add_place(world, "west", -20.0, 0.0, 2.0)
	_add_place(world, "wall", 0.0, 0.0, 8.0)
	_add_place(world, "east", 20.0, 0.0, 2.0)
	var from := Vector2(-15.0, 0.0)
	var to := Vector2(15.0, 0.0)
	var path := world.find_path(from, to)
	assert_gt(path.size(), 1)
	assert_eq(path[-1], to)


func test_villagers_at_the_same_place_get_different_spots() -> void:
	var world := _new_world()
	var spots := {}
	for villager: Villager in world.entities_of("villager"):
		villager.walk_to("food_store", world)
		spots[villager.standing_spot()] = true
	assert_eq(spots.size(), 8)


func test_a_full_place_still_takes_visitors() -> void:
	var world := _new_world()
	var data: Dictionary = Content.load_object("villagers", "ana")
	for i in world.spots_at("well").size() + 1:
		var villager: Villager = world.spawn("villager", "extra_%d" % i)
		villager.setup(data, {})
		villager.position = world.spots_at("food_store")[0]
		assert_true(villager.walk_to("well", world))


func test_save_then_load_is_identical_even_mid_walk() -> void:
	var world := _new_world()
	world.walk_speed = 3.7
	var places := world.entities_of("place")
	var villagers := world.entities_of("villager")
	for i in villagers.size():
		villagers[i].walk_to(places[i % places.size()].id, world)
	for i in 3:
		world.step()
	assert_true(villagers.any(func(v: Villager) -> bool: return v.is_walking()))

	var store := SaveStore.new(DIR)
	assert_true(store.write(world), store.error)
	var loaded := _empty_world()
	loaded.walk_speed = world.walk_speed
	assert_eq(loaded.restore(store.read(store.path_for(world.world_id))), "")
	assert_eq_deep(_states(loaded), _states(world))

	for i in 30:
		world.step()
		loaded.step()
	assert_eq_deep(_states(loaded), _states(world))
	assert_false(villagers.any(func(v: Villager) -> bool: return v.is_walking()), "all arrived")


func test_a_place_past_the_shore_is_refused() -> void:
	var world := _empty_world()
	_add_place(world, "pier", world.island_radius - 1.0, 0.0, 3.0)
	assert_string_contains(NewWorld._check_places(world), "pier")


func test_a_walled_in_place_is_refused() -> void:
	var world := _empty_world()
	_add_place(world, "inner", 0.0, 0.0, 2.0)
	for i in 8:
		var at := Vector2.from_angle(TAU * i / 8) * 12.0
		_add_place(world, "wall_%d" % i, at.x, at.y, 5.0)
	_add_place(world, "outer", 40.0, 0.0, 2.0)
	assert_string_contains(NewWorld._check_places(world), "no way to walk")
