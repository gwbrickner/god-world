extends GutTest
## What the god does, as the app shows it (#509): blessings, healing, dreams, omens and weather.

const Blessing := preload("res://client/look/blessing.gd")
const Client := preload("res://client/client.gd")
const Dream := preload("res://client/look/dream.gd")
const Glimmer := preload("res://client/look/glimmer.gd")
const Healing := preload("res://client/look/healing.gd")
const IslandView := preload("res://client/island_view.gd")
const Landing := preload("res://client/look/landing.gd")
const PowerAim := preload("res://client/power_aim.gd")
const PowerMenu := preload("res://client/power_menu.gd")
const ViewModel := preload("res://client/view_model.gd")

const FIELD := {
	"id": "field_1",
	"label": "",
	"x": 20.0,
	"z": 5.0,
	"radius": 5,
	"provides": [],
	"building": "field",
	"w": 8,
	"d": 6
}
const HOUSE := {
	"id": "holt_house",
	"label": "",
	"x": -15.0,
	"z": 0.0,
	"radius": 4,
	"provides": ["sleep"],
	"building": "house",
	"w": 6,
	"d": 5
}
const MIRA := {"id": "mira", "name": "Mira Holt", "family": "holt"}
const FAST := {"mode": "fast", "until_tick": null, "until_text": null}
const NORMAL := {"mode": "normal", "until_tick": null, "until_text": null}

var _model: ViewModel
var _view: IslandView


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_view._daylight.set_process(false)
	_connect()


func _connect() -> void:
	var hello := {"world_id": "looks", "time_text": "summer day 5, year 1, 12:00", "speed": NORMAL}
	_model.apply("welcome", hello, 0)
	var body := {"island_radius": 60.0, "places": [FIELD, HOUSE], "villagers": [MIRA]}
	_model.apply("world_static", body, 0)


func _snapshot(more := {}) -> void:
	var mira := {"id": "mira", "x": 2.0, "z": 3.0, "activity": "", "needs": {}}
	var body := {"time_text": "summer day 5, year 1, 12:00", "speed": NORMAL, "villagers": [mira]}
	_model.apply("snapshot", body.merged(more, true), maxi(_model.tick, 0) + 1)
	_view._process(0.1)
	_view._daylight._process(0.1)


func _count(kind: Script) -> int:
	return _of(_view, kind).size()


func _of(from: Node, kind: Script) -> Array:
	var found := []
	for child in from.get_children():
		if child.get_script() == kind and not child.is_queued_for_deletion():
			found.append(child)
		found.append_array(_of(child, kind))
	return found


func test_a_blessing_arrives_and_leaves_small_lights_as_long_as_it_lasts() -> void:
	var blessed := {"fields": [{"place": "field_1", "state": "growing", "blessed": true}]}
	_snapshot()
	assert_eq(_count(Glimmer), 0)
	_snapshot(blessed)
	assert_eq([_count(Blessing), _count(Glimmer)], [1, 1])
	var light: Node3D = _of(_view, Glimmer)[0]
	assert_almost_eq(light.position.x, 20.0, 0.5)
	_snapshot(blessed)
	assert_eq([_count(Blessing), _count(Glimmer)], [1, 1], "only once")
	_snapshot({"fields": [{"place": "field_1", "state": "growing"}]})
	assert_eq(light._goal, 0.0, "it fades")
	assert_true(_view._god_looks._glimmers.is_empty())


func test_after_connecting_only_what_stays_is_shown() -> void:
	var gift := {"id": "gift_1", "x": 4.0, "z": 4.0, "item": "wood", "count": 5}
	_snapshot(
		{
			"fields": [{"place": "field_1", "state": "growing", "blessed": true}],
			"dreaming": ["mira"],
			"houses": [{"place": "holt_house", "beds": 4, "residents": ["mira"]}],
			"gifts": [gift]
		}
	)
	assert_eq([_count(Blessing), _count(Glimmer), _count(Landing)], [0, 1, 0])
	assert_eq(_count(Dream), 1)


func test_nothing_of_it_in_fast_speed() -> void:
	_snapshot()
	var gift := {"id": "gift_1", "x": 4.0, "z": 4.0, "item": "wood", "count": 5}
	var all := {
		"fields": [{"place": "field_1", "state": "growing", "blessed": true}],
		"dreaming": ["mira"],
		"omen": {"until_tick": 500},
		"gifts": [gift]
	}
	_snapshot(all.merged({"speed": FAST}))
	for kind: Script in [Blessing, Glimmer, Dream, Landing]:
		assert_eq(_count(kind), 0)
	assert_eq(_view.gifts.shapes.size(), 1, "the gift itself lies there")
	assert_eq(_view._daylight._mood._omen_goal, 0.0)
	_snapshot(all)
	assert_eq(_count(Blessing), 0, "it's too late for that now")
	assert_eq(_count(Glimmer), 1)
	assert_eq(_view._daylight._mood._omen_goal, 1.0)


func test_in_fast_speed_the_land_is_there_at_once() -> void:
	var heights := range(3600).map(func(_i: int) -> int: return 200)
	var ground := {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}
	_model.apply("ground", ground, 1)
	_snapshot({"speed": FAST})
	var spot := 30 * 60 + 30
	_model.apply("ground", {"changed": [[spot, 350, 0, false]]}, 2)
	_view._process(0.1)
	var drawn := _view._land.get_image()
	var highest := 0.0
	for x in drawn.get_width():
		for y in drawn.get_height():
			highest = maxf(highest, drawn.get_pixel(x, y).r)
	assert_gt(highest, 2.5, "the shaders have it, and not only the numbers")


func test_one_dream_over_the_house_until_they_wake_up() -> void:
	var night := {
		"dreaming": ["mira"],
		"houses": [{"place": "holt_house", "beds": 4, "residents": ["mira", "tom"]}]
	}
	_snapshot(night)
	var dream: Node3D = _of(_view, Dream)[0]
	assert_almost_eq(dream.position.x, -15.0, 3.0)
	assert_gt(dream.position.y, 2.0, "over the roof")
	_snapshot({"houses": night["houses"]})
	assert_eq(dream._goal, 0.0)


func test_somebody_who_gets_well_has_lights_around_them() -> void:
	_snapshot()
	_view.heal("mira")
	assert_eq(_of(_view.bodies["mira"], Healing).size(), 1)


func test_only_his_weather_gathers_from_the_horizon() -> void:
	var mood: Object = _view._daylight._mood
	_snapshot({"weather": {"kind": "clear", "temperature": 20}})
	_snapshot({"weather": {"kind": "rain", "temperature": 15}})
	assert_lt(mood._clouds, 0.0, "it just rains")
	_snapshot({"weather": {"kind": "clear", "temperature": 20}})
	_view.expect_his_weather()
	_snapshot({"weather": {"kind": "rain", "temperature": 15}})
	assert_eq(mood._clouds_goal, 1.0)
	assert_gt(_view._daylight._follows_in(), 2.0, "the land gets dark as slowly")
	_view.expect_his_weather()
	_snapshot({"weather": {"kind": "cloudy", "temperature": 18}})
	_snapshot({"weather": {"kind": "clear", "temperature": 20}})
	assert_eq(mood._clouds_goal, 0.0, "and they part again")
	var before: float = mood._clouds
	_snapshot({"weather": {"kind": "storm", "temperature": 15}})
	assert_eq(mood._clouds, before, "the next storm isn't his")


func test_the_ring_is_as_wide_as_what_changes() -> void:
	var aim: PowerAim = autofree(PowerAim.new())
	aim.mark_spot(Vector3.ZERO, 0.0)
	assert_eq(aim._ring.size, PowerAim.SPOT)
	aim.mark_spot(Vector3.ZERO, 8.0)
	assert_almost_eq(aim._ring.size.x * PowerAim.RING_AT, 16.0, 0.01)


func test_the_words_fit_what_a_power_is_for_and_a_card_gets_stronger() -> void:
	var menu: PowerMenu = autofree(PowerMenu.new())
	var power := {"id": "bless", "label": "Bless", "line": "", "needs": "place", "dangerous": false}
	menu.pick(power.merged({"on": "field"}))
	menu._shown_names = [[0, "The field", "field_1"]]
	menu._show_sheet()
	assert_eq(menu.hint(), "Click a field.")
	_model.powers = [power]
	menu.show_powers(_model)
	var card: Control = menu._grid.get_child(0)
	var button: Button = card.get_child(1)
	button.mouse_entered.emit()
	assert_lt(card.self_modulate.get_luminance(), 1.0)
	assert_eq(card.modulate, Color.WHITE, "the writing stays as it is")
	button.mouse_exited.emit()
	assert_eq(card.self_modulate, Color.WHITE)


func test_a_roof_without_walls_hides_a_spot_too_but_a_quarry_does_not() -> void:
	var well := {"id": "well", "label": "", "x": 0.0, "z": 0.0, "radius": 1.5, "provides": []}
	var quarry := {"id": "quarry_1", "label": "", "x": 30.0, "z": 0.0, "radius": 5}
	quarry = quarry.merged({"provides": []})
	var body := {"island_radius": 60.0, "places": [well, quarry], "villagers": [MIRA]}
	_model.apply("world_static", body, 0)
	_snapshot({"resources": {"quarry_1": 300}})
	var camera := _view._camera
	for expected: Array in [["well", false], ["quarry_1", true]]:
		var is_it := func(place: Dictionary) -> bool: return place["id"] == expected[0]
		var place: Dictionary = _model.places.filter(is_it)[0]
		var middle := _model.on_ground(Vector2(place["x"], place["z"]))
		camera.position = middle + Vector3(0.0, 5.0, 9.0)
		camera.look_at(middle + Vector3.UP * 1.2)
		var at := camera.unproject_position(middle + Vector3.UP * 1.2)
		assert_eq(_view.ground_at(at).is_finite(), expected[1], expected[0])
