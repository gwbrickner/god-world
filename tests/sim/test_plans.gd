extends GutTest
## Morning plans: asking the brain, and following what it answers (decision 0022).

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Goals := preload("res://goals.gd")
const Memories := preload("res://memories.gd")
const Messages := preload("res://client_messages.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Plans := preload("res://plans.gd")
const SaveStore := preload("res://save_store.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_plan_saves"
const WELL := {"action": "go_to", "target": "well"}
const STORE := {"action": "go_to", "target": "food_store"}


class PretendBrain:
	extends BrainLink
	var is_there := true
	var got: Array[Dictionary] = []  # whole messages

	func is_open() -> bool:
		return is_there

	func send(type: String, body: Dictionary, tick := -1) -> void:
		var id := "sim-%d" % got.size()
		got.append({"v": 1, "type": type, "id": id, "tick": tick, "body": body})

	func of_type(type: String) -> Array:
		return got.filter(func(m: Dictionary) -> bool: return m["type"] == type)

	func request_of(villager_id: String) -> Dictionary:
		for message: Dictionary in of_type("thought_request"):
			if message["body"]["villager"]["id"] == villager_id:
				return message["body"]
		return {}

	func answer(world: World, villager_id: String, goals: Array) -> void:
		var request := request_of(villager_id)
		var body := {"re": request["request_id"], "villager_id": villager_id, "status": "failed"}
		if not goals.is_empty():
			body["status"] = "ok"
			body["reason"] = "I feel like it."
			body.merge(goals[0])
			if goals.size() > 1:
				body["then"] = goals.slice(1)
		received.emit(world, "action_response", body)


var _world: World
var _brain: PretendBrain
var _listeners: Array
var _tom: Villager


func before_each() -> void:
	_listeners = []
	_world = _new_world()
	_brain = _add_brain(_world)
	_tom = _world.entities["tom"]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _new_world(walk_speed := 0.0) -> World:
	var config := Content.load_object("config", "world")
	if walk_speed > 0.0:
		config["walk_speed"] = walk_speed
	config["self_build"]["on"] = false
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _add_brain(world: World) -> PretendBrain:
	var brain := PretendBrain.new()
	var config := Content.load_object("config", "world")
	_listeners.append(Plans.new(world, Thoughts.new(brain, config)))
	_listeners.append(Memories.new(world, brain))
	return brain


## Needs that never call, so only free time is left.
func _content_step(world: World) -> void:
	for villager: Villager in world.entities_of("villager"):
		for need: String in villager.needs:
			villager.set_need(need, 100.0)
	world.step()


func _run(ticks: int) -> void:
	for i in ticks:
		_content_step(_world)


## Where Tom's goals took him, from his memories.
func _toms_day() -> Array:
	return (
		_brain
		. of_type("memory_event")
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
		. filter(
			func(b: Dictionary) -> bool: return b["kind"] == "did" and "tom" in b["villager_ids"]
		)
		. map(func(b: Dictionary) -> String: return b["text"])
	)


func test_everyone_asks_for_one_plan_a_day() -> void:
	_run(DAY + 10)
	var schemas := MessageSchemas.new()
	var asked := _brain.of_type("thought_request")
	assert_eq(asked.size(), 15, "7 villagers on 2 days, and a child on one of them")
	for i in 15:
		assert_eq(schemas.check(JSON.parse_string(JSON.stringify(asked[i]))), "")
		var trigger: Dictionary = asked[i]["body"]["trigger"]
		assert_eq(trigger["kind"], "morning_plan")
		var is_adult: bool = asked[i]["body"]["villager"]["life_stage"] == "adult"
		assert_eq(trigger.has("detail"), is_adult, "only adults have work to plan around")
		if is_adult:
			assert_string_contains(trigger["detail"], "from 08:00 to 16:00, with a meal at 12:00")
	var ticks := asked.map(func(one: Dictionary) -> int: return one["tick"])
	assert_eq(ticks.slice(0, 7).max(), 1, "at 06:01 on the first day")
	assert_eq(ticks.slice(7, 9), [DAY - 360, DAY - 359], "then two at midnight, and no answer came")
	assert_eq(ticks.slice(9).min(), DAY, "so the others ask when they get up")


func test_a_request_says_what_is_in_the_stores() -> void:
	_world.entities["food_store"].stock.assign({"wood": 4})
	_world.step()
	assert_eq(_brain.request_of("tom")["situation"]["stores"], {"food": 0, "wood": 4})


func test_what_a_request_says() -> void:
	_run(DAY)  # when Elsie makes a plan
	var request := _brain.request_of("elsie")
	var elsie: Dictionary = request["villager"]
	assert_eq([elsie["name"], elsie["age"], elsie["life_stage"]], ["Elsie Holt", 6, "child"])
	assert_eq(_brain.request_of("hanne")["villager"]["life_stage"], "elder")
	assert_eq(_brain.request_of("tom")["villager"]["life_stage"], "adult")
	assert_eq(elsie["skills"], {})
	assert_almost_eq(elsie["trust"], 0.5, 0.0001)
	assert_almost_eq(elsie["fear"], 0.2, 0.0001)
	assert_eq(elsie["place"], "the Holt house")
	var situation: Dictionary = request["situation"]
	assert_eq(situation["time_text"], "spring day 2, year 1, 06:00")
	var stores: Dictionary = _world.stores.totals(_world)
	for known: Dictionary in [stores, situation["stores"]]:
		known.erase("wood")  # the hearths took some in the same minute
	assert_eq(situation["stores"], stores)
	assert_string_ends_with(situation["weather"], " degrees")
	var menu := {}
	for entry: Dictionary in request["menu"]:
		var targets: Array = entry.get("targets", [])
		menu[entry["id"]] = targets.map(func(t: Dictionary) -> String: return t["id"])
	assert_eq(menu["carry_on"], [])
	assert_eq(menu["go_to"].size(), _world.entities_of("place").size())
	assert_eq(menu["talk_to"].size(), 7)
	assert_does_not_have(menu["talk_to"], "elsie")


func test_a_dream_is_there_when_they_plan_that_night() -> void:
	_run(DAY / 2)
	_tom.dream = "A bridge over the sea"
	_run(DAY)
	var with_dream := _brain.of_type("thought_request").filter(
		func(message: Dictionary) -> bool: return "dream" in message["body"]
	)
	assert_gt(with_dream.size(), 0)
	for message: Dictionary in with_dream:
		assert_eq(message["body"]["villager"]["id"], "tom")
		assert_eq(message["body"]["dream"], "A bridge over the sea")
		assert_eq(message["body"]["trigger"]["kind"], "morning_plan")
	assert_eq(_tom.dream, "", "only one night")


func test_a_plan_is_followed_in_order_and_then_they_wander() -> void:
	_run(1)
	_brain.answer(_world, "tom", [WELL, {"action": "talk_to", "target": "mira"}, STORE])
	_run(2)
	assert_eq(Messages.activity_text(_tom, _world), "spending time at the well")
	assert_eq(_tom.place, "well")
	_run(25)
	assert_eq(_tom.place, "well", "still there")
	_run(150)
	assert_eq(
		_toms_day(),
		[
			"Tom went to the well, as planned",
			"Tom went to see Mira, as planned",
			"Tom went to the food store, as planned",
		]
	)
	_run(40)
	assert_eq(_tom.goals, [])
	assert_eq(_tom.activity, "work", "the plan is done and it's past 08:00")


func test_what_the_client_shows_on_the_way() -> void:
	_world.walk_speed = 1.0
	_run(1)
	_brain.answer(_world, "tom", [WELL])
	_run(1)
	assert_eq(Messages.activity_text(_tom, _world), "walking to the well")
	_brain.of_type("thought_request")
	_tom.goals = [{"id": "talk_to", "target": "ana", "is_reached": false}]
	assert_eq(Messages.activity_text(_tom, _world), "looking for Ana Reed")
	_tom.goals[0]["is_reached"] = true
	assert_eq(Messages.activity_text(_tom, _world), "spending time with Ana Reed")


func test_no_plan_plays_out_as_before() -> void:
	var before := _new_world()  # nobody listens to this one
	_brain.is_there = false
	for i in DAY:
		if i == 5:
			_brain.is_there = true
			assert_eq(_brain.got.size(), 0, "nobody asks a brain that isn't there")
		_world.step()
		before.step()
	for villager: Villager in before.entities_of("villager"):
		assert_eq(_world.entities[villager.id].save_state(), villager.save_state())


func test_bad_answers_give_no_goals() -> void:
	_run(1)
	_brain.answer(_world, "tom", [])
	assert_eq(_tom.goals, [])
	_brain.answer(_world, "tom", [WELL])
	assert_eq(_tom.goals, [], "already answered")
	_brain.answer(_world, "ana", [{"action": "fly", "target": null}])
	assert_eq(_world.entities["ana"].goals, [])
	_brain.answer(_world, "mira", [{"action": "carry_on", "target": null}])
	assert_eq(_world.entities["mira"].goals, [])
	_brain.lost.emit()
	_brain.answer(_world, "jory", [WELL])
	assert_eq(_world.entities["jory"].goals, [], "the brain that was asked is gone")


func test_goals_off_the_menu_are_left_out() -> void:
	_run(1)
	var plan := [
		{"action": "go_to", "target": "moon"},
		{"action": "talk_to", "target": "tom"},
		{"action": "go_to", "target": "well"},
	]
	_brain.answer(_world, "tom", plan)
	assert_eq(_tom.goals, [{"id": "go_to", "target": "well", "is_reached": false}])
	for bad: Array in [["go_to", "mira"], ["go_to", null], ["carry_on", "well"]]:
		var choices := [{"action": bad[0], "target": bad[1]}]
		assert_eq(Goals.from_choices(choices, _tom, _world), [])


func test_an_answer_that_comes_the_next_day_is_too_late() -> void:
	_run(1)
	var late := _brain.request_of("tom")
	_run(DAY)
	assert_ne(_brain.of_type("thought_request").size(), 8)
	_brain.got.assign([{"type": "thought_request", "body": late}])
	_brain.answer(_world, "tom", [WELL])
	assert_eq(_tom.goals, [])


func test_needs_and_orders_come_first_and_the_plan_goes_on_afterwards() -> void:
	_world.walk_speed = 2.0
	_run(1)
	_brain.answer(_world, "tom", [WELL, STORE])
	_run(1)
	assert_eq(_tom.destination, "well")
	_tom.set_need("hunger", 20.0)
	_world.step()
	assert_eq(_tom.activity, "eat")
	assert_eq(_tom.goals.size(), 2)
	var order := {"scope": {"villagers": ["tom"]}, "action": "go_home", "target": null}
	assert_eq(Orders.new().hand_out(order, _world), "")
	assert_eq(_tom.activity, "go_home")
	_run(250)
	assert_eq(
		_toms_day(), ["Tom went to the well, as planned", "Tom went to the food store, as planned"]
	)


func test_what_is_left_of_a_plan_is_forgotten_at_bedtime() -> void:
	_run(16 * 60 - 3)
	_tom.goals = [{"id": "go_to", "target": "well", "is_reached": true}]
	_tom.goals.append({"id": "go_to", "target": "food_store", "is_reached": false})
	_tom.linger_until = _world.tick + 100
	_run(2)
	assert_eq(_tom.goals.size(), 2)
	_run(1)
	assert_eq(_tom.goals, [])
	assert_eq(_tom.activity, "sleep")


func test_a_goal_nobody_can_reach_is_given_up() -> void:
	_run(1)
	_tom.goals = [
		{"id": "go_to", "target": "gone", "is_reached": false},
		{"id": "go_to", "target": "well", "is_reached": false},
	]
	_tom.activity = "idle"
	_run(2)
	assert_eq(_tom.place, "well")


func test_someone_who_keeps_walking_is_given_up() -> void:
	_run(1)
	var ana: Villager = _world.entities["ana"]
	_tom.goals = [
		{"id": "talk_to", "target": "ana", "is_reached": false},
		{"id": "go_to", "target": "well", "is_reached": false},
	]
	_tom.activity = "idle"
	var linger: int = Content.load_object("config", "world")["wander_linger_minutes"]
	for i in linger + 2:
		ana.destination = "food_store"
		ana.arrival_tick = _world.tick + 100
		_content_step(_world)
		if i == linger / 2:
			assert_eq(_tom.goals[0]["target"], "ana", "still waiting")
			var loaded := Villager.new()
			loaded.load_state(JSON.parse_string(JSON.stringify(_tom.save_state())))
			assert_eq(loaded.goals, _tom.goals)
	assert_eq(_tom.goals[0]["target"], "well")


func test_plans_survive_a_restart() -> void:
	_world.walk_speed = 2.0
	_run(1)
	_brain.answer(_world, "tom", [WELL, STORE])
	_run(3)
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world))
	var loaded := _empty_world(2.0)
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(loaded.entities["tom"].goals, _tom.goals)
	for i in 300:
		_content_step(_world)
		_content_step(loaded)
	for id in _world.entities:
		assert_eq(loaded.entities[id].save_state(), _world.entities[id].save_state())


func _empty_world(walk_speed: float) -> World:
	var world := NewWorld.create(Content.load_object("config", "world"))
	world.walk_speed = walk_speed
	return world


func test_a_save_from_before_plans_asks_for_one() -> void:
	var old := _tom.save_state()
	old.erase("goals")
	old.erase("planned_day")
	_tom.load_state(JSON.parse_string(JSON.stringify(old)))
	assert_eq(_tom.goals, [])
	_world.step()
	assert_false(_brain.request_of("tom").is_empty())


func test_a_planned_day_is_the_same_at_both_detail_levels() -> void:
	var worlds := [_new_world(2.3), _new_world(2.3)]
	var brains := [_add_brain(worlds[0]), _add_brain(worlds[1])]
	worlds[1].world_id = worlds[0].world_id  # chance goes by it
	worlds[1].set_light(true)
	var others := ["mira", "tom", "ana", "elsie", "jory", "lise", "hanne", "oskar"]
	for i in 2 * DAY:
		for w in 2:
			if i == 7:
				for n in 8:
					if brains[w].request_of(others[n]).is_empty():
						continue  # a child, on the other day
					var visit := {"action": "talk_to", "target": others[(n + 3) % 8]}
					brains[w].answer(worlds[w], others[n], [WELL, visit, STORE])
			worlds[w].step()
		for id: String in others:
			var a: Villager = worlds[0].entities[id]
			var b: Villager = worlds[1].entities[id]
			var same: bool = a.goals == b.goals and a.activity == b.activity and a.place == b.place
			if not same or a.needs != b.needs or a.destination != b.destination:
				fail_test("%s differs at tick %d" % [id, i])
				return
	var lines := brains.map(
		func(b: PretendBrain) -> Array:
			return b.of_type("memory_event").map(
				func(m: Dictionary) -> Array: return [m["tick"], m["body"]["text"]]
			)
	)
	assert_eq(lines[0], lines[1])
	var planned: Array = lines[0].filter(func(l: Array) -> bool: return "as planned" in l[1])
	gut.p("%d of 24 goals reached" % planned.size())
	assert_gt(planned.size(), 12)
