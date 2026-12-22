extends GutTest
## People plan their day while they sleep (#391).

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Drift := preload("res://drift.gd")
const NewWorld := preload("res://new_world.gd")
const Plans := preload("res://plans.gd")
const Reflections := preload("res://reflections.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const NORMAL := 5.0  # real seconds for a tick


## Answers one after the other, each after `seconds`, like a slow model with a queue.
class SlowBrain:
	extends BrainLink
	const LIMIT := 20
	var is_there := true
	var seconds := 26.0
	var asked: Array = []  # [kind, villager id, tick]
	var most_waiting := 0
	var dropped := 0
	var _queue: Array[Dictionary] = []
	var _busy := 0.0

	func is_open() -> bool:
		return is_there

	func send(type: String, body: Dictionary, tick := -1) -> void:
		if type != "thought_request":
			return
		asked.append([body["trigger"]["kind"], body["villager"]["id"], tick, body["situation"]])
		_queue.append(body)
		most_waiting = maxi(most_waiting, _queue.size())
		if _queue.size() > LIMIT + 1:
			dropped += 1
			_answer(_queue.pop_at(1), null, "dropped")

	func pass_time(world: World, real_seconds: float) -> void:
		_busy += real_seconds
		while not _queue.is_empty() and _busy >= seconds:
			_busy -= seconds
			_answer(_most_important(), world, "ok")
		if _queue.is_empty():
			_busy = 0.0

	func _most_important() -> Dictionary:
		for i in _queue.size():
			if _queue[i]["trigger"]["kind"] == "morning_plan":
				return _queue.pop_at(i)
		return _queue.pop_front()

	func _answer(body: Dictionary, world: World, status: String) -> void:
		var answer := {"re": body["request_id"], "status": status, "reason": "Hm."}
		answer["villager_id"] = body["villager"]["id"]
		if status == "ok":
			answer.merge({"action": "go_to", "target": "well"})
		received.emit(world, "action_response", answer)

	func plans() -> Array:
		return asked.filter(func(one: Array) -> bool: return one[0] == "morning_plan")


var _config: Dictionary
var _world: World
var _brain: SlowBrain
var _listeners: Array


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["births"]["max_villagers"] = 0
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_listen(_world)


func _listen(world: World) -> void:
	_brain = SlowBrain.new()
	var thoughts := Thoughts.new(_brain, _config)
	var drift := Drift.new(_config["drift"])
	_listeners = [Plans.new(world, thoughts), Reflections.new(world, thoughts, drift)]


func _grow_to(count: int) -> void:
	for i in count - _world.entities_of("villager").size():
		var twin: Villager = _world.spawn("villager", "twin%d" % i)
		var state: Dictionary = _world.entities["tom"].save_state().duplicate(true)
		state["name"] = "Twin%d Holt" % i
		twin.load_state(state)


func _run_to(hour: int, tick_seconds := NORMAL) -> void:
	for i in DAY:
		_world.step()
		_brain.pass_time(_world, tick_seconds)
		if _world.calendar.minute_of_day(_world.tick) == hour * 60:
			return


func _thinkers() -> Array:
	return _world.entities_of("villager").filter(
		func(v: Villager) -> bool: return _world.ageing.thinks_freely(v)
	)


func test_thirty_people_all_have_their_plan_when_they_get_up() -> void:
	_grow_to(30)
	_run_to(8)
	for day in 5:
		_run_to(23)
		_run_to(6)
		var today: int = _world.calendar.days_elapsed(_world.tick)
		_world.step()
		for villager: Villager in _thinkers():
			if not _world.ageing.stays_home(villager):
				assert_eq(villager.last_plan_day, today, "%s on day %d" % [villager.id, today])
		_run_to(8)
	assert_eq(_brain.dropped, 0)
	assert_lte(_brain.most_waiting, Plans.MOST_IN_THE_MORNING + 2)


func test_a_plan_from_the_night_starts_in_the_morning_and_is_saved_until_then() -> void:
	_run_to(23)
	_run_to(5)
	var tom: Villager = _world.entities["tom"]
	assert_eq(tom.goals, [])
	assert_eq(tom.night_plan["answer"]["target"], "well")
	var copy: Villager = Villager.new()
	copy.load_state(JSON.parse_string(JSON.stringify(tom.save_state(), "", true, true)))
	assert_eq(copy.save_state(), tom.save_state())
	var last: Array = _brain.plans()[-1]
	assert_string_ends_with(last[3]["time_text"], "06:00", "they think of the morning")
	_run_to(6)
	assert_eq(tom.goals.map(func(goal: Dictionary) -> String: return goal["target"]), ["well"])
	assert_eq(tom.night_plan, {})


func test_with_too_little_time_those_without_a_plan_go_first() -> void:
	_grow_to(30)
	_run_to(8)
	_brain.seconds = 400.0  # about 4 plans a night
	var had := {}
	for day in 3:
		_run_to(23)
		_run_to(5)
		var today: int = _world.calendar.days_elapsed(_world.tick)
		for villager: Villager in _thinkers():
			if villager.last_plan_day == today:
				assert_does_not_have(had, villager.id, "someone else was first")
				had[villager.id] = true
		_brain.pass_time(_world, 100000.0)  # it's done with what's left before the next night
	assert_gt(had.size(), 8)


func test_a_death_in_the_night_lets_them_think_again() -> void:
	_run_to(23)
	_run_to(4)
	var before := _brain.plans().size()
	_world.died.emit(_world, {}, [_world.entities["tom"], _world.entities["mira"]])
	assert_eq(_world.entities["tom"].night_plan, {})
	_run_to(6)
	var again := _brain.plans().slice(before).map(func(one: Array) -> String: return one[1])
	again.sort()
	assert_eq(again, ["mira", "tom"])


func test_a_brain_that_comes_back_at_night_catches_up() -> void:
	_run_to(23)
	_brain.is_there = false
	_run_to(3)
	assert_eq(_world.entities["tom"].night_plan, {})
	_brain.is_there = true
	_run_to(6)
	assert_eq(_world.entities["tom"].last_plan_day, 1)


func test_a_plan_about_someone_who_died_in_the_night_changes_nothing() -> void:
	for choice: String in ["court", "propose", "accept", "decline", "end"]:
		before_each()
		_run_to(23)
		_run_to(5)
		var tom: Villager = _world.entities["tom"]
		tom.night_plan["answer"] = {
			"status": "ok",
			"action": "talk_to",
			"target": "ana",
			"reason": "Hm.",
			"then": [{"action": "go_to", "target": "well"}],
			"courtship": {"choice": choice, "villager_id": "ana"},
			"back": {"request_id": "request-1"},
		}
		_world.deaths.die(_world.entities["ana"], "old_age", _world)
		_run_to(6)
		var left := tom.goals.map(func(goal: Dictionary) -> String: return goal["target"])
		assert_eq(left, ["well"], choice)
		assert_eq(_world.relationships.partner_of("tom"), "mira")
