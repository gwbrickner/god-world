extends GutTest
## His own lightning (#725): when it hits, that its light never flickers, that it goes away by
## itself, and what it leaves in the grass.

const Bolt := preload("res://client/look/bolt.gd")
const Materials := preload("res://client/look/materials.gd")
const Mood := preload("res://client/look/mood.gd")
const Palette := preload("res://client/look/palette.gd")

const STEP := 1.0 / 60.0
const SHADERS: Array[String] = [
	"bolt",
	"strike_cloud",
	"strike_smoke",
	"spark",
	"island",
	"carpet",
	"puddle",
	"water",
	"pond",
	"stream",
	"falling",
	"drip",
	"eaves",
	"painted"
]

var _mood: Mood


func before_each() -> void:
	Bolt._last_light = -Bolt.APART
	_mood = add_child_autofree(Mood.new())
	_mood.change("summer", "clear", "noon", true)


func _bolt(key := "a") -> Bolt:
	var bolt := Bolt.new(Palette.new("summer"), _mood, key)
	add_child_autofree(bolt)
	bolt.set_process(false)
	watch_signals(bolt)
	return bolt


func _let_pass(bolt: Bolt, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		bolt._process(STEP)


func test_it_hits_once_after_the_cloud_has_gathered() -> void:
	var bolt := _bolt()
	_let_pass(bolt, Bolt.BEFORE - 0.1)
	assert_signal_not_emitted(bolt, "struck")
	assert_false(bolt._core.visible)
	assert_false(bolt._light.visible)
	_let_pass(bolt, 0.2)
	assert_true(bolt._core.visible)
	assert_true(bolt._light.visible)
	_let_pass(bolt, 2.0)
	assert_signal_emit_count(bolt, "struck", 1)
	assert_false(bolt._core.visible)
	assert_false(bolt._light.visible)


func test_its_light_comes_up_once_and_goes_down_once() -> void:
	var before := 0.0
	var turns := 0
	var is_rising := true
	for i in 200:
		var light := Bolt.light_at(i * 0.005)
		assert_between(light, 0.0, 1.0)
		if is_rising and light < before:
			is_rising = false
			turns += 1
		assert_true(is_rising or light <= before, "never up again")
		before = light
	assert_eq(turns, 1)
	assert_eq(before, 0.0)


func test_a_second_one_right_after_it_does_not_light_up_the_land() -> void:
	var first := _bolt()
	var second := _bolt("b")
	_let_pass(first, Bolt.BEFORE + 0.1)
	_let_pass(second, Bolt.BEFORE + 0.1)
	assert_true(first._light.visible)
	assert_false(second._light.visible)
	assert_true(second._core.visible, "but one sees it")
	assert_signal_emitted(second, "struck")
	assert_gte(Bolt.APART, 1.0 / 3.0 * 2.0)


func test_it_gives_the_sun_back_and_goes_away() -> void:
	var sun := _mood._sun.light_energy
	var bolt := _bolt()
	_let_pass(bolt, Bolt.BEFORE)
	assert_lt(_mood._sun.light_energy, sun * 0.7)
	_mood.change("summer", "clear", "noon", true)
	assert_lt(_mood._sun.light_energy, sun * 0.7, "also when the hour goes on meanwhile")
	_let_pass(bolt, 2.0)
	assert_almost_eq(_mood._sun.light_energy, sun, 0.001)
	_let_pass(bolt, Bolt.SECONDS)
	assert_true(bolt.is_queued_for_deletion())


func test_the_sun_is_back_when_the_island_goes_away_in_the_middle_of_it() -> void:
	var sun := _mood._sun.light_energy
	var bolt := _bolt()
	_let_pass(bolt, Bolt.BEFORE)
	remove_child(bolt)
	assert_almost_eq(_mood._sun.light_energy, sun, 0.001)
	bolt.free()


func test_it_goes_from_the_cloud_to_the_spot_and_no_branch_into_the_ground() -> void:
	for key: String in ["a", "b", "c", "d", "e"]:
		var ways: Array = _bolt(key)._ways()
		assert_eq(ways.size(), Bolt.BRANCHES + 1)
		var main: PackedVector3Array = ways[0][0]
		assert_almost_eq(main[0].y, Bolt.HIGH, 0.001)
		assert_almost_eq(main[-1], Vector3.ZERO, Vector3.ONE * 0.001)
		for i in main.size() - 1:
			assert_lt(main[i + 1].y, main[i].y)
		for way: Array in ways.slice(1):
			assert_gt(way[0][-1].y, 1.0)
			assert_eq(way[0].size(), way[1].size())


func test_the_camera_shakes_only_near_and_not_for_long() -> void:
	assert_eq(Bolt.shake_at(-0.1, 5.0), Vector2.ZERO)
	assert_eq(Bolt.shake_at(0.05, 60.0), Vector2.ZERO)
	assert_eq(Bolt.shake_at(0.6, 5.0), Vector2.ZERO)
	assert_gt(Bolt.shake_at(0.02, 5.0).length(), 0.03)
	for i in 60:
		assert_lt(Bolt.shake_at(i * 0.01, 1.0).length(), 0.2)


func test_the_scorch_fades_within_a_day() -> void:
	var spot := Vector3(3.0, 2.0, -7.0)
	assert_eq(Bolt.mark(spot, 0.0), Vector4(3.0, -7.0, Bolt.SCORCH, 1.0))
	assert_eq(Bolt.mark(spot, 1440.0).w, 0.0)
	assert_between(Bolt.mark(spot, 1000.0).w, 0.1, 0.9)


func test_the_ground_and_its_grass_show_the_scorches() -> void:
	var materials := Materials.new()
	var marks: Array[Vector4] = []
	for i in Materials.MOST_SCORCHES + 2:
		marks.append(Vector4(i, 0.0, 1.5, 1.0))
	marks.append(Vector4(99.0, 0.0, 1.5, 0.0))
	materials.scorch(marks)
	for paint: ShaderMaterial in [materials.ground(), materials.carpet()]:
		assert_eq(paint.get_shader_parameter("scorches"), Materials.MOST_SCORCHES)
		var all: PackedVector4Array = paint.get_shader_parameter("scorched")
		assert_eq(all.size(), Materials.MOST_SCORCHES)
		assert_eq(all[-1].x, float(Materials.MOST_SCORCHES + 1), "the last ones")
	materials.scorch([] as Array[Vector4])
	assert_eq(materials.ground().get_shader_parameter("scorches"), 0)


func test_the_shaders_have_no_mistakes() -> void:
	for shader_name: String in SHADERS:
		var shader: Shader = load("res://client/look/shaders/%s.gdshader" % shader_name)
		assert_gt(shader.get_shader_uniform_list().size(), 0, shader_name)
