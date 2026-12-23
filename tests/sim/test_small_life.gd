extends GutTest
## The game's copies of what's small and alive: who's out when, birds that fly up, and prints.

const Flock := preload("res://client/look/flock.gd")
const Footprints := preload("res://client/look/footprints.gd")
const Materials := preload("res://client/look/materials.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const SmallLife := preload("res://client/look/small_life.gd")
const Water := preload("res://client/look/water.gd")

var _materials := Materials.new()
var _models := ModelSet.new(_materials.paints)


func test_never_more_than_two_kinds_and_none_in_the_rain() -> void:
	for season: String in ["spring", "summer", "autumn", "winter"]:
		for minute in range(0, 1440, 30):
			var out := SmallLife.who(season, minute, "clear")
			assert_lt(out.values().count(1.0), 3, "%s %d" % [season, minute])
			assert_eq(SmallLife.who(season, minute, "rain").values().max(), 0.0)
			assert_eq(SmallLife.who(season, minute, "clear", true).values().max(), 0.0)
	assert_eq(SmallLife.who("summer", 1300, "clear")["fireflies"], 1.0)
	assert_eq(SmallLife.who("winter", 720, "clear")["butterflies"], 0.0)


func test_it_comes_and_goes_slowly() -> void:
	var life := SmallLife.new(_models, _materials.palette)
	var node: MultiMeshInstance3D = autofree(life.butterflies([Vector3.ZERO, Vector3.ONE]))
	assert_false(node.visible)
	life.show(SmallLife.who("summer", 720, "clear"), 0.1)
	assert_true(node.visible)
	assert_lt(float(node.get_instance_shader_parameter("here")), 0.1)
	life.show(SmallLife.who("summer", 720, "storm"), 10.0)
	assert_false(node.visible)


func test_bees_in_the_morning_and_fish_early_and_late() -> void:
	assert_eq(SmallLife.who("spring", 600, "clear")["bees"], 1.0)
	assert_eq(SmallLife.who("spring", 600, "clear")["butterflies"], 0.0)
	assert_eq(SmallLife.who("autumn", 600, "clear")["bees"], 0.0)
	assert_eq(SmallLife.who("summer", 1150, "clear")["fish"], 1.0)
	assert_eq(SmallLife.who("summer", 720, "clear")["fish"], 0.0)
	assert_eq(SmallLife.who("winter", 1150, "clear")["fish"], 0.0)


func test_a_fish_and_its_rings_come_and_go_together() -> void:
	var life := SmallLife.new(_models, _materials.palette)
	var fish: MultiMeshInstance3D = autofree(life.fish([Vector3(3.0, -0.6, 4.0)]))
	var bees: MultiMeshInstance3D = autofree(life.bees([Vector3.ZERO, Vector3.ONE]))
	var rings: MultiMeshInstance3D = fish.get_child(0)
	assert_eq(rings.multimesh.instance_count, fish.multimesh.instance_count)
	life.show(SmallLife.who("summer", 1150, "clear"), 10.0)
	assert_true(fish.visible and rings.visible)
	assert_false(bees.visible)
	life.show(SmallLife.who("summer", 600, "clear"), 10.0)
	assert_false(fish.visible or rings.visible)
	assert_true(bees.visible)


func test_birds_fly_to_another_place_when_somebody_comes() -> void:
	var places: Array[Vector3] = [Vector3.ZERO, Vector3(20, 0, 0)]
	var flock: Flock = autofree(Flock.new(_models, places, 4, 2))
	flock.step(0.1)
	assert_eq(flock.place, 0)
	flock.people = [Vector3(1.0, 0.0, 0.0)]
	flock.step(0.1)
	assert_eq(flock.place, 1)
	for i in 100:
		flock.step(0.1)
	for bird in flock.birds:
		assert_lt(bird.at.distance_to(places[1]), 2.0)
	flock.is_out = false
	for i in 120:
		flock.step(0.1)
	assert_false(flock.visible, "gone for the night")


func test_only_soft_ground_keeps_prints() -> void:
	var prints: Footprints = autofree(Footprints.new())
	for i in 50:
		prints.walked("ann", Vector3(i * 0.1, 0.0, 0.0), 1.0, true)
		prints.walked("ben", Vector3(i * 0.1, 0.0, 1.0), 0.0, false)
	assert_between(prints.count(), 10, 20)


func test_a_jetty_has_rings_and_other_places_have_none() -> void:
	var water := Water.new(_materials.palette)
	assert_not_null(water.sea().shader)
	var rings: MultiMeshInstance3D = autofree(
		water.rings_of("fishing_spot", Transform3D.IDENTITY, -0.6)
	)
	assert_eq(rings.multimesh.instance_count, 4)
	assert_null(water.rings_of("well", Transform3D.IDENTITY, -0.6))
