extends GutTest
## The workshop, the tools made there, and what they do (decision 0028, point 8).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const PLENTY := {"food": 300, "wood": 60, "stone": 40, "clay": 20, "fibre": 20}

var _world: World
var _texts := {}  # what villagers were doing


func before_each() -> void:
	_texts = {}
	_world = _new_world(PLENTY)


func _new_world(stock: Dictionary) -> World:
	var config := Content.load_object("config", "world")
	config["starting_stock"] = {"food_store": stock}
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _villager(id: String) -> Villager:
	return _world.entities[id]


func _add_workshop() -> Place:
	var spot := Construction.find_site("workshop", _world.entities["food_store"], _world)
	var shop := Construction.begin("workshop", spot, _world)
	shop.finish(Construction.kind("workshop")["place"])
	return shop


func _adults() -> Array:
	return _world.entities_of("villager").filter(_world.routine.work.is_worker)


func _tools_in_use(world: World) -> int:
	return (
		world
		. entities_of("villager")
		. filter(func(villager: Villager) -> bool: return villager.tool_uses > 0.0)
		. size()
	)


func _run_until(minute: int) -> void:
	while _world.tick < minute:
		_world.step()
		for villager: Villager in _adults():
			_texts[Messages.activity_text(villager, _world)] = true


func _step_until(done: Callable, most := 3 * DAY) -> void:
	for i in most:
		if done.call():
			return
		_world.step()
	fail_test("never happened")


func _count_all(item: String) -> int:
	var count: int = _world.stores.totals(_world).get(item, 0) + _world.stores.used.get(item, 0)
	for villager: Villager in _world.entities_of("villager"):
		count += villager.carrying.get(item, 0)
	return count


func test_a_toolmaker_makes_tools_until_there_are_enough() -> void:
	_add_workshop()
	_run_until(120)
	var makers := _adults().filter(func(v: Villager) -> bool: return v.job == "toolmaker")
	assert_eq(makers.size(), 1, "one can make enough in a day")
	_run_until(3 * DAY)
	var made: int = _world.stores.made["tool"]
	assert_gt(made, 4, "%s" % [_world.stores.made])
	assert_eq(_count_all("tool") + _tools_in_use(_world), made)
	assert_gt(_tools_in_use(_world), 0)
	assert_lte(_world.stores.totals(_world).get("tool", 0), 4)
	for item: String in ["wood", "stone"]:
		assert_eq(_count_all(item), _world.stores.made[item])
	assert_has(_texts, "making tools at the workshop")


func test_nobody_makes_tools_without_a_workshop() -> void:
	_run_until(DAY)
	assert_does_not_have(_world.stores.made, "tool")
	assert_true(_adults().all(func(v: Villager) -> bool: return v.job != "toolmaker"))


func test_buildings_come_before_tools() -> void:
	_world = _new_world({"food": 300, "wood": 20, "stone": 20})
	_add_workshop()
	var spot := Construction.find_site("house", null, _world)
	Construction.begin("house", spot, _world)  # takes 40 wood
	_run_until(100)
	assert_true(_adults().all(func(v: Villager) -> bool: return v.job != "toolmaker"))


## A game day of gathering at the forest, by someone who always has a tool or never.
func _wood_in_a_day(uses: float) -> int:
	var world := _new_world({"food": 300})
	var tom: Villager = world.entities["tom"]
	world.routine.work.set_job(tom, "woodcutter")
	var before: int = world.stores.made.get("wood", 0)
	while world.tick < DAY:
		tom.tool_uses = uses
		for other: Villager in world.entities_of("villager"):
			if other != tom:
				other.has_fixed_job = true
				other.job = "gatherer"
		world.step()
	return world.stores.made.get("wood", 0) - before


func test_a_tool_makes_gathering_faster() -> void:
	var without := _wood_in_a_day(0.0)
	var with_one := _wood_in_a_day(1000.0)
	gut.p("wood in a day: %d without, %d with" % [without, with_one])
	assert_gt(with_one, without * 1.15, "walking takes as long as ever")


func test_a_tool_wears_out() -> void:
	_world.stores.make(_villager("tom"), "tool", 1)
	_world.stores.start_using(_villager("tom"), "tool")
	_villager("tom").tool_uses = 2.0
	assert_eq(_world.tools.speed_of(_villager("tom")), 1.5)
	var detail := Messages.villager_detail(_world, "x", "tom")
	assert_eq(detail["villager"]["tool"], 2)
	_world.tools.wear(_villager("tom"), 1.0, _world)
	assert_does_not_have(_world.stores.used, "tool")
	_world.tools.wear(_villager("tom"), 1.0, _world)
	assert_eq(_world.stores.used["tool"], 1)
	assert_eq(_world.tools.speed_of(_villager("tom")), 1.0)
	_world.tools.wear(_villager("tom"), 1.0, _world)
	assert_eq(_world.stores.used["tool"], 1, "only once")
	assert_does_not_have(Messages.villager_detail(_world, "x", "tom")["villager"], "tool")


func test_builders_are_faster_with_one() -> void:
	var minutes := []
	for uses: float in [0.0, 1000.0]:
		_world = _new_world(PLENTY)
		var spot := Construction.find_site("house", _world.entities["food_store"], _world)
		var site := Construction.begin("house", spot, _world)
		site.project["delivered"] = {"wood": 40, "stone": 10}
		var keep := func() -> bool:
			for villager: Villager in _adults():
				villager.tool_uses = uses
			return site.is_built()
		_step_until(keep)
		minutes.append(_world.tick)
	gut.p("a house is done after %s minutes" % [minutes])
	assert_lt(minutes[1], minutes[0])


func test_two_can_not_get_the_same_last_tool() -> void:
	_world = _new_world({"food": 300, "tool": 1})
	_run_until(DAY)
	assert_eq(_count_all("tool") + _tools_in_use(_world), 1)
	assert_has(_texts, "fetching a tool from the food store")


func test_a_tool_and_a_batch_survive_a_save() -> void:
	_add_workshop()
	var is_making := func() -> bool:
		return _adults().any(func(v: Villager) -> bool: return v.task.get("minutes", 0.0) > 5.0)
	_step_until(is_making)
	_villager("ana").tool_uses = 12.35
	for villager: Villager in _adults():
		var text := JSON.stringify(villager.save_state(), "", true, true)
		var loaded: Villager = _world.spawn("villager", "loaded-" + villager.id)
		loaded.load_state(JSON.parse_string(text))
		assert_eq(JSON.stringify(loaded.save_state(), "", true, true), text)
	var old := _villager("ana").save_state()
	old.erase("tool_uses")
	_villager("ana").load_state(JSON.parse_string(JSON.stringify(old)))
	assert_eq(_villager("ana").tool_uses, 0.0)


func test_a_worn_tool_is_the_same_after_a_save() -> void:
	var tom := _villager("tom")
	tom.tool_uses = 40.0
	for i in 50:
		_world.tools.wear(tom, 1.0 / 60.0, _world)
		var before := tom.tool_uses
		tom.load_state(JSON.parse_string(JSON.stringify(tom.save_state(), "", true, true)))
		assert_eq(tom.tool_uses, before)
