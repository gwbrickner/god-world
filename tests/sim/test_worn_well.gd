extends GutTest
## What the years do to the village's well (#533).

const ModelLibrary := preload("res://client/model_library.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const WornWell := preload("res://client/look/worn_well.gd")

var _well: Node3D
var _worn: WornWell


func before_each() -> void:
	var models: ModelSet = ModelLibrary.new().model_set()
	var village: Node3D = add_child_autofree(Node3D.new())
	_well = models.place(village, "well", Vector3.ZERO)
	_worn = WornWell.new(models, _well)
	_well.add_child(_worn)


func _rim() -> MeshInstance3D:
	return _well.find_child("rim_lod0", true, false)


## How much stone there is above the rim's foot, all together.
func _stone() -> float:
	var sum := 0.0
	for surface in _rim().mesh.get_surface_count():
		for at: Vector3 in _rim().mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			sum += at.y
	return sum


func _shown(sign: String) -> int:
	var one := _worn._signs[sign]
	return one.multimesh.instance_count if one.visible else 0


func _births(count: int) -> Array:
	return range(count).map(func(_i: int) -> String: return "birth")


func test_the_rim_wears_down_a_little_more_every_year() -> void:
	var before := _stone()
	for years: float in [1.0, 5.0, 15.0, 40.0]:
		_worn.show_years(years)
		assert_lt(_stone(), before, "%d years" % years)
		before = _stone()
	_worn.show_years(400.0)
	assert_almost_eq(_stone(), before, 0.001, "and not forever")


func test_a_new_well_is_whole_again() -> void:
	var before := _stone()
	_worn.show_years(30.0)
	_worn.show_years(0.0)
	assert_eq(_stone(), before)


func test_nothing_of_the_rim_sinks_below_its_foot() -> void:
	var foot := _rim().mesh.get_aabb().position.y
	_worn.show_years(40.0)
	assert_almost_eq(_rim().mesh.get_aabb().position.y, foot, 0.001)


func test_the_bucket_on_the_rim_still_stands() -> void:
	# It's where nobody leans, and there the rim hardly sinks.
	assert_lt(_worn.sinks_at(-0.52, 0.60), 0.012)
	var groove: Vector3 = ModelSet.spots(_well, "groove")[0].position
	assert_gt(_worn.sinks_at(groove.x, groove.z), 0.09)


func test_every_birth_and_wedding_has_its_sign() -> void:
	_worn.show_signs(["birth", "birth", "wedding", "birth"])
	assert_eq([_shown("birth"), _shown("wedding")], [3, 1])
	_worn.show_signs([])
	assert_eq([_shown("birth"), _shown("wedding")], [0, 0])


func test_a_sign_stays_where_it_was_carved() -> void:
	_worn.show_signs(_births(3))
	var third := _worn._places[2]
	_worn.show_signs(_births(90))
	assert_eq(_worn._places[2], third)
	assert_eq(_worn.sign_at(third.origin), 2)
	assert_eq(_worn.sign_at(_worn._places[89].origin), 89)
	assert_eq(_worn.sign_at(_worn._places[90].origin), -1, "nothing there yet")
	assert_eq(_worn.sign_at(Vector3(0.0, 2.0, 0.0)), -1)


func test_signs_are_on_the_outside_and_apart() -> void:
	for i in _worn.room():
		var place := _worn._places[i]
		var out := Vector3(place.origin.x, 0.0, place.origin.z)
		assert_gt(place.basis.z.dot(out.normalized()), 0.0, "sign %d looks out" % i)
		assert_between(out.length(), 0.85, 1.05)
		if i % 8 > 0:
			assert_gt(place.origin.distance_to(_worn._places[i - 1].origin), 0.06)


func test_when_the_stones_are_full_the_oldest_have_worn_away() -> void:
	var room := _worn.room()
	assert_gt(room, 250)
	_worn.show_signs(_births(room + 5))
	assert_eq(_shown("birth"), room)
	assert_eq(_worn.sign_at(_worn._places[4].origin), room + 4, "a new one in an old place")
	assert_eq(_worn.sign_at(_worn._places[5].origin), 5)
