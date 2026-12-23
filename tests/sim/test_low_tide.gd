extends GutTest
## Low tide as it looks: how the sea goes and comes, and what lies on its ground (#665).

const LowTide := preload("res://client/look/low_tide.gd")
const Materials := preload("res://client/look/materials.gd")
const ModelSet := preload("res://client/look/model_set.gd")

const SEA := -0.6
const EDGE := 48.0

var _materials := Materials.new()
var _models := ModelSet.new(_materials.paints)
var _tide: LowTide


func before_each() -> void:
	_tide = add_child_autofree(LowTide.new(_models))


## A shore that falls evenly into the sea.
func _ground(x: float, z: float) -> float:
	return SEA + (EDGE - Vector2(x, z).length()) * 0.12


func _lying(beaches: Array[Vector2]) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var places := LowTide.places_for(beaches, EDGE, _ground, SEA)
	for kind: String in LowTide.KINDS:
		for place: Transform3D in places[kind]:
			found.append(place.origin)
	return found


func test_the_sea_goes_slowly_and_comes_back() -> void:
	assert_eq(_tide.drop(), 0.0)
	assert_false(_tide.visible)
	_tide.show_tide(true)
	assert_eq(_tide.drop(), 0.0, "not at once")
	var before := 0.0
	for second in int(LowTide.TAKES):
		assert_true(_tide.pass_time(1.0))
		assert_between(_tide.drop() - before, 0.0, 0.02, "no jump")
		before = _tide.drop()
	assert_almost_eq(_tide.drop(), LowTide.DROP, 0.001)
	assert_true(_tide.visible)
	_tide.pass_time(1.0)
	assert_false(_tide.pass_time(1.0), "it stays there")
	_tide.show_tide(false)
	_tide.pass_time(LowTide.TAKES * 2.0)
	assert_eq(_tide.drop(), 0.0)
	assert_false(_tide.visible)


func test_at_once_for_whoever_comes_later() -> void:
	_tide.show_tide(true, true)
	assert_eq(_tide.drop(), LowTide.DROP)
	assert_true(_tide.visible)
	_tide.show_tide(false, true)
	assert_eq(_tide.drop(), 0.0)
	assert_false(_tide.visible)


func test_things_lie_where_the_sea_was() -> void:
	var beach := Vector2(EDGE, 0.0)
	var things := _lying([beach])
	assert_gt(things.size(), 20)
	var close := 0
	for at in things:
		assert_between(at.y, SEA - LowTide.DROP, SEA, "dry at low tide, under water at high")
		assert_almost_eq(at.y, _ground(at.x, at.z), 0.001, "on the ground")
		close += int(Vector2(at.x, at.z).distance_to(beach) < LowTide.BEACH)
	assert_gt(close * 3, things.size(), "many of them at the beach")
	assert_eq(_lying([beach]), things, "the same after the coast is drawn again")


func test_an_island_without_a_beach_has_some_too() -> void:
	assert_gt(_lying([]).size(), 5)


func test_strewing_again_replaces_what_lay_there() -> void:
	for turn in 2:
		_tide.strew([], EDGE, _ground, SEA)
		await wait_physics_frames(2)
		var kinds := _tide.get_child_count()
		assert_between(kinds, 1, LowTide.KINDS.size())
