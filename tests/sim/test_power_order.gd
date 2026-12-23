extends GutTest
## The order of the cards with the god's powers (#646).

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const PowerMenu := preload("res://client/power_menu.gd")
const PowerOrder := preload("res://client/power_order.gd")
const ViewModel := preload("res://client/view_model.gd")

var _model: ViewModel


func before_each() -> void:
	_model = ViewModel.new()
	_model.weather = {"kind": "clear"}
	_model.powers = NewWorld.create(Content.load_object("config", "world")).powers.describe()


func _sorted() -> Dictionary:
	var found := {}
	for section: Array in PowerOrder.sections(_model.powers, _model):
		found[section[0]] = section[1].map(func(one: Dictionary) -> String: return one["id"])
	return found


func test_on_a_quiet_first_day_the_gifts_come_first_and_stand_together() -> void:
	var found := _sorted()
	assert_eq(found.keys()[0], PowerOrder.GIFTS)
	assert_eq(found[PowerOrder.GIFTS], ["gift_food", "gift_stone", "gift_tools", "gift_wood"])
	assert_eq(found[PowerOrder.ANGER], ["warn", "withhold", "hardship", "sign", "strike"])
	assert_eq(found.keys()[-1], PowerOrder.LATER)
	for id: String in ["bless_building", "bless_field", "calm_storm", "clear_sky", "heal"]:
		assert_has(found[PowerOrder.LATER], id)
	var count := 0
	for ids: Array in found.values():
		count += ids.size()
	assert_eq(count, _model.powers.size(), "each of them once")


func test_what_helps_right_now_comes_before_everything() -> void:
	_model.weather = {"kind": "storm"}
	_model.projects = [{"id": "site"}]
	_model.villagers["tom"] = ViewModel.Villager.new()
	_model.villagers["tom"].health = "hurt"
	var found := _sorted()
	assert_eq(found.keys()[0], PowerOrder.NOW)
	for id: String in ["bless_building", "calm_storm", "clear_sky", "heal"]:
		assert_has(found[PowerOrder.NOW], id)
	assert_eq(found[PowerOrder.LATER], ["bring_rain", "bless_field"])


func test_short_groups_stand_side_by_side() -> void:
	var menu: PowerMenu = add_child_autofree(PowerMenu.new())
	_model.powers = _model.powers.filter(
		func(one: Dictionary) -> bool:
			return one["id"] in ["gift_wood", "gift_food", "dream", "warn"]
	)
	menu.show_powers(_model)
	menu.button.pressed.emit()
	for i in 4:
		menu.show_powers(_model)
		await get_tree().process_frame
	var up := func(id: String) -> float: return menu._cards[id].global_position.y
	assert_eq(up.call("gift_wood"), up.call("dream"))
	assert_eq(up.call("dream"), up.call("warn"))
	assert_gt(menu._cards["warn"].global_position.x, menu._cards["dream"].global_position.x)


func test_the_weather_decides() -> void:
	_model.weather = {"kind": "cloudy", "coming": "storm"}
	assert_eq(_sorted()[PowerOrder.NOW], ["calm_storm"], "before it's there")
	for id: String in ["clear_sky", "bring_rain"]:
		assert_has(_sorted()[PowerOrder.ALWAYS], id)
	_model.weather = {"kind": "drought"}
	assert_eq(_sorted()[PowerOrder.NOW], ["bring_rain"])


func test_the_cards_move_only_while_they_are_closed() -> void:
	var menu: PowerMenu = add_child_autofree(PowerMenu.new())
	menu.show_powers(_model)
	menu.button.pressed.emit()
	var card: Control = menu._cards["calm_storm"]
	_model.weather = {"kind": "storm"}
	menu.show_powers(_model)
	assert_same(menu._cards["calm_storm"], card)
	menu.button.pressed.emit()
	menu.button.pressed.emit()
	assert_eq(menu._shown_order[0][0], PowerOrder.NOW)
	assert_ne(menu._cards["calm_storm"], card)
