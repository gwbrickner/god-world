extends GutTest
## The flags over the square after a wedding, and the garland at a couple's door (#470).

const ModelLibrary := preload("res://client/model_library.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const WeddingFlags := preload("res://client/look/wedding_flags.gd")

const COLOURS := ["red", "blue"]

var _models: ModelSet
var _village: Node3D
var _well: Node3D
var _houses: Array[Node3D] = []


func before_each() -> void:
	_models = ModelLibrary.new().model_set()
	_village = add_child_autofree(Node3D.new())
	_well = _models.place(_village, "well", Vector3.ZERO)
	_houses = []
	for i in 6:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * i / 6.0)
		var model: String = ["house", "house_02", "house_05"][i % 3]
		_houses.append(
			_models.place(_village, model, way * 11.0, rad_to_deg(TAU * i / 6.0) + 180.0)
		)


func _boxes(more: Array[AABB] = []) -> Array[AABB]:
	var found: Array[AABB] = more.duplicate()
	for house: Node3D in _houses + [_well]:
		found.append(house.global_transform * ModelSet.box(house))
	return found


func _flags(
	boxes: Array[AABB], height := func(_x: float, _z: float) -> float: return 0.0
) -> WeddingFlags:
	var flags := WeddingFlags.new(_models, _well, _houses, boxes, height, COLOURS)
	_village.add_child(flags)
	return flags


func _shown(flags: WeddingFlags) -> int:
	var count := 0
	for many: MultiMeshInstance3D in flags.find_children("*", "MultiMeshInstance3D", false, false):
		count += many.multimesh.visible_instance_count if many.visible else 0
	return count


func test_strings_go_from_the_well_to_the_houses_and_over_every_head() -> void:
	var flags := _flags(_boxes())
	assert_gt(flags.strings.size(), 6)
	var at_the_well := flags.strings.filter(
		func(ends: Array) -> bool: return Vector2(ends[0].x, ends[0].z).length() < 1.6
	)
	assert_eq(at_the_well.size(), 6, "one for each house")
	for ends: Array in flags.strings:
		for i in range(2, 19):
			var at := WeddingFlags.point_on(ends[0], ends[1], i / 20.0)
			assert_gt(at.y - WeddingFlags.FLAG, WeddingFlags.HEAD_ROOM - 0.05)


func test_no_string_crosses_another() -> void:
	var all: Array = _flags(_boxes()).strings
	for i in all.size():
		for k in range(i + 1, all.size()):
			var points: Array = (all[i] + all[k]).map(
				func(at: Vector3) -> Vector2: return Vector2(at.x, at.z)
			)
			assert_null(
				Geometry2D.segment_intersects_segment(points[0], points[1], points[2], points[3])
			)


func test_nothing_goes_through_a_tree_or_a_hill() -> void:
	var tree := AABB(Vector3(-1.0, 0.0, 4.0), Vector3(2.0, 6.0, 2.0))
	var with_a_tree: Array[AABB] = [tree]
	for ends: Array in _flags(_boxes(with_a_tree)).strings:
		assert_false(tree.intersects_segment(ends[0], ends[1]) is Vector3)
	var hill := func(x: float, z: float) -> float:
		return 4.5 if Vector2(x, z).length() > 3.0 and Vector2(x, z).length() < 7.0 else 0.0
	for ends: Array in _flags(_boxes(), hill).strings:
		assert_gt(Vector2(ends[0].x, ends[0].z).length(), 2.0, "none over the hill to the well")


func test_a_pole_holds_a_string_up_over_rising_ground() -> void:
	var rise := func(x: float, z: float) -> float:
		return maxf(0.0, 1.1 - absf(Vector2(x, z).length() - 5.0) * 0.5)
	var flags := _flags(_boxes(), rise)
	var poles := flags.find_children("cloth", "Node3D", true, false)
	assert_gt(poles.size(), 0)
	for pole: Node3D in poles:
		var foot := Vector2(pole.global_position.x, pole.global_position.z)
		assert_between(foot.length(), 3.0, 8.0, "halfway to a house")
	flags.show_share(0.0)
	assert_false(poles[0].is_visible_in_tree(), "it goes with its string")


func test_they_go_up_and_come_down_one_by_one() -> void:
	var flags := _flags(_boxes())
	var before := -1
	for i in 6:
		flags.show_share(i / 5.0)
		assert_gt(_shown(flags), before)
		before = _shown(flags)
	flags.show_share(0.0)
	assert_eq(_shown(flags), 0)


func test_without_houses_there_is_nothing() -> void:
	_houses = []
	var flags := _flags(_boxes())
	assert_eq(flags.strings.size(), 0)
	flags.show_share(1.0)
	assert_eq(_shown(flags), 0)


func test_the_garland_gets_fuller_every_year() -> void:
	for house in _houses.slice(0, 3):
		var before := 0
		for years in 13:
			var hung := WeddingFlags.garland(_models, house, years)
			var parts := ModelSet.meshes(hung).filter(
				func(mesh: MeshInstance3D) -> bool: return mesh.visible
			)
			if years <= WeddingFlags.YEARS:
				assert_gt(parts.size(), before)
			else:
				assert_eq(parts.size(), before, "after ten years it stays")
			before = parts.size()
		assert_eq(house.find_children("DoorGarland*", "Node3D", true, false).size(), 1)


func test_the_garland_hangs_at_the_door() -> void:
	for house in _houses.slice(0, 3):
		var hung := WeddingFlags.garland(_models, house, 3)
		var door: Node3D = house.find_child("door", true, false)
		var top := hung.global_position - door.global_position
		assert_between(top.y, 1.5, 2.0)
		assert_lt(Vector2(top.x, top.z).length(), 0.6)
	assert_null(WeddingFlags.garland(_models, _well, 3), "a well has no door")


func test_no_string_is_tied_over_a_campfire() -> void:
	_well.free()
	_well = _models.place(_village, "campfire", Vector3.ZERO)
	# The ground between them is a metre lower, so also a low string would be over every head.
	var flags := _flags(_boxes(), func(_x: float, _z: float) -> float: return -1.0)
	assert_gt(flags.strings.size(), 3, "from house to house")
	for ends: Array in flags.strings:
		var near := Geometry2D.get_closest_point_to_segment(
			Vector2.ZERO, Vector2(ends[0].x, ends[0].z), Vector2(ends[1].x, ends[1].z)
		)
		assert_gt(near.length(), 1.5, "a string over the fire")
