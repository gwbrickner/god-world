extends "people_case.gd"
## Shoals of fish, beds of shells and loose stones, as the app draws them, and who works there
## (#727).

const Hills := preload("res://client/hills.gd")
const WildThings := preload("res://client/wild_things.gd")
const Workplaces := preload("res://client/workplaces.gd")

const KINDS := [
	{"id": "fish", "label": "shoal of fish", "sizes": ["shoal"]},
	{"id": "shells", "label": "bed of shells", "sizes": ["bed"]},
	{"id": "stones", "label": "heap of stones", "sizes": ["heap"]},
]
const SHOAL := [20, 0, 0.0, 30.0, 0, 5]
const SHELLS := [21, 1, 8.0, 20.0, 0, 4]

var _things: WildThings


func before_each() -> void:
	super()
	_things = _view._plants.wild_things
	_introduce()


func _tell(things: Array, more := {}) -> void:
	_model.apply("wilds", {"things": things}.merged(more), _tick)
	_view._process(0.02)
	_things.finish()


func _begin(things: Array) -> void:
	_snapshot({}, {}, {"season": "summer", "season_day": 5, "year": 1})
	_view._process(0.02)
	_tell(things, {"kinds": KINDS})


func _nodes_of(model: String) -> Array:
	return (
		_things
		. _drawn
		. values()
		. reduce(func(all: Array, some: Array) -> Array: return all + some, [])
		. filter(func(many: Node) -> bool: return many.get_meta("model") == model)
	)


func test_a_shoal_swims_in_the_sea_and_goes_down_with_it() -> void:
	_begin([SHOAL])
	var shoal := _model.wilds.things[20]
	assert_almost_eq(_things._place_of(shoal, 1.0).origin.y, Hills.SEA_LEVEL, 0.001)
	var drawn := _nodes_of("wild_fish")
	assert_gt(drawn.size(), 0)
	for many: MultiMeshInstance3D in drawn:
		assert_eq(many.get_instance_shader_parameter("follows_land") as float, 0.0)
	_view._plants.go_wild(_model, _view._camera, {}, {}, 0.4)
	for many: MultiMeshInstance3D in drawn:
		assert_almost_eq(many.position.y, -0.4, 0.001, "at low tide")
	var from := Vector3(0.0, 4.0, 20.0)
	var way := from.direction_to(Vector3(0.0, Hills.SEA_LEVEL + 0.1, 30.0))
	assert_eq(_things.thing_on_line(from, way).label, "shoal of fish")


func test_fish_and_shells_get_fewer_and_no_catch_in_winter() -> void:
	_begin([SHOAL, SHELLS])
	var mesh := func() -> int: return _nodes_of("wild_fish")[0].multimesh.mesh.get_faces().size()
	var full: int = mesh.call()
	_tell([[20, 0, 0.0, 30.0, 0, 1]])
	var few: int = mesh.call()
	assert_lt(few, full)
	_tell([SHOAL])
	_snapshot({}, {}, {"season": "winter", "season_day": 5, "year": 1})
	_view._process(0.02)
	_things.finish()
	assert_lt(mesh.call(), few, "only the little ones")
	assert_eq(_nodes_of("wild_shells").size() + _nodes_of("wild_shells_02").size() > 0, true)


func test_whoever_fishes_stands_at_the_water_and_faces_the_shoal() -> void:
	# A beach that goes down by one in ten, with the waterline 8 m out.
	var beach := func(_x: float, z: float) -> float: return Hills.SEA_LEVEL + (8.0 - z) * 0.1
	var shoal := Vector2(3.0, 14.0)
	var stand := Workplaces.before_a_shoal(Vector2(0.0, 5.0), shoal, beach, 0.0)
	assert_between(stand.at.y, 7.2, 7.8, "with dry feet, and the line in the sea")
	assert_almost_eq(stand.facing, atan2(3.0, 9.0), 0.01)
	stand = Workplaces.before_a_shoal(Vector2(0.0, 5.0), shoal, beach, 0.2)
	assert_gt(stand.at.y, 9.0, "farther out when the sea is")
	stand = Workplaces.before_a_shoal(Vector2(0.0, 7.9), shoal, beach, 0.0)
	assert_eq(stand.at, Vector2(0.0, 7.9), "never back")


func test_who_works_at_what_lies_by_the_sea() -> void:
	_begin([SHOAL, SHELLS, [22, 2, 5.0, 20.0, 0, 6]])
	var wilds := _model.wilds
	assert_eq(wilds.at_work("eva", Vector2(0.0, 22.0), "fish", "shoals").kind, "fish")
	assert_eq(wilds.at_work("eva", Vector2(7.0, 19.0), "fish", "shell_sands").kind, "shells")
	assert_eq(wilds.at_work("eva", Vector2(5.0, 19.0), "dig", "stony_ground").kind, "stones")
	assert_null(wilds.at_work("eva", Vector2(0.0, 0.0), "fish", "shoals"), "none so far away")
	for minute in 14:
		_snapshot(
			{"x": 0.0, "z": 22.0, "doing": "fish", "place": "shoals"},
			{"x": 7.0, "z": 19.0, "doing": "fish", "place": "shell_sands"}
		)
		_wait(3.0)
	assert_eq(_person().word(), "fish")
	assert_true(_looks_at("tom", Vector2(0.0, 30.0)))
	assert_eq(_person("ana").word(), Workplaces.COMBS)


func test_the_old_spots_are_bare_without_goods() -> void:
	var spot := {"id": "fishing_spot", "label": "", "x": 0, "z": 40, "radius": 2, "provides": []}
	for old: bool in [false, true]:
		_introduce({}, [])
		_view._process(0.02)
		_introduce({}, [spot.merged({"amount": 80} if old else {})])
		_view._process(0.02)
		assert_eq(_view.place_shapes["fishing_spot"].is_showing("full"), old)
		assert_true(_view.place_shapes["fishing_spot"].is_showing("jetty"))


func test_nobody_is_looked_for_again_while_nothing_changes() -> void:
	_begin([SHOAL, SHELLS])
	var wilds := _model.wilds
	var fishes := {"x": 0.0, "z": 22.0, "doing": "fish", "place": "shoals"}
	_snapshot(fishes, {"x": 7.0, "z": 19.0, "doing": "fish", "place": "shell_sands"})
	_wait(0.1)
	var before := wilds.searches
	for minute in 5:
		_snapshot(fishes, {"x": 7.0, "z": 19.0, "doing": "fish", "place": "shell_sands"})
		_wait(0.1)
	assert_eq(wilds.searches, before)
	_snapshot(fishes.merged({"x": 1.0}, true), {"x": 7.0, "z": 19.0, "doing": "sit"})
	_wait(0.1)
	assert_eq(wilds.searches, before + 1, "only for the one who walked")
	_tell([[23, 0, 2.0, 27.0, 0, 5]])
	assert_eq(wilds.at_work("tom", Vector2(1.0, 22.0), "fish", "shoals").number, 23, "a new one")
	_tell([], {"gone": [{"number": 23, "why": "picked"}]})
	assert_eq(wilds.at_work("tom", Vector2(1.0, 22.0), "fish", "shoals").number, 20, "that's gone")


func test_work_is_found_quickly_among_hundreds() -> void:
	var many := []
	for i in 700:
		var at := Vector2.from_angle(i * 2.4) * sqrt(i / 700.0) * 100.0
		many.append([i, 2, at.x, at.y, 0, 5])
	_begin(many)
	var wilds := _model.wilds
	var before := Time.get_ticks_usec()
	for i in 100:
		var spot: Array = many[i * 6]
		var found := wilds.at_work("w%d" % i, Vector2(spot[2] + 0.3, spot[3]), "dig")
		assert_eq(found.number, spot[0])
	gut.p("looking for work: %.3f ms each" % ((Time.get_ticks_usec() - before) / 100000.0))
