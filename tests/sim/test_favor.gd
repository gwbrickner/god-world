extends GutTest
## Too much help from the god, and favorites (#327).

const Content := preload("res://content.gd")
const Favor := preload("res://favor.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const FAR := Vector2(-40, 0)

var _config: Dictionary
var _world: World
var _favor: Favor


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_favor = _world.favor
	_world.stores._change(_world.entities["food_store"].stock, "food", 1000)


func _days(count: int) -> void:
	for i in count:
		_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
		_favor.step(_world)


func _home(family: String) -> Vector2:
	return (_world.entities["%s_house" % family] as Place).position + Vector2(5, 0)


func test_gifts_add_up_and_wear_off() -> void:
	var at := {"x": 6, "z": 5}
	assert_true(_world.powers.use({"power": "gift_wood", "at": at, "count": 80}, _world)["done"])
	assert_eq(_favor.help, 2.0, "twice the usual size")
	_days(1)
	assert_almost_eq(_favor.help, 1.7, 0.001)
	_days(60)
	assert_eq(_favor.help, 0.0)


func test_a_lot_of_help_makes_people_slow_and_ask_for_more() -> void:
	_favor.helped(6.0, "wood", FAR, _world)
	assert_eq([_favor.work_pace(), _favor.more_offers()], [1.0, 0], "that much is fine")
	_favor.helped(14.0, "wood", FAR, _world)
	assert_almost_eq(_favor.work_pace(), 0.8, 0.0001)
	assert_eq(_favor.more_offers(), 2)
	assert_eq(_favor.texts(_world), ["People count on you for almost everything"])
	_favor.helped(500.0, "wood", FAR, _world)
	assert_almost_eq(_favor.work_pace(), 0.8, 0.0001, "it can't get worse")


func test_help_in_need_does_not_count() -> void:
	_world.sickness.is_outbreak = true
	_favor.helped(5.0, "wood", FAR, _world)
	assert_eq(_favor.help, 0.0)
	_world.sickness.is_outbreak = false
	_world.happenings.tell("flood", "Water", [], _world)
	_favor.helped(5.0, "wood", FAR, _world)
	assert_eq(_favor.help, 0.0)
	_world._tick += 4 * DAY
	_favor.helped(5.0, "wood", FAR, _world)
	assert_eq(_favor.help, 5.0, "it's long over")
	_world.entities["food_store"].stock.erase("food")
	_favor.helped(5.0, "food", FAR, _world)
	assert_eq(_favor.help, 5.0, "they were starving")


func test_the_others_mind_a_favorite() -> void:
	_favor.helped(5.0, "wood", _home("holt"), _world)
	assert_eq(_favor.families, {"holt": 5.0})
	assert_eq(_favor.favorite(_world), "holt")
	var tom: Villager = _world.entities["tom"]
	var ana: Villager = _world.entities["ana"]
	var trust := [tom.trust, ana.trust]
	_days(1)
	assert_eq(tom.trust, trust[0])
	assert_almost_eq(ana.trust, trust[1] - 0.01, 0.0001)
	assert_gt(_world.feuds.families.size(), 0, "it feeds the feuds")
	var line := "The Holts get more from you than the others, and people notice"
	assert_has(_favor.texts(_world), line)
	_favor.helped(4.0, "wood", _home("fenn"), _world)
	_favor.helped(4.0, "wood", _home("reed"), _world)
	assert_eq(_favor.favorite(_world), "", "now everyone got some")


func test_each_is_told_once_when_it_begins_and_when_it_is_over() -> void:
	var told := []
	_world.happened.connect(
		func(_w: World, one: Dictionary, _m: String, _h: Dictionary) -> void:
			told.append(one["text"])
	)
	_favor.helped(20.0, "wood", FAR, _world)
	_days(40)
	assert_eq(
		told,
		[
			"People have started waiting for the god's gifts",
			"People do their own work again and don't wait for gifts",
		]
	)


func test_it_is_saved_shown_and_can_be_turned_off() -> void:
	_favor.helped(15.3, "wood", _home("holt"), _world)
	_days(1)
	var copy := Favor.new(_config)
	copy.load_state(JSON.parse_string(JSON.stringify(_favor.save_state(), "", true, true)))
	assert_eq(copy.save_state(), _favor.save_state())
	copy.load_state({})
	assert_eq(copy.help, 0.0)
	var speed := Speed.new(_config["seconds_per_tick"])
	assert_eq(Messages.snapshot(_world, speed)["village_says"].size(), 2)
	_config["favor"]["on"] = false
	_make_world()
	_favor.helped(50.0, "wood", _home("holt"), _world)
	assert_eq([_favor.help, _favor.work_pace(), _favor.more_offers()], [0.0, 1.0, 0])
	assert_does_not_have(Messages.snapshot(_world, speed), "village_says")
