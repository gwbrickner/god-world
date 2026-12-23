extends GutTest
## How somebody old goes (#533): the light, the fading, and what stays.

const ModelLibrary := preload("res://client/model_library.gd")
const Farewell := preload("res://client/look/farewell.gd")
const Remembered := preload("res://client/look/remembered.gd")
const People := preload("res://client/look/people.gd")
const ModelSet := preload("res://client/look/model_set.gd")

const WHO := {"size": "elder", "hat": "brim_hat", "with": "none", "doing": "drift_off"}
const WAY := Vector3(0.3, 0.7, -0.6)

var _people: People
var _palette: RefCounted
var _person: Node3D
var _farewell: Farewell


func before_each() -> void:
	var materials: RefCounted = ModelLibrary.new().materials()
	_palette = materials.palette
	_people = People.new(ModelSet.new(materials.paints), _palette)
	_farewell = add_child_autofree(Farewell.new(_people, _palette))


func _sit(who: Dictionary) -> void:
	var village: Node3D = add_child_autofree(Node3D.new())
	_person = _people.place(village, who, Vector3(3.0, 0.42, 5.0), 30.0)
	_farewell.begin(_person, who, WAY)


func _shown() -> Array:
	return (
		ModelSet
		. meshes(_person)
		. filter(func(mesh: MeshInstance3D) -> bool: return mesh.visible)
		. map(func(mesh: MeshInstance3D) -> String: return mesh.name.left(-5))
	)


func test_they_fade_and_only_the_hat_stays() -> void:
	_sit(WHO)
	_farewell.stop_at(1.0)
	assert_has(_shown(), "body")
	assert_does_not_have(_shown(), "brim_hat", "the one that stays is on their head already")
	var on_head := _farewell.left_behind.global_position.y
	_farewell.stop_at(Farewell.SECONDS)
	assert_eq(_shown(), [])
	var hat := _farewell.left_behind
	var box: AABB = hat.global_transform * ModelSet.box(hat)
	assert_lt(hat.global_position.y, on_head, "it sank")
	assert_almost_eq(box.position.y, 0.42, 0.02, "it lies on the seat")
	assert_lt(Vector2(box.get_center().x - 3.0, box.get_center().z - 5.0).length(), 0.15)
	for mesh: MeshInstance3D in ModelSet.meshes(hat):
		assert_string_starts_with(mesh.name, "brim_hat")


func test_without_a_hat_the_cane_stays() -> void:
	assert_eq(Farewell.what_stays({"size": "elder"}), "stick")
	assert_eq(Farewell.what_stays({"size": "elder", "hat": "hood"}), "stick", "a hood can't lie")
	assert_eq(Farewell.what_stays({"size": "adult"}), "")
	_sit(WHO.merged({"hat": ""}, true))
	_farewell.stop_at(Farewell.SECONDS)
	assert_string_starts_with(ModelSet.meshes(_farewell.left_behind)[0].name, "stick")


func test_the_cane_stands_on_the_ground_wherever_they_sat() -> void:
	for seat: float in [Farewell.BENCH, 0.0]:
		_sit(WHO.merged({"hat": ""}, true))
		_person.position = Vector3(3.0, 5.0 + seat, 2.0)
		_farewell.leave(_person, WHO.merged({"hat": ""}, true), seat)
		var cane := _farewell.left_behind
		var lowest: float = (cane.global_transform * ModelSet.box(cane)).position.y
		assert_almost_eq(lowest, 5.0, 0.07, "seat %.2f" % seat)
		var highest: float = (cane.global_transform * ModelSet.box(cane)).end.y
		assert_gt(highest, 5.35, "the grass would hide it, seat %.2f" % seat)


func test_the_light_goes_up_and_then_to_their_stars() -> void:
	_sit(WHO)
	var chest := _farewell.place_at(0.0)
	assert_between(chest.y, 0.6, 1.1)
	assert_eq(_farewell.place_at(3.0), chest, "it waits")
	var before := chest.y
	for i in range(4, 15):
		var now := _farewell.place_at(float(i))
		assert_gt(now.y, before)
		before = now.y
	var way := (_farewell.place_at(Farewell.SECONDS) - chest).normalized()
	assert_lt(rad_to_deg(way.angle_to(WAY)), 1.5, "as good as at their stars")


func test_it_says_once_that_the_light_has_arrived() -> void:
	watch_signals(_farewell)
	_sit(WHO)
	for i in 160:
		_farewell._process(0.1)
	assert_signal_emit_count(_farewell, "arrived", 1)


func test_nothing_breaks_when_the_app_takes_the_person_away_early() -> void:
	_sit(WHO)
	_farewell.stop_at(5.0)
	_person.free()
	_farewell.stop_at(Farewell.SECONDS)
	assert_not_null(_farewell.left_behind)


func test_from_a_bed_only_the_light_goes_up() -> void:
	_farewell.begin_at(Vector3(0.0, 4.0, 0.0))
	_farewell.stop_at(Farewell.SECONDS)
	assert_null(_farewell.left_behind)
	assert_gt(_farewell.place_at(Farewell.SECONDS).y, 100.0)


func test_their_stars_light_up_when_it_arrives() -> void:
	var stars: Remembered = add_child_autofree(Remembered.new(_palette))
	stars.expect("jory")
	stars.show_dead([{"id": "jory", "trade": "fisher", "age": 70}])
	assert_eq(stars.brightness("jory"), 0.0)
	assert_has(stars.ways, "jory", "the light has to know where")
	stars.welcome("jory")
	stars._process(1.0)
	assert_gt(stars.brightness("jory"), Remembered.THEIR_DAY)
	stars._process(Remembered.WELCOME_SECONDS)
	assert_almost_eq(stars.brightness("jory"), Remembered.ALWAYS, 0.001)
