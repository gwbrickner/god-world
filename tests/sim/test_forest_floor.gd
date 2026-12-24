extends GutTest
## The floor of a wood (#727): only where trees stand close, and it goes by the trees.

const ForestFloor := preload("res://client/look/forest_floor.gd")
const IslandView := preload("res://client/island_view.gd")
const Materials := preload("res://client/look/materials.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const SPRING := "spring day 5, year 1, 12:00"
const SUMMER := "summer day 5, year 1, 12:00"
const MIDDLE := Vector2(20.0, 0.0)

var _floor: ForestFloor


func before_each() -> void:
	_floor = ForestFloor.new()


## A wood of trees 4 m apart, 24 m wide, as close as the forest's.
static func _wood() -> Array[Vector2]:
	var trees: Array[Vector2] = []
	for i in 36:
		trees.append(MIDDLE + Vector2(i % 6 - 2.5, i / 6 - 2.5) * 4.0)
	return trees


func test_a_tree_alone_is_no_wood() -> void:
	var one: Array[Vector2] = [Vector2(5.0, 5.0)]
	_floor.show_trees(one, 120.0)
	assert_eq(_floor.wood_at(Vector2(5.0, 5.0)), 0.0)
	assert_false(_floor.has_wood(Rect2(-60.0, -60.0, 120.0, 120.0)))
	assert_eq(_floor.things_in(Rect2(-60.0, -60.0, 120.0, 120.0)), [])


func test_a_wood_is_one_in_the_middle_and_ends_at_its_edge() -> void:
	_floor.show_trees(_wood(), 120.0)
	assert_eq(_floor.wood_at(MIDDLE), 1.0)
	assert_eq(_floor.wood_at(MIDDLE + Vector2(20.0, 0.0)), 0.0)
	assert_eq(_floor.wood_at(Vector2(500.0, 0.0)), 0.0, "off the island")
	var kinds := {}
	for thing: Array in _floor.things_in(Rect2(0.0, -20.0, 40.0, 40.0)):
		kinds[thing[0]] = true
		assert_lt(MIDDLE.distance_to(thing[1]), 20.0, "%s lies in the open" % thing[0])
	assert_gt(kinds.size(), 3, "more than one kind")


## The picture for the shaders says the same as the numbers.
func test_the_picture_has_the_wood_where_it_is() -> void:
	_floor.show_trees(_wood(), 120.0)
	var picture := _floor.picture().get_image()
	assert_eq(picture.get_width(), 60)
	for spot: Vector2 in [MIDDLE, Vector2.ZERO, MIDDLE + Vector2(13.0, 0.0), Vector2(-40.0, 30.0)]:
		var pixel := Vector2i(((spot + Vector2.ONE * 60.0) / 2.0).floor())
		assert_almost_eq(picture.get_pixelv(pixel).r, _floor.wood_at(spot), 0.01)


func test_a_felled_tree_changes_only_what_is_around_it() -> void:
	var trees := _wood()
	assert_eq(_floor.show_trees(trees, 120.0).size(), 36)
	assert_eq(_floor.show_trees(trees, 120.0), [] as Array[Vector2], "nothing new")
	var all := Rect2(-60.0, -60.0, 120.0, 120.0)
	var before := _floor.things_in(all)
	var gone: Vector2 = trees.pop_front()
	assert_eq(_floor.show_trees(trees, 120.0), [gone] as Array[Vector2])
	var after := _floor.things_in(all)
	for thing: Array in before:
		if thing not in after:
			var far: float = gone.distance_to(thing[1])
			assert_lt(far, ForestFloor.NEAR + 2.0 * ForestFloor.ROOM, "%s" % [thing])
	var other := ForestFloor.new()
	other.show_trees(trees, 120.0)
	assert_eq(other.things_in(all), after, "the same as if it had never stood there")


func test_logs_and_stones_lie_between_the_trunks() -> void:
	var trees := _wood()
	_floor.show_trees(trees, 120.0)
	for world in 12:
		for thing: Array in _floor.things_in(Rect2(0.0, -20.0, 40.0, 40.0), str(world)):
			if thing[0] in ForestFloor.FROM_TRUNK:
				var room: float = ForestFloor.FROM_TRUNK[thing[0]]
				for tree in trees:
					assert_gte(tree.distance_to(thing[1]), room, thing[0])


## In the app: the meadow makes way, windflowers come only in spring, and the shaders know.
func test_the_meadow_ends_where_the_wood_begins() -> void:
	var model := ViewModel.new()
	var view: IslandView = add_child_autofree(IslandView.new(model))
	view.set_process(false)
	view._daylight.set_process(false)
	model.apply("welcome", {"world_id": "one world", "time_text": SPRING, "speed": SPEED}, 0)
	model.apply("world_static", {"island_radius": 60.0, "places": [], "villagers": []}, 0)
	_show(model, view, SPRING)
	var plants := view._plants
	var grass := _count_in_wood(plants, ["grass", "grass_02", "grass_03"])
	assert_gt(grass, 200)
	var trees := _wood().map(func(at: Vector2) -> Array: return [at, 0.27])
	var nothing: Array[Rect2] = []
	plants.grow({}, nothing, {}, {"a wood": trees})
	plants.finish()
	assert_lt(_count_in_wood(plants, ["grass", "grass_02", "grass_03"]), grass / 3)
	assert_eq(_count_in_wood(plants, plants.BLOOMS.keys()), 0, "no meadow flowers")
	assert_gt(_count_in_wood(plants, ["windflowers"]), 20)
	assert_gt(_shown(plants, "windflowers"), 20)
	var ground: ShaderMaterial = view._library.materials().ground()
	assert_eq(ground.get_shader_parameter("wood_area"), plants._floor.reach())
	_show(model, view, SUMMER)
	assert_eq(_shown(plants, "windflowers"), 0, "they're over by then")
	# All of it is felled.
	plants.grow({}, nothing, {}, {})
	plants.finish()
	assert_eq(_count_in_wood(plants, ["grass", "grass_02", "grass_03"]), grass)
	assert_eq(_count_in_wood(plants, ["windflowers", "twigs", "mossy_log"]), 0)


static func _show(model: ViewModel, view: IslandView, when: String) -> void:
	model.apply("snapshot", {"time_text": when, "speed": SPEED, "villagers": []}, model.tick + 1)
	view._daylight.skip()
	view._process(0.1)
	view._plants.finish()


static func _count_in_wood(plants: Object, kinds: Array) -> int:
	var found := 0
	for kept: Array in plants._kept.values():
		for plant: Object in kept:
			found += int(plant.kind in kinds and plant.at.distance_to(MIDDLE) < 8.0)
	return found


static func _shown(plants: Object, kind: String) -> int:
	var found := 0
	for drawn: Array in plants._drawn.values():
		for many: MultiMeshInstance3D in drawn:
			if many.get_meta("kind") == kind:
				found += many.multimesh.visible_instance_count
	return found
