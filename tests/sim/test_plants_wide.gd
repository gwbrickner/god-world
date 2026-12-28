extends GutTest
## Plants on the wide island (#728): his meadow stays, and the land around it isn't bare.

const IslandView := preload("res://client/island_view.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const SUMMER := "summer day 5, year 1, 12:00"

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_model.apply("welcome", {"world_id": "one world", "time_text": SUMMER, "speed": SPEED}, 0)


func _show(radius: float, places := []) -> void:
	var island := {"island_radius": radius, "places": places, "villagers": []}
	_model.apply("world_static", island, 0)
	var body := {"time_text": SUMMER, "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body, _model.tick + 1)
	_view._daylight.skip()
	_view._process(0.1)
	_view._plants.finish()


## Where every plant of these kinds stands.
func _plants(kinds: Array) -> Array:
	var found := []
	for plants: Array in _view._plants._kept.values():
		for plant: Object in plants:
			if plant.kind in kinds:
				found.append(_view._plants._place_of(plant).origin)
	return found


func _within(area: Rect2, spots: Array) -> int:
	return (
		spots
		. filter(func(spot: Vector3) -> bool: return area.has_point(Vector2(spot.x, spot.z)))
		. size()
	)


func _spots_within(radius: float, kinds: Array) -> Dictionary:
	var found := {}
	for spot: Vector3 in _plants(kinds):
		if Vector2(spot.x, spot.z).length() < radius:
			found[Vector2(spot.x, spot.z)] = true
	return found


func test_his_meadow_stays_when_the_island_gets_wider() -> void:
	var kinds := ["grass", "grass_02", "tall_grass", "daisies", "poppy", "bush", "rock"]
	_show(60.0)
	var before := _spots_within(48.0, kinds)
	assert_gt(before.size(), 10000)
	_show(120.0)
	var after := _spots_within(48.0, kinds)
	var gone := before.keys().filter(func(spot: Vector2) -> bool: return spot not in after)
	assert_eq(gone, [], "nothing he knows is gone")
	assert_lt(after.size() - before.size(), 5, "and nothing new stands in between")


func test_plants_grow_as_far_as_the_wide_island_goes() -> void:
	_show(120.0)
	var kinds := ["grass", "grass_02", "grass_03", "tall_grass", "daisies", "bush"]
	var by_part := {}
	for spot: Vector3 in _plants(kinds):
		var flat := Vector2(spot.x, spot.z)
		assert_lt(flat.length(), 120.5)
		if flat.length() > 60.0:
			var part := [
				mini(int(flat.length() / 20.0), 5), int(fposmod(flat.angle(), TAU) / TAU * 8.0)
			]
			by_part[part] = by_part.get(part, 0) + 1
	assert_eq(by_part.size(), 3 * 8, "all around, and up to the shore")
	assert_gt(by_part.values().min(), 300)
	assert_eq(_plants(["dune_grass"]).filter(_is_old_shore).size(), 0, "no shore in the meadow")
	assert_gt(_plants(["dune_grass"]).size(), 500)


static func _is_old_shore(spot: Vector3) -> bool:
	return Vector2(spot.x, spot.z).length() < 80.0


func test_people_can_build_far_out_too() -> void:
	_show(120.0)
	assert_true(_view._plants.is_free(Vector2(95.0, 0.0)))
	assert_false(_view._plants.is_free(Vector2(0.0, 121.0)), "the sea")
	var house := {"id": "house_1", "label": "", "x": 95.0, "z": 0.0, "radius": 4}
	house.merge({"provides": ["sleep"], "building": "house", "w": 6, "d": 5})
	_show(120.0, [house])
	assert_false(_view._plants.is_free(Vector2(95.0, 0.0)))
	assert_eq(_within(Rect2(93.1, -1.9, 3.8, 3.8), _plants(["grass", "grass_02", "daisies"])), 0)
	assert_gt(_within(Rect2(90.0, -5.0, 10.0, 10.0), _plants(["grass"])), 30, "along its walls")


## Blocks save a lot of looking, but the map has to be the same as with every cell looked at.
func test_the_map_of_low_ground_misses_nothing() -> void:
	_show(120.0)
	var heights := []
	for i in 120 * 120:
		var at := Vector2(i % 120 - 59.5, i / 120 - 59.5) * 2.0
		var hilly := 120.0 * sin(at.x * 0.11) * cos(at.y * 0.13) + 90.0
		heights.append(int(hilly * clampf((120.0 - at.length()) / 10.0, 0.0, 1.0)))
	var ground := {"size": 120, "cell": 2.0, "heights": heights, "trodden": [], "water": []}
	_model.apply("ground", ground, 0)
	_view._process(0.1)
	var plants := _view._plants
	plants.finish()
	var wrong := 0
	for i in plants._low.size():
		var cell := Vector2(i % plants._wide, i / plants._wide) + Vector2(0.5, 0.5)
		var at := cell * plants.CELL - plants._half()
		wrong += int((plants._over_low(at) < 0.0) != (plants._low[i] == 1))
	assert_eq(wrong, 0)
	var sea := plants._low.size() - PI * pow(120.0 / plants.CELL, 2.0)
	assert_gt(plants._low.count(1), int(sea) + 300, "the sea, the beach and some bays")


func test_what_is_far_out_ends_sooner() -> void:
	for radius: float in [60.0, 120.0]:
		_show(radius)
		var limited := {}
		for drawn: Array in _view._plants._drawn.values():
			for many: MultiMeshInstance3D in drawn:
				if many.visibility_range_end == _view._plants.OUTSIDE_FADES_AT:
					limited[many.get_meta("kind")] = true
		assert_eq(limited.is_empty(), radius == 60.0, "only what's new")
		assert_false("bush" in limited or "rock" in limited, "one sees these from high up")


func test_a_path_is_as_sharp_on_a_wide_island() -> void:
	for size: int in [60, 120]:
		_model.worn.apply({"size": size, "cell": 2.0, "trodden": range(size * size).map(_nothing)})
		assert_eq(_model.worn.texture().get_width(), size * 4, "half a metre for each point")


static func _nothing(_cell: int) -> int:
	return 0
