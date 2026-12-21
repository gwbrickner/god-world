extends GutTest
## Orders that cost a villager something: when they think about it first, and what
## each answer does (decision 0024).

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Memories := preload("res://memories.gd")
const Messages := preload("res://client_messages.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Pushback := preload("res://pushback.gd")
const SaveStore := preload("res://save_store.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_pushback_saves"
const BEDTIME := 16 * 60  # the tick at 22:00
const SLOW := 2.0  # meters per tick
const TO_WELL := {"id": "go_to", "target": "well", "until_tick": 0}


class PretendBrain:
	extends BrainLink
	var is_there := true
	var got: Array[Dictionary] = []  # whole messages

	func is_open() -> bool:
		return is_there

	func send(type: String, body: Dictionary, tick := -1) -> void:
		if is_there:
			var id := "sim-%d" % got.size()
			got.append({"v": 1, "type": type, "id": id, "tick": tick, "body": body})

	func of_type(type: String) -> Array:
		return got.filter(func(m: Dictionary) -> bool: return m["type"] == type)

	## Answers the thought request with this number.
	func answer(world: World, number: int, response: String) -> void:
		var request: Dictionary = of_type("thought_request")[number]["body"]
		var order: Dictionary = request["trigger"]["order"]
		var body := {"re": request["request_id"], "villager_id": request["villager"]["id"]}
		body.merge({"status": "ok", "action": order["action"], "target": order["target"]})
		body.merge({"reason": "Because.", "response": response})
		received.emit(world, "action_response", body)


var _config: Dictionary
var _world: World
var _brain: PretendBrain
var _orders: Orders
var _memories: Memories
var _tom: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world")
	_start(_new_world())


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _new_world(walk_speed := 0.0) -> World:
	if walk_speed > 0.0:
		_config["walk_speed"] = walk_speed
	var world := NewWorld.create(_config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _start(world: World) -> void:
	_world = world
	_brain = PretendBrain.new()
	_orders = Orders.new()
	_orders.thoughts = Thoughts.new(_brain, _config)
	_memories = Memories.new(world, _brain, _config["memory_importance"])
	_tom = world.entities["tom"]


func _give(action: String, target: Variant = null, until := 0) -> void:
	var order := {"scope": {"villagers": ["tom"]}, "action": action, "target": target}
	if until > 0:
		order["until_tick"] = float(until)  # as JSON has it
	assert_eq(_orders.hand_out(order, _world), "")


## Tom is in the middle of a meal, which makes any order to leave costly.
func _feed_tom() -> void:
	_tom.set_need("hunger", 20.0)
	for i in 200:
		_world.step()
		if _tom.doing() == "eat":
			return
	fail_test("Tom never got to eat")


func _asked() -> int:
	return _brain.of_type("thought_request").size()


func _costs(order: Dictionary, meters := 0.0) -> Dictionary:
	var goes_to: String = _tom.house if order["id"] == "go_home" else order["target"]
	return _world.pushback.costs(_tom, order, goes_to, meters, _world)


func _last_order_memory() -> Dictionary:
	var orders := _brain.of_type("memory_event").filter(
		func(m: Dictionary) -> bool: return m["body"]["kind"] == "order"
	)
	return {} if orders.is_empty() else orders[-1]["body"]


func _step_of(outcome: String) -> float:
	return _config["pushback"]["trust_step"][outcome]


func test_each_part_of_the_cost() -> void:
	var prices: Dictionary = _config["pushback"]["cost"]
	assert_eq(_costs(TO_WELL), {}, "nothing in the way")
	for activity: String in ["eat", "talk"]:
		_tom.activity = activity
		var price: float = prices["interrupts_eating_or_talking"]
		assert_eq(_costs(TO_WELL), {"interrupts_eating_or_talking": price})
	_tom.activity = "wander"
	_tom.goals = [{"id": "go_to", "target": "food_store", "is_reached": false}]
	assert_eq(_costs(TO_WELL), {"replaces_plan_goal": prices["replaces_plan_goal"]})
	_tom.goals = []
	var across := _costs(TO_WELL, 2.0 * _world.island_radius)
	assert_eq(across, {"trip_weight": prices["trip_weight"]})
	var half := _costs(TO_WELL, _world.island_radius)
	assert_almost_eq(half["trip_weight"], prices["trip_weight"] / 2.0, 0.0001)


func test_only_timed_orders_make_them_ignore_a_need() -> void:
	var wait := TO_WELL.merged({"until_tick": 300}, true)
	assert_eq(_costs(wait), {}, "no need is low")
	_tom.set_need("social", 40.0)
	_tom.set_need("hunger", 25.0)  # half of its act_below
	_tom.set_need("warmth", 1.0)  # doesn't count yet
	var expected: float = _config["pushback"]["cost"]["ignored_need_weight"] / 2.0
	assert_almost_eq(_costs(wait)["ignored_need_weight"], expected, 0.0001, "the lowest one")
	assert_eq(_costs(TO_WELL), {})


func test_at_bedtime_only_going_home_is_free() -> void:
	while _world.tick < BEDTIME:
		_world.step()
	var price: float = _config["pushback"]["cost"]["interrupts_sleep"]
	assert_eq(_costs(TO_WELL).get("interrupts_sleep"), price)
	assert_does_not_have(
		_costs({"id": "go_home", "target": "", "until_tick": 0}), "interrupts_sleep"
	)


func test_the_cost_is_at_most_1() -> void:
	assert_eq(_world.pushback.total({"a": 0.6, "b": 0.7}), 1.0)
	assert_almost_eq(_world.pushback.total({"a": 0.1, "b": 0.2}), 0.3, 0.0001)


func test_trust_fear_and_character_make_them_willing() -> void:
	var weights: Dictionary = _config["pushback"]["willingness"]
	_tom.traits = {"driven": 0.0, "kind": 0.0}
	_tom.set_trust(0.0)
	_tom.set_fear(0.0)
	assert_eq(_world.pushback.willingness(_tom), 0.0)
	assert_true(_world.pushback.needs_thought(_tom, {"a": 0.01}))
	assert_false(_world.pushback.needs_thought(_tom, {}), "free orders never need one")
	_tom.set_trust(1.0)
	assert_almost_eq(_world.pushback.willingness(_tom), weights["trust"], 0.0001)
	_tom.set_fear(1.0)
	var both: float = weights["trust"] + weights["fear"]
	assert_almost_eq(_world.pushback.willingness(_tom), both, 0.0001)
	_tom.traits = {"driven": 1.0, "kind": 0.0}
	var half: float = both + weights["traits"] / 2.0
	assert_almost_eq(_world.pushback.willingness(_tom), half, 0.0001)
	var limit: float = _config["pushback"]["think_above"] * half
	assert_false(_world.pushback.needs_thought(_tom, {"a": limit - 0.001}))
	assert_true(_world.pushback.needs_thought(_tom, {"a": limit + 0.001}))


func test_a_cheap_order_is_carried_out_with_no_thought() -> void:
	_give("go_to", "well")
	assert_eq(_asked(), 0)
	assert_eq(_tom.order, TO_WELL)
	assert_almost_eq(_tom.trust, 0.5 + _step_of("obeyed_without_thought"), 0.0001)
	assert_eq(_tom.pace, 1.0)


func test_a_costly_order_is_thought_about_first() -> void:
	_feed_tom()
	_give("go_to", "well", _world.tick + 100)
	assert_eq(_asked(), 1)
	assert_eq(_tom.order, {})
	assert_eq(_tom.doing(), "eat", "goes on with it meanwhile")
	var message: Dictionary = _brain.of_type("thought_request")[0]
	assert_eq(MessageSchemas.new().check(JSON.parse_string(JSON.stringify(message))), "")
	var trigger: Dictionary = message["body"]["trigger"]
	assert_eq(trigger["kind"], "command")
	assert_eq(trigger["order"]["until_tick"], _world.tick + 100)
	assert_string_contains(trigger["detail"], "wait at the well until")
	assert_string_contains(trigger["detail"], "breaking off what you're doing")
	var menu: Array = message["body"]["menu"]
	assert_eq(menu.map(func(e: Dictionary) -> String: return e["id"]), ["go_to"])
	assert_eq(menu[0]["targets"], [{"id": "well", "label": _world.entities["well"].label}])
	_give("go_to", "well", _world.tick + 100)
	assert_eq(_asked(), 1, "saying it again doesn't ask again")


func test_complying_after_a_thought() -> void:
	_feed_tom()
	_give("go_to", "well")
	_brain.answer(_world, 0, "comply")
	assert_eq(_tom.order, TO_WELL)
	assert_eq(_tom.considering, {})
	assert_eq(_tom.pace, 1.0)
	assert_almost_eq(_tom.trust, 0.5 + _step_of("comply"), 0.0001)
	assert_string_contains(_last_order_memory()["text"], "and Tom obeyed")
	assert_eq(_last_order_memory()["importance"], _config["memory_importance"]["order"])


func test_complying_grudgingly_is_slower_and_remembered() -> void:
	_start(_new_world(SLOW))
	_feed_tom()
	_give("go_to", "well")
	_brain.answer(_world, 0, "comply_grudgingly")
	assert_eq(_tom.order, TO_WELL)
	assert_almost_eq(_tom.trust, 0.5 + _step_of("comply_grudgingly"), 0.0001)
	var before := _tom.position
	_world.step()
	var slower: float = SLOW * _config["pushback"]["grudging_walk_speed"]
	assert_almost_eq(_tom.position.distance_to(before), slower, 0.01)
	assert_eq(
		_last_order_memory()["text"],
		"The god told Tom to walk to the well, and Tom obeyed grudgingly"
	)
	assert_eq(
		_last_order_memory()["importance"],
		_config["pushback"]["memory_importance"]["comply_grudgingly"]
	)
	while _tom.is_walking():
		_world.step()
	assert_eq(_tom.pace, 1.0, "only for this walk")


func test_refusing_changes_nothing_but_trust_and_memory() -> void:
	_feed_tom()
	_give("go_to", "well")
	_brain.answer(_world, 0, "refuse")
	assert_eq(_tom.order, {})
	assert_eq(_tom.considering, {})
	assert_eq(_tom.doing(), "eat")
	assert_almost_eq(_tom.trust, 0.5 + _step_of("refuse"), 0.0001)
	assert_eq(_last_order_memory()["text"], "The god told Tom to walk to the well, and Tom refused")
	assert_eq(
		_last_order_memory()["importance"], _config["pushback"]["memory_importance"]["refuse"]
	)
	assert_almost_eq(_tom.fear, 0.2, 0.0001, "fear doesn't move yet")


func test_without_a_usable_answer_they_comply() -> void:
	for status: String in ["failed", "dropped", "negotiate", "lost", "no brain"]:
		_start(_new_world())
		_feed_tom()
		_brain.is_there = status != "no brain"
		_give("go_to", "well")
		if status == "negotiate":
			_brain.answer(_world, 0, status)
		elif status == "lost":
			_brain.lost.emit()
		elif status != "no brain":
			var re: String = _brain.of_type("thought_request")[0]["body"]["request_id"]
			var body := {"re": re, "villager_id": "tom", "status": status}
			_brain.received.emit(_world, "action_response", body)
		assert_eq(_tom.order, TO_WELL, status)
		var expected := 0.5 + _step_of("obeyed_without_thought")
		assert_almost_eq(_tom.trust, expected, 0.0001, status)


func test_a_newer_order_replaces_the_one_they_think_about() -> void:
	_feed_tom()
	_give("go_to", "well")
	_give("go_home")
	assert_eq(_asked(), 2)
	_brain.answer(_world, 0, "comply")
	assert_eq(_tom.order, {}, "the first one is off")
	_brain.answer(_world, 1, "comply")
	assert_eq(_tom.order["id"], "go_home")
	_start(_new_world())
	_feed_tom()
	_give("go_to", "well")
	_give("carry_on")
	assert_eq(_asked(), 1, "carrying on costs nothing")
	_brain.answer(_world, 0, "comply")
	assert_eq(_tom.order, {})


func test_an_order_that_is_over_by_now_is_forgotten() -> void:
	_feed_tom()
	_give("go_to", "well", _world.tick + 2)
	for i in 2:
		_world.step()
	_brain.answer(_world, 0, "comply")
	assert_eq([_tom.order, _tom.considering], [{}, {}])
	assert_almost_eq(_tom.trust, 0.5, 0.0001)


func test_a_restart_while_they_think_does_not_lose_the_order() -> void:
	_feed_tom()
	_give("go_to", "well")
	var loaded := _reload(_world)
	assert_eq(loaded.entities["tom"].considering, TO_WELL)
	_start(loaded)
	_orders.resume(loaded)
	assert_eq([_tom.considering, _tom.order], [{}, TO_WELL])


func test_a_grudging_walk_is_the_same_at_both_detail_levels() -> void:
	var arrivals := []
	for light: bool in [false, true]:
		_start(_new_world(SLOW))
		_world.set_light(light)
		_feed_tom()
		_give("go_to", "well")
		_brain.answer(_world, 0, "comply_grudgingly")
		for i in 5:
			_world.step()
		var world := _reload(_world)
		assert_eq(world.entities["tom"].save_state(), _tom.save_state())
		world.set_light(not light)
		world.set_light(light)
		while world.entities["tom"].is_walking():
			world.step()
		arrivals.append([world.tick, world.entities["tom"].position, world.entities["tom"].pace])
	assert_eq(arrivals[0], arrivals[1])


func test_trust_and_fear_are_shown_and_sent() -> void:
	_tom.set_trust(0.75)
	_tom.set_fear(0.25)
	var details: Dictionary = Messages.villager_detail(_world, "client-1", "tom")["villager"]
	assert_eq([details["trust"], details["fear"]], [0.75, 0.25])
	_tom.set_trust(1.7)
	_tom.set_fear(-1.0)
	assert_eq([_tom.trust, _tom.fear], [1.0, 0.0], "between 0 and 1")


func _reload(world: World) -> World:
	var store := SaveStore.new(DIR)
	assert_true(store.write(world), store.error)
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(store.read(store.path_for(world.world_id))), "")
	return loaded
