extends GutTest
## A save from the smaller island goes on in the middle of the wider one (#728).

const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const WiderIsland := preload("res://wider_island.gd")
const World := preload("res://world.gd")

const SIDE := 60
const SHORE := 60.0
const DIR := "user://test_wider_island"

var _world: World


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


## A save as from the smaller island: its ground, the shore where it was, Tom fishing there and Ana
## on her way.
func _old_save() -> Dictionary:
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	saved["ground"] = _old_ground()
	for row: Dictionary in saved["entities"]:
		var state: Dictionary = row["state"]
		if row["id"] == "fishing_spot":
			state.merge({"x": 0.0, "z": 52.0}, true)
		elif row["id"] == "shell_beach":
			state.merge({"x": -36.0, "z": 44.0}, true)
		elif row["id"] == "tom":
			state.merge({"place": "fishing_spot", "position": [3.0, 52.0], "destination": ""}, true)
			state["path"] = []
		elif row["id"] == "ana":
			state.merge({"place": "", "position": [0.0, 20.0]}, true)
			state.merge({"destination": "fishing_spot", "path": [[0.0, 49.0]]}, true)
	saved["floods"] = {"cells": [float(_cell(3, 5))], "until": 9999999, "rained": ""}
	saved["terraform"] = {"growing": [{"cells": {str(_cell(-4, 7)): 60}, "minutes": 0}]}
	return saved


## A ground of 60 by 60 cells as in an old save: 150 high, with one raised cell, a path and
## a stream.
func _old_ground() -> Dictionary:
	var heights := PackedInt32Array()
	var trodden := PackedByteArray()
	var water := PackedByteArray()
	var stream := PackedByteArray()
	for cell in SIDE * SIDE:
		var spot := _spot(cell)
		heights.append(150 if spot.length() < SHORE else Ground.SEA)
		water.append(int(spot.length() >= SHORE))
		trodden.append(0)
		stream.append(0)
	heights[_cell(3, 5)] = 390
	trodden[_cell(4, 5)] = 77
	stream[_cell(10, 0)] = 1
	water[_cell(10, 0)] = 1
	return {
		"heights": Marshalls.raw_to_base64(heights.to_byte_array()),
		"trodden": Marshalls.raw_to_base64(trodden),
		"water": Marshalls.raw_to_base64(water),
		"stream": Marshalls.raw_to_base64(stream),
		"wet": 0.25,
		"is_flat": true,
	}


func _cell(right: int, down: int) -> int:
	return (SIDE / 2 + down) * SIDE + SIDE / 2 + right


static func _spot(cell: int) -> Vector2:
	return (Vector2(cell % SIDE, cell / SIDE) + Vector2(0.5, 0.5)) * 2.0 - Vector2(SHORE, SHORE)


func test_what_they_know_is_where_it_was() -> void:
	_world.ground.load_state(_old_ground())
	assert_false(_world.ground.is_made())
	_world.ground.make(_world)
	var ground := _world.ground
	assert_true(ground.is_made())
	assert_eq(ground.height_at(Vector2(7, 11)), 390, "what he raised")
	assert_eq(int(ground.trodden[Ground.cell_of(Vector2(9, 11))]), 77, "a path")
	assert_eq(int(ground.is_stream[Ground.cell_of(Vector2(21, 1))]), 1, "a stream")
	assert_eq(ground.height_at(Vector2(-31, 21)), 150)
	assert_eq(ground.wet, 0.25)


func test_the_old_shore_is_land_and_there_is_a_new_one() -> void:
	_world.ground.load_state(_old_ground())
	_world.ground.make(_world)
	var ground := _world.ground
	for turn in 16:
		var out := Vector2.from_angle(TAU * turn / 16)
		assert_gt(ground.height_at(out * 62.0), 0, "the sea was here")
		assert_eq(int(ground.is_water[Ground.cell_of(out * 62.0)]), 0)
		var step := absi(ground.height_at(out * 58.0) - ground.height_at(out * 62.0))
		assert_lt(step, 200, "no wall where it was")
	assert_eq(ground.height_at(Vector2(118, 118)), Ground.SEA)


func test_a_ground_of_todays_size_stays_as_it_is() -> void:
	var saved := _world.ground.save_state()
	var heights := _world.ground.heights.duplicate()
	_world.ground.load_state(saved)
	assert_true(_world.ground.is_made())
	assert_eq(_world.ground.heights, heights)


func test_an_old_save_goes_on_with_the_shore_farther_out() -> void:
	var old := _old_save()
	var before := old.duplicate(true)
	assert_eq(_world.restore(old), "")
	assert_eq(old, before, "what was read stays as it is")
	assert_eq(_world.entities["fishing_spot"].position, Vector2(0, 112))
	var beach: Vector2 = _world.entities["shell_beach"].position
	assert_almost_eq(beach.length(), Vector2(-36, 44).length() + 60.0, 0.01, "as near to the sea")
	assert_almost_eq(beach.angle(), Vector2(-36, 44).angle(), 0.001, "in the same direction")
	assert_eq(_world.entities["tom"].position, Vector2(3, 112), "he fishes on")
	assert_false(_world.entities["ana"].is_walking(), "she thinks again")
	assert_eq(_world.entities["well"].position, Vector2(0, 0))
	assert_eq(Array(_world.floods.cells), [Ground.cell_of(Vector2(7, 11))])
	assert_eq(_world.terraform._growing[0]["cells"].keys(), [Ground.cell_of(Vector2(-7, 15))])
	var lines: Array = _world.chronicle.lines_since(-1, 99)
	assert_eq(lines.count(WiderIsland.LINE), 1)
	for i in 300:
		_world.step()


func test_it_happens_once() -> void:
	assert_eq(_world.restore(_old_save()), "")
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	assert_false(WiderIsland.is_for(saved))
	var copy := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(copy.restore(saved), "")
	assert_eq(copy.ground.heights, _world.ground.heights)
	assert_eq(copy.entities["fishing_spot"].position, Vector2(0, 112))


func test_a_stream_goes_on_to_the_new_sea() -> void:
	var old := _old_save()
	var stream := Marshalls.base64_to_raw(old["ground"]["stream"])
	for right in range(10, 30):
		stream[_cell(right, 0)] = 1
	old["ground"]["stream"] = Marshalls.raw_to_base64(stream)
	assert_eq(_world.restore(old), "")
	var there := 0
	for far in range(62, 120, 2):
		for aside in range(-4, 5, 2):
			var cell := Ground.cell_of(Vector2(far, 1 + aside))
			if _world.ground.is_stream[cell] == 1:
				there += 1
				break
	assert_eq(there, 29, "without a gap")
