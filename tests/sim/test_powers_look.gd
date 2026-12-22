extends GutTest
## The game's copies of how the god's powers look: gifts, blessings, healing, dreams, omens and his
## weather. Each comes slowly, goes again, and leaves nothing behind.

const Blessing := preload("res://client/look/blessing.gd")
const Dream := preload("res://client/look/dream.gd")
const Glimmer := preload("res://client/look/glimmer.gd")
const Healing := preload("res://client/look/healing.gd")
const Landing := preload("res://client/look/landing.gd")
const Materials := preload("res://client/look/materials.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Mood := preload("res://client/look/mood.gd")
const Palette := preload("res://client/look/palette.gd")
const Ray := preload("res://client/look/ray.gd")

const STEP := 0.05

var _palette := Palette.new("summer")


func after_each() -> void:
	await get_tree().process_frame


func test_a_gift_comes_from_above_and_stands_where_it_was_put() -> void:
	var gift := Node3D.new()
	add_child_autofree(gift)
	gift.position = Vector3(3.0, 0.5, -2.0)
	var landing := Landing.new(_palette)
	gift.add_child(landing)
	assert_gt(gift.position.y, 2.0)
	_run_out(landing, Landing.SECONDS)
	assert_eq(gift.transform, Transform3D(Basis.IDENTITY, Vector3(3.0, 0.5, -2.0)))


func test_the_light_never_flashes() -> void:
	for effect: Node3D in [
		Blessing.new(_palette, Vector3(7.0, 0.9, 6.0)), Healing.new(_palette, 1.1)
	]:
		add_child(effect)
		var ray := _ray_of(effect)
		var strongest := 0.0
		var last := ray.strong
		assert_almost_eq(last, 0.0, 0.01)
		while not effect.is_queued_for_deletion():
			effect._process(STEP)
			assert_lt(absf(ray.strong - last), 0.15)
			last = ray.strong
			strongest = maxf(strongest, last)
		assert_gt(strongest, 0.9)
		assert_lt(last, 0.05)


func test_a_field_glimmers_until_its_blessing_is_over() -> void:
	var small: Glimmer = autofree(Glimmer.new(_palette, Vector3(1.0, 0.8, 1.0)))
	var glimmer := Glimmer.new(_palette, Vector3(12.0, 0.8, 12.0))
	add_child(glimmer)
	assert_eq(small.multimesh.instance_count, Glimmer.FEWEST)
	assert_eq(glimmer.multimesh.instance_count, Glimmer.MOST)
	glimmer._process(100.0)
	assert_false(glimmer.is_queued_for_deletion())
	assert_false(glimmer.is_processing(), "it costs nothing while it stays")
	glimmer.end()
	glimmer._process(100.0)
	assert_true(glimmer.is_queued_for_deletion())


func test_a_dream_hangs_over_the_roof_until_they_wake_up() -> void:
	var materials := Materials.new()
	var dream := Dream.new(ModelSet.new(materials.paints), materials.palette)
	add_child(dream)
	dream._process(100.0)
	assert_eq(_ray_of(dream).strong, Dream.LIGHT)
	assert_false(dream.is_queued_for_deletion())
	dream.end()
	dream._process(100.0)
	assert_true(dream.is_queued_for_deletion())


func test_clouds_gather_and_part() -> void:
	var mood: Mood = autofree(Mood.new())
	mood.change("summer", "rain", "noon", true)
	assert_eq(_sky(mood, "opening"), 0.0, "no hole in the clouds of any other rain")
	mood.gather(10.0)
	var widest := INF
	for i in 19:
		mood._process(0.5)
		assert_between(_sky(mood, "opening"), 0.0, widest)
		widest = _sky(mood, "opening")
	mood._process(0.6)
	assert_eq(_sky(mood, "opening"), 0.0)
	mood.part(10.0)
	mood._process(0.5)
	assert_between(_sky(mood, "opening"), 0.01, 1.0)
	mood._process(8.0)
	assert_gt(_sky(mood, "opening"), 3.0)
	mood._process(2.0)
	assert_eq(_sky(mood, "opening"), 0.0, "the sky is clear, and nothing has to move any more")


func test_an_omen_comes_and_goes_slowly() -> void:
	var mood: Mood = autofree(Mood.new())
	mood.change("summer", "clear", "night", true)
	mood.show_omen(true)
	mood._process(Mood.OMEN_SECONDS / 4.0)
	assert_between(_sky(mood, "omen"), 0.05, 0.4)
	mood._process(Mood.OMEN_SECONDS)
	assert_eq(_sky(mood, "omen"), 1.0)
	mood.show_omen(false)
	mood._process(Mood.OMEN_SECONDS)
	assert_eq(_sky(mood, "omen"), 0.0)
	var moment := _sky(mood, "moment")
	mood._process(5.0)
	assert_eq(_sky(mood, "moment"), moment, "a sky that doesn't change costs nothing")


func _sky(mood: Mood, what: String) -> float:
	return mood._sky.get_shader_parameter(what)


func _run_out(effect: Node3D, seconds: float) -> void:
	for i in ceili(seconds / STEP) + 1:
		if not effect.is_queued_for_deletion():
			effect._process(STEP)
	assert_true(effect.is_queued_for_deletion())


func _ray_of(effect: Node3D) -> Ray:
	for child in effect.get_children():
		if child is Ray:
			return child
	return null
