extends GutTest
## Looking back on the day at bedtime.

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Drift := preload("res://drift.gd")
const Reflections := preload("res://reflections.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const RULES := {"every_days": 7, "max_step": 0.05}


class PretendBrain:
	extends BrainLink
	var is_there := true
	var got: Array[Dictionary] = []  # whole messages

	func is_open() -> bool:
		return is_there

	func send(type: String, body: Dictionary, tick := -1) -> void:
		var id := "sim-%d" % got.size()
		got.append({"v": 1, "type": type, "id": id, "tick": tick, "body": body})


var _world: World
var _brain: PretendBrain
var _reflections: Reflections


func before_each() -> void:
	_world = _new_world()
	_brain = PretendBrain.new()
	var thoughts := Thoughts.new(_brain, Content.load_object("config", "world"))
	_reflections = Reflections.new(_world, thoughts, Drift.new(RULES))


func _new_world() -> World:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	return world


## Up to the tick at which everyone goes to bed, if they can.
func _run_to_bedtime() -> void:
	while not _world.is_bedtime():
		_world.step()


func _of(villager_id: String) -> Array:
	return _brain.got.filter(
		func(m: Dictionary) -> bool: return m["body"]["villager"]["id"] == villager_id
	)


func test_everyone_looks_back_once_a_day_when_they_go_to_bed() -> void:
	var asleep_since := {}
	for i in 3 * DAY:
		_world.step()
		for message in _brain.got.slice(asleep_since.size()):
			var id: String = message["body"]["villager"]["id"]
			assert_eq(_world.entities[id].activity, "sleep")
			assert_eq(message["tick"], _world.tick)
			asleep_since["%s %d" % [id, _world.entities[id].planned_day]] = true
	assert_eq(_brain.got.size(), 21, "all but the child, 3 evenings")
	assert_eq(asleep_since.size(), 21)
	var schemas := MessageSchemas.new()
	for message in _brain.got:
		assert_eq(schemas.check(JSON.parse_string(JSON.stringify(message))), "")
		assert_eq(message["body"]["trigger"], {"kind": "evening_reflection"})
		assert_eq(message["body"]["menu"].size(), 1)
		assert_eq(message["body"]["menu"][0]["id"], "sleep")


func test_nothing_that_comes_back_changes_what_they_do() -> void:
	var alone := _new_world()  # nobody listens to this one
	var answers := [
		{"status": "ok", "action": "sleep", "target": null, "reason": "Tired."},
		{"status": "ok", "action": "go_to", "target": "well", "reason": "I'm not tired."},
		{"status": "dropped"},
		{"status": "failed", "error": "no answer"},
	]
	var answered := 0
	for i in 2 * DAY:
		_world.step()
		alone.step()
		while answered < _brain.got.size():
			var request: Dictionary = _brain.got[answered]["body"]
			var body: Dictionary = answers[answered % 4].duplicate()
			body.merge({"re": request["request_id"], "villager_id": request["villager"]["id"]})
			_brain.received.emit(_world, "action_response", body)
			answered += 1
	assert_eq(answered, 14)
	for villager: Villager in alone.entities_of("villager"):
		assert_eq(_world.entities[villager.id].save_state(), villager.save_state())


func test_without_a_brain_nothing_is_asked() -> void:
	_brain.is_there = false
	_run_to_bedtime()
	for i in 60:
		_world.step()
	assert_eq(_brain.got.size(), 0)
	assert_eq(_world.entities["tom"].activity, "sleep")


func test_an_order_in_the_night_does_not_make_it_two() -> void:
	_run_to_bedtime()
	while _world.calendar.minute_of_day(_world.tick) != 60:
		_world.step()
	var tom: Villager = _world.entities["tom"]
	assert_eq(_of("tom").size(), 1)
	var order := {"scope": {"villagers": ["tom"]}, "action": "go_to", "target": "well"}
	assert_eq(Orders.new().hand_out(order, _world), "")
	assert_ne(tom.activity, "sleep")
	for i in 120:
		_world.step()
	assert_eq(tom.activity, "sleep", "back in bed")
	assert_eq(_of("tom").size(), 1)
	for i in DAY:
		_world.step()
	assert_eq(_of("tom").size(), 2, "and the next evening as usual")


func test_a_restart_in_the_night_does_not_make_it_two() -> void:
	_run_to_bedtime()
	_world.step()
	var tom: Villager = _world.entities["tom"]
	var saved: Dictionary = JSON.parse_string(JSON.stringify(tom.save_state()))
	var loaded := Villager.new()
	loaded.load_state(saved)
	assert_eq(loaded.reflected_day, tom.planned_day)
	saved.erase("reflected_day")
	loaded.load_state(saved)
	assert_eq(loaded.reflected_day, -1, "saves from before this")
