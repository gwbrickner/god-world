extends "people_case.gd"
## What one sees when he punishes somebody, besides the lightning (#725).

const FlyingBits := preload("res://client/flying_bits.gd")
const HisAnger := preload("res://client/his_anger.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const TornRoof := preload("res://client/look/torn_roof.gd")
const Yard := preload("res://client/yard.gd")

const LOOKS := {"tom": {"body": "adult"}, "ana": {"body": "adult"}}
const FAST := {"mode": "fast", "until_tick": null, "until_text": null}
const FIELD := {"id": "field", "building": "field", "label": "", "x": 20.0, "z": -20.0}
const HOUSE := {"id": "home", "building": "house", "label": "", "x": -10.0, "z": -20.0}

var _anger: HisAnger
var _news := []


func before_each() -> void:
	super()
	_news = []
	_anger = _view._anger
	var field := FIELD.merged({"w": 8, "d": 6, "look": 0, "radius": 5.0, "provides": []})
	var house := HOUSE.merged({"w": 6, "d": 5, "look": 0, "radius": 4.0, "provides": []})
	_introduce(LOOKS, [field, house])
	_live()


func _live(home := {}, more := {}) -> void:
	var here := {"place": "home", "residents": ["tom"], "hearth": false, "lamp": true}
	var body := {"houses": [here.merged(home)], "season": "summer", "season_day": 5, "year": 1}
	_snapshot({"x": 0.0, "z": 5.0}, {"x": 2.0, "z": 5.0}, body.merged(more, true))
	_view._process(0.02)


func _punish(look: String, at: Vector2, ago := 0) -> void:
	var entry := {"kind": "punished", "text": "", "tick": _tick - ago, "villager_ids": ["tom"]}
	entry.merge({"look": look, "x": at.x, "z": at.y, "cause": "god"})
	_news.append(entry)
	_model.apply("happenings", {"happenings": _news.slice(-1)}, _tick)
	_view._process(0.02)


func _house() -> PlacedModel:
	return _view.place_shapes["home"]


func test_a_warning_makes_them_look_up_into_soft_light() -> void:
	_punish("warning", Vector2(0.0, 5.0))
	assert_eq(_anger._rays.size(), 1)
	var ray: Node3D = _anger._rays[0][0]
	_wait(1.5)
	assert_gt(ray.strong, 0.5)
	assert_almost_eq(Vector2(ray.position.x, ray.position.z), _flat(), Vector2(0.01, 0.01))
	assert_gt(_view._crowd._poses["tom"].looks_for, 0.0)
	assert_gt(_view._crowd._poses["ana"].looks_for, 0.0, "she stands close by")
	_wait(HisAnger.LIGHT)
	assert_eq(_anger._rays.size(), 0)


func test_hail_falls_on_the_field_and_nowhere_else_and_melts() -> void:
	_punish("hail", Vector2(20.0, -20.0))
	assert_eq(_anger._lying.size(), 1)
	var hail: FlyingBits = _anger._lying[0][0]
	var moments := [0.0, 0.0]
	for bit in hail._bits:
		var last := hail.place_of(bit, hail.seconds)
		assert_almost_eq(last.y, bit.ground, 0.001, "it lies on the ground")
		assert_between(last.x, 16.0, 24.0)
		assert_between(last.z, -23.0, -17.0)
		assert_gt(hail.place_of(bit, bit.starts).y, bit.ground + 5.0, "it comes from above")
		for i in 40:
			assert_gte(hail.place_of(bit, i * 0.25).y, bit.ground - 0.001, "never under it")
		moments[0] = maxf(moments[0], bit.starts)
	assert_gt(moments[0], HisAnger.HAIL_FALLS - 1.0, "for some seconds")
	hail.skip()  # it goes by real frames, and there are none here
	_tick += HisAnger.MELTS_IN * 3 / 4
	_live()
	assert_lt(hail.multimesh.visible_instance_count, HisAnger.GRAINS / 2)
	_tick += HisAnger.MELTS_IN
	_live()
	assert_eq(_anger._lying.size(), 0)


func test_a_broken_tool_lies_at_their_feet_for_a_while() -> void:
	seed(1)  # how soon they notice is luck, and at once would be too soon to be seen here
	_punish("broken_tool", Vector2(0.0, 5.0))
	var tool: Node3D = _anger._lying[0][0]
	assert_almost_eq(Vector2(tool.position.x, tool.position.z).distance_to(_flat()), 0.55, 0.05)
	assert_eq(_view._crowd._poses["tom"].reaction, "flinch")
	_tick += HisAnger.LIES + 1
	_live()
	assert_eq(_anger._lying.size(), 0)


func test_a_torn_roof_is_open_first_and_then_has_a_cloth() -> void:
	_live({"torn": true})
	_anger._torn["home"].free()
	_anger._torn.clear()
	_punish("torn_roof", Vector2(-10.0, -20.0))
	assert_eq(_anger._lying.size(), 1, "straw flies")
	_live({"torn": true})
	var cloth := func() -> bool:
		return _anger._torn["home"].find_child("cloth_lod0", true, false).visible
	assert_eq(_anger._torn["home"].get_parent(), _house())
	assert_false(cloth.call())
	_tick += HisAnger.COVERED_AFTER
	_live({"torn": true})
	assert_true(cloth.call())
	_live()
	assert_eq(_anger._torn.size(), 0, "mended")


func test_whoever_comes_later_sees_only_what_is_left() -> void:
	_tick += 500
	_live({"torn": true})
	assert_true(_anger._torn["home"].find_child("cloth_lod0", true, false).visible)
	_punish("warning", Vector2(0.0, 5.0), 30)
	_punish("torn_roof", Vector2(-10.0, -20.0), 30)
	assert_eq(_anger._rays.size() + _anger._lying.size(), 0)
	_punish("hail", Vector2(20.0, -20.0), 30)
	assert_true((_anger._lying[0][0] as FlyingBits).is_over(), "it lies there already")
	_punish("hail", Vector2(20.0, -20.0), 30)
	assert_eq(_anger._lying.size(), 1, "the same news again")


func test_nothing_flies_in_fast_speed() -> void:
	_live({}, {"speed": FAST})
	_punish("warning", Vector2(0.0, 5.0))
	_punish("torn_roof", Vector2(-10.0, -20.0))
	assert_eq(_anger._rays.size() + _anger._lying.size(), 0)


func test_a_home_that_he_has_turned_away_from() -> void:
	_live()
	var flowers: Array = _house().get_node(Yard.YARD).get_children().filter(
		func(thing: Node) -> bool: return thing.has_meta(Yard.FLOWER)
	)
	assert_gt(flowers.size(), 0)
	var high: float = flowers[0].scale.y
	_tick += 60
	_live({"turned_away": true})
	assert_between(_anger._away["home"], 0.02, 0.2, "one notices it slowly")
	_tick += int(HisAnger.TURNS_IN)
	_live({"turned_away": true})
	assert_almost_eq(_house().lamp_share, 1.0 - HisAnger.LESS_LAMP, 0.01)
	assert_almost_eq(flowers[0].scale.y, high * HisAnger.HANGING, 0.01)
	var walls: MeshInstance3D = _house().find_child("walls_lod0", true, false)
	assert_almost_eq(walls.get_instance_shader_parameter("shaded") as float, HisAnger.DARKER, 0.001)
	_tick += int(HisAnger.TURNS_IN) + 1
	_live()
	assert_almost_eq(flowers[0].scale.y, high, 0.001, "they stand up again")
	assert_eq(_house().lamp_share, 1.0)
	assert_eq(_anger._away.size(), 0)


func test_every_word_of_the_sim_has_something_to_see() -> void:
	var words := FileAccess.get_file_as_string("res://punishments.gd")
	for look: String in ["warning", "hail", "broken_tool", "torn_roof", "lightning"]:
		assert_string_contains(words, '"%s"' % look)
