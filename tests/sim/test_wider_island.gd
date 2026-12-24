extends GutTest
## A save from the smaller island goes on in the middle of the wider one (#728).

const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const NewWorld := preload("res://new_world.gd")
const World := preload("res://world.gd")

const SIDE := 60
const SHORE := 60.0

var _world: World


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")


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
