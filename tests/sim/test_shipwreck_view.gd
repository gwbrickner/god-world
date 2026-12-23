extends GutTest
## The beginning on the beach as the app shows it (#385).

const IslandView := preload("res://client/island_view.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Shipwreck := preload("res://client/shipwreck.gd")
const Square := preload("res://client/square.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null}
const FIRE := {
	"id": "well",
	"label": "The campfire",
	"looks_like": "campfire",
	"x": 0.0,
	"z": 0.0,
	"radius": 2.0
}
const WRECK := {"id": "wreck", "label": "The wreck", "x": -16.0, "z": 47.0, "radius": 4.0}

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_model.apply("welcome", {"world_id": "beach", "time_text": "", "speed": SPEED}, 0)


func _places(places: Array) -> void:
	var all := places.map(
		func(place: Dictionary) -> Dictionary: return place.merged({"provides": []})
	)
	var who := [{"id": "tom", "name": "Tom", "family": "a"}]
	_model.apply("world_static", {"island_radius": 60.0, "places": all, "villagers": who}, 0)


func _at(clock: String, tick: int, more := {}, doing := "") -> void:
	var tom := {"id": "tom", "x": -16.0, "z": 44.0, "activity": "", "needs": {}, "place": "wreck"}
	if not doing.is_empty():
		tom["doing"] = doing
	var time := "spring day 1, year 1, %s" % clock
	var body := {"time_text": time, "speed": SPEED, "villagers": [tom]}
	body["minute_of_day"] = clock.left(2).to_int() * 60
	_model.apply("snapshot", body.merged(more, true), tick)
	_view._daylight.skip()
	_view._process(0.1)


func test_a_campfire_stands_in_the_middle_and_burns_as_it_should() -> void:
	_places([FIRE, WRECK])
	_at("12:00", 1)
	var campfire: PlacedModel = _view.place_shapes["well"]
	assert_true(Shipwreck.is_campfire(campfire))
	assert_true(campfire.is_showing("burning"))
	var fire: Node3D = campfire.get_node("Fire")
	var by_day: float = fire.bright
	_at("22:00", 2)
	assert_gt(fire.bright, by_day)
	var light: OmniLight3D = fire.find_children("*", "OmniLight3D", true, false)[0]
	fire._process(0.1)
	assert_true(light.shadow_enabled, "people around it throw shadows at night")
	var tripod: MeshInstance3D = campfire.find_children("stones_lod0", "", true, false)[0]
	var top := (tripod.global_transform * tripod.get_aabb()).end.y
	assert_gt(light.global_position.y, top, "or its legs throw shadows as wide as houses")
	var at_night := light.light_energy
	assert_true(campfire.is_showing("burning"))
	_at("03:00", 3)
	assert_true(campfire.is_showing("glowing"), "it's let down for the night")
	assert_false(campfire.is_showing("burning"))
	_at("12:00", 4, {"weather": {"kind": "rain"}})
	assert_true(campfire.is_showing("glowing"))
	_at("12:00", 5)
	fire._process(0.1)
	assert_false(light.shadow_enabled, "by day the sun has them")
	assert_lt(light.light_energy, at_night / 4.0, "and no fire colours the grass")


func test_a_village_with_a_well_has_no_fire_in_the_middle() -> void:
	var well := FIRE.duplicate()
	well.erase("looks_like")
	_places([well])
	_at("12:00", 1)
	assert_false(Shipwreck.is_campfire(_view.place_shapes["well"]))
	_places([FIRE.merged({"looks_like": "something new"}, true)])
	_at("12:00", 2)
	assert_true(_view.place_shapes["well"] is PlacedModel, "a well, if there's no such model")


func test_a_lantern_hangs_in_the_wreck_while_somebody_sleeps_there() -> void:
	_places([FIRE, WRECK])
	var wreck := func() -> bool: return _view.place_shapes["wreck"]._is_lit
	_at("23:00", 1, {}, "sleep")
	assert_true(wreck.call())
	_at("23:00", 2, {}, "think")
	assert_false(wreck.call())
	_at("12:00", 3, {}, "sleep")
	assert_false(wreck.call(), "nobody needs it by day")


func test_the_wreck_comes_apart_over_some_hours() -> void:
	_places([FIRE, WRECK])
	_at("08:00", 100, {"stores": {"wreck": {"food": 5}}})
	var wreck: PlacedModel = _view.place_shapes["wreck"]
	assert_true(wreck.is_showing("full"))
	assert_true(wreck.is_showing(PlacedModel.GOODS))
	_places([FIRE])
	_at("08:00", 101)
	assert_false("wreck" in _view.place_shapes, "nobody clicks on it any more")
	assert_true(wreck.is_showing("full"))
	assert_false(wreck.is_showing(PlacedModel.GOODS), "they've taken those along")
	_at("11:00", 281)
	assert_true(wreck.is_showing("half"))
	_at("15:00", 521)
	assert_true(wreck.is_showing("low"))
	_at("19:00", 761)
	assert_true(wreck.is_queued_for_deletion())
	assert_null(_view._shipwreck._remains)


func test_who_connects_again_finds_the_beach_as_it_is() -> void:
	_places([FIRE, WRECK])
	_at("08:00", 100)
	_model.apply("welcome", {"world_id": "beach", "time_text": "", "speed": SPEED}, 0)
	_places([FIRE])
	_at("08:00", 101)
	assert_null(_view._shipwreck._remains)


## The heights all around where the ship lay, along the beach and out to the sea.
func _beach() -> Array[float]:
	var found: Array[float] = []
	for x in range(-32, 1, 2):
		for z in range(36, 62, 2):
			found.append(_model.hills.height_at(x, z))
	return found


func test_the_beach_is_the_same_before_during_and_after() -> void:
	var landing := {"id": "landing", "looks_like": "landing", "label": "The landing"}
	landing.merge({"x": WRECK["x"], "z": WRECK["z"], "radius": 4.0})
	var heights := range(3600).map(func(i: int) -> int: return 150 + i % 60)
	var ground := {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}
	_places([FIRE])
	_model.apply("ground", ground, 0)  # the island comes first, as the sim sends it
	_at("08:00", 99)
	var without := _beach()
	_places([FIRE, WRECK])
	_at("08:00", 100)
	var before := _beach()
	assert_ne(before, without, "the ship lies in a bay of its own")
	_places([FIRE, landing])
	_at("08:00", 101)
	assert_eq(_beach(), before, "while it comes apart")
	assert_false("landing" in _view.place_shapes, "nothing stands there")
	assert_eq(_model.places.size(), 1, "and no list offers it")
	_at("20:00", 900)
	assert_null(_view._shipwreck._remains)
	assert_eq(_beach(), before, "and afterwards")

	var later := ViewModel.new()
	var view: IslandView = add_child_autofree(IslandView.new(later))
	view.set_process(false)
	var all := [FIRE, landing].map(
		func(place: Dictionary) -> Dictionary: return place.merged({"provides": []})
	)
	later.apply("welcome", {"world_id": "beach", "time_text": "", "speed": SPEED}, 0)
	later.apply("world_static", {"island_radius": 60.0, "places": all, "villagers": []}, 0)
	later.apply("ground", ground, 0)
	later.apply("snapshot", {"time_text": "", "speed": SPEED, "villagers": []}, 5000)
	view._process(0.1)
	_model = later
	assert_eq(_beach(), before, "for somebody who comes years later too")


func test_a_waterhole_goes_up_in_its_stages() -> void:
	var model := _view._library.make("waterhole", {"id": "h", "x": 0.0, "z": 0.0})
	assert_eq(model.stages(), ["shaft", "rim"])
	model.show_stage(0, 0.2)
	assert_true(model.is_showing("shaft"))
	assert_false(model.is_showing("rim"))
	model.free()


func _house(number: int, x: float) -> Dictionary:
	var house := {"id": "house_%d" % number, "label": "A house", "x": x, "z": 14.0, "radius": 4.0}
	return house.merged({"building": "house", "w": 6, "d": 5})


func test_nothing_stands_around_until_the_second_house() -> void:
	var homes := [{"place": "house_1", "beds": 4, "residents": ["tom"]}]
	_places([FIRE, WRECK, _house(1, 14.0)])
	_at("12:00", 1, {"houses": homes})
	assert_eq(_view._surroundings.square.get_child_count(), 0)
	for id: String in ["well", "house_1"]:
		assert_null(_view.place_shapes[id].get_node_or_null("Yard"), id)
	_places([FIRE, WRECK, _house(1, 14.0), _house(2, -14.0)])
	_at("12:00", 2, {"houses": homes})
	assert_gt(_view._surroundings.square.get_child_count(), 0)
	assert_not_null(_view.place_shapes["house_1"].get_node_or_null("Yard"))


func test_the_app_opens_at_the_wreck_until_the_first_house() -> void:
	_places([FIRE, WRECK])
	_at("08:00", 1)
	var wreck := Vector2(WRECK["x"], WRECK["z"])
	var camera := _view._camera
	var from := Vector2(camera.position.x, camera.position.z)
	assert_lt(from.distance_to(wreck), 16.0)
	assert_lt(from.length(), wreck.length(), "from inland, so the sea is behind it")
	var ahead := Vector2(-camera.basis.z.x, -camera.basis.z.z)
	assert_lt(absf(ahead.angle_to(wreck - from)), 0.05)
	_places([FIRE, WRECK, _house(1, 14.0)])
	var village := _view.viewpoint.village().origin
	assert_lt(Vector2(village.x, village.z).length(), 13.0, "then by the fire")


func test_people_with_nothing_have_next_to_nothing_around_the_fire() -> void:
	var ways: Array[Vector2] = [Vector2(20.0, 0.0)]
	var is_free := func(_room: Rect2) -> bool: return true
	var few := Square.lay_out("w", ways, is_free, 0).size()
	assert_eq(few, 1)
	assert_gt(Square.lay_out("w", ways, is_free, 1).size(), few)
	assert_eq(Square.lay_out("w", ways, is_free, 5).size(), Square.GROUPS.size())
