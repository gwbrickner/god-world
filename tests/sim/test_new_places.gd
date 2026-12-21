extends GutTest
## Places that are new in content/ appearing in a world that already exists.

const Content := preload("res://content.gd")
const Main := preload("res://main.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_new_place_saves"
const CONTENT := "user://gut_new_place_content"
const SLOW := 2.0  # meters per tick

var _world: World
var _tom: Villager


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(CONTENT.path_join("places"))
	_world = _empty_world()
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]


func after_each() -> void:
	for dir: String in [DIR, CONTENT.path_join("places")]:
		if DirAccess.dir_exists_absolute(dir):
			for file in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir.path_join(file))
			DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute(CONTENT)


func _empty_world() -> World:
	var config := Content.load_object("config", "world")
	config["walk_speed"] = SLOW
	return NewWorld.create(config)


func _new_place(id: String, at: Vector2, radius: float) -> void:
	var data := {"id": id, "label": id, "x": at.x, "z": at.y, "radius": radius, "provides": []}
	var file := FileAccess.open(CONTENT.path_join("places/%s.json" % id), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))


func _add() -> String:
	return NewWorld.add_new_places(_world, CONTENT)


func _reload(world: World) -> World:
	var store := SaveStore.new(DIR)
	assert_true(store.write(world), store.error)
	var loaded := _empty_world()
	assert_eq(loaded.restore(store.read(store.path_for(world.world_id))), "")
	return loaded


func _states(world: World) -> Dictionary:
	var states := {}
	for id in world.entities:
		states[id] = world.entities[id].save_state()
	return states


func _assert_nobody_is_inside(world: World) -> void:
	for villager: Villager in world.entities_of("villager"):
		for place: Place in world.entities_of("place"):
			var distance := villager.position.distance_to(place.position)
			assert_gte(distance, place.radius, "%s at %s" % [villager.id, place.id])


func test_an_old_save_gets_the_new_place_and_keeps_everything_else() -> void:
	for i in 100:
		_world.step()
	_world = _reload(_world)
	var before := _states(_world)
	_new_place("forest", Vector2(-40.0, -30.0), 4.0)
	assert_eq(_add(), "")
	assert_eq(_world.entities["forest"].radius, 4.0)
	var after := _states(_world)
	after.erase("forest")
	assert_eq_deep(after, before)
	var with_forest := _states(_world)
	assert_eq(_add(), "", "only once")
	assert_eq_deep(_states(_world), with_forest)

	var loaded := _reload(_world)
	assert_eq_deep(_states(loaded), _states(_world))
	for i in 300:
		_world.step()
		loaded.step()
	assert_eq_deep(_states(loaded), _states(_world))


func test_the_server_adds_what_its_save_does_not_have() -> void:
	var store := SaveStore.new(DIR)
	_world.entities.erase("well")
	assert_true(store.write(_world), store.error)
	var main: Main = add_child_autofree(Main.new())
	var fps := Engine.max_fps
	main._client_port = "0"
	main._start_server(DIR)
	main.set_process(false)
	Engine.max_fps = fps
	assert_has(main._world.entities, "well")
	var saved := store.read(store.path_for(_world.world_id))
	var ids: Array = saved["entities"].map(func(row: Dictionary) -> String: return row["id"])
	assert_has(ids, "well", "saved too")


func test_a_place_that_left_content_stays() -> void:
	_new_place("forest", Vector2(-40.0, -30.0), 4.0)
	assert_eq(_add(), "")
	for file in DirAccess.get_files_at(CONTENT.path_join("places")):
		DirAccess.remove_absolute(CONTENT.path_join("places").path_join(file))
	var before := _states(_world)
	assert_eq(_add(), "")
	assert_eq_deep(_states(_world), before)


func test_a_place_already_there_does_not_change() -> void:
	_new_place("well", Vector2(30.0, 30.0), 5.0)
	var before := _states(_world)
	assert_eq(_add(), "")
	assert_eq_deep(_states(_world), before)


func test_whoever_stands_in_the_way_moves_and_can_walk_on() -> void:
	# In the middle of the new place, and beside it but too close to walk away.
	for offset: float in [0.0, 2.2]:
		before_each()
		var spot := _tom.position
		_new_place("shed", spot + Vector2(offset, 0.0), 2.0)
		assert_eq(_add(), "")
		assert_true(_world.can_stand_on(_tom.position))
		assert_lt(_tom.position.distance_to(spot), 12.0, "not far")
		assert_eq(_tom.place, "holt_house", "still at home")
		assert_true(_tom.walk_to("well", _world))
		_assert_nobody_is_inside(_world)
		after_each()


func test_a_walk_goes_around_the_new_place() -> void:
	for light: bool in [false, true]:
		before_each()
		_world.set_light(light)
		assert_true(_tom.walk_to("food_store", _world))
		_tom.pace = 1.0
		for i in 3:
			_tom.step(_world)
			_world._tick += 1
		var here := _tom.standing_spot().lerp(_tom.position, 0.5)
		_new_place("hut", here, 1.5)
		assert_eq(_add(), "")
		assert_true(_tom.is_walking())
		assert_eq(_tom.destination, "food_store")
		_world.set_light(false)
		for i in 200:
			_assert_nobody_is_inside(_world)
			if not _tom.is_walking():
				break
			_tom.step(_world)
			_world._tick += 1
		assert_eq(_tom.place, "food_store")
		after_each()


func test_a_place_on_top_of_someone_walking_or_where_they_go() -> void:
	assert_true(_tom.walk_to("food_store", _world))
	for i in 3:
		_tom.step(_world)
	_new_place("under_tom", _tom.position, 1.0)
	_new_place("at_the_end", _tom.standing_spot(), 1.0)
	assert_eq(_add(), "")
	_assert_nobody_is_inside(_world)
	assert_true(_world.can_stand_on(_tom.standing_spot()))
	for i in 200:
		_tom.step(_world)
	assert_eq(_tom.place, "food_store")


func test_a_layout_with_a_place_nobody_can_reach_is_refused() -> void:
	for i in 8:
		var at := Vector2(-31.0, -26.0) + Vector2.from_angle(TAU * i / 8) * 10.0
		_new_place("wall_%d" % i, at, 4.2)
	_new_place("inner", Vector2(-31.0, -26.0), 1.5)
	var problem := _add()
	assert_string_contains(problem, "no way to walk")
	assert_string_contains(problem, "inner")
	after_each()
	before_each()
	_new_place("tom", Vector2(-40.0, -30.0), 2.0)
	assert_string_contains(_add(), "same id as a villager")


## Three places that touch leave a gap in the middle, too small for any of their spots.
func test_whoever_ends_up_fenced_in_gets_out() -> void:
	var gap := Vector2(-31.0, -26.0)
	_tom.position = gap
	_tom.place = ""
	for i in 3:
		var at := gap + Vector2.from_angle(deg_to_rad(10.0 + 120.0 * i)) * 6.8 / sqrt(3.0)
		_new_place("rock_%d" % i, at, 3.4)
	assert_eq(_add(), "")
	assert_gt(_tom.position.distance_to(gap), 3.0)
	assert_true(_tom.walk_to("well", _world))


func test_a_place_with_a_side_nobody_can_reach_is_refused() -> void:
	for i in 8:
		var at := Vector2(-31.0, -26.0) + Vector2.from_angle(TAU * i / 8) * 10.0
		_new_place("wall_%d" % i, at, 4.2)
	assert_string_contains(_add(), "no way to walk")
