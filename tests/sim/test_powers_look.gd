extends GutTest
## The game's copies of how the god's powers look: a gift that lands, a blessing, a healing, and
## what stays on a blessed field. Each comes slowly, goes by itself, and leaves nothing behind.

const Blessing := preload("res://client/look/blessing.gd")
const Glimmer := preload("res://client/look/glimmer.gd")
const Healing := preload("res://client/look/healing.gd")
const Landing := preload("res://client/look/landing.gd")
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
