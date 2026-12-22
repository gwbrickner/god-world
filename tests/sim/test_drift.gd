extends GutTest
## Once a week, how a villager looks back on it changes who they are (decision 0026).

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Drift := preload("res://drift.gd")
const Memories := preload("res://memories.gd")
const NewWorld := preload("res://new_world.gd")
const Reflections := preload("res://reflections.gd")
const Thoughts := preload("res://thoughts.gd")
const World := preload("res://world.gd")

const RULES := {"every_days": 7, "max_step": 0.05}


class PretendBrain:
	extends BrainLink
	var got: Array[Dictionary] = []

	func is_open() -> bool:
		return true

	func send(type: String, body: Dictionary, _tick := -1) -> void:
		got.append(body.merged({"type": type}))


var _world: World
var _tom: RefCounted
var _brain: PretendBrain
var _reflections: Reflections
var _memories: Memories


func before_each() -> void:
	var config := Content.load_object("config", "world")
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_world.routine = null
	_tom = _world.entities["tom"]
	_brain = PretendBrain.new()
	_reflections = Reflections.new(_world, Thoughts.new(_brain, config), Drift.new(RULES))
	_memories = Memories.new(_world, _brain)


func test_everyone_is_asked_one_evening_a_week_from_their_seventh_day() -> void:
	var evenings := {}
	for day in 28:
		_world.midnight.emit(_world)  # nobody waits for an answer any more
		for villager: RefCounted in _world.entities_of("villager"):
			if not _world.ageing.thinks_freely(villager):
				continue
			villager.planned_day = day
			_world.day_ended.emit(_world, villager)
			var sent: Dictionary = _brain.got[-1]
			assert_eq(sent["trigger"]["kind"], "evening_reflection", "never a thought of its own")
			if "drift" in sent:
				assert_eq(sent["drift"], {"days": 7})
				evenings.get_or_add(villager.id, []).append(day)
	assert_eq(_brain.got.size(), 28 * 7, "Elsie is too small to look back")
	var weekdays := {}
	for id: String in evenings:
		var first: int = evenings[id][0]
		assert_between(first, 7, 13)
		assert_eq(evenings[id], [first, first + 7, first + 14])
		weekdays[first] = true
	assert_eq(evenings.size(), 7)
	assert_gt(weekdays.size(), 2, "not all on the same evening")


func test_an_answer_moves_a_trait_or_two_and_is_remembered() -> void:
	_answer([_change("brave", "much_less"), _change("curious", "more")])
	assert_almost_eq(_tom.traits["brave"], 0.55, 0.0001)
	assert_almost_eq(_tom.traits["curious"], 0.325, 0.0001)
	assert_eq([_tom.traits["driven"], _tom.traits["kind"]], [0.8, 0.7])
	var memory: Dictionary = _brain.got[-1]
	assert_eq([memory["type"], memory["villager_ids"]], ["memory_event", ["tom"]])
	var line := "Tom became a little more cautious and more curious: The storm."
	assert_eq(memory["text"], line)


func test_a_trait_stays_between_0_and_1() -> void:
	_tom.traits["kind"] = 0.98
	_answer([_change("kind", "much_more")])
	assert_eq(_tom.traits["kind"], 1.0)
	var sent := _brain.got.size()
	_answer([_change("kind", "much_more")])
	assert_eq(
		[_tom.traits["kind"], _brain.got.size()], [1.0, sent + 1], "asked, and nothing to remember"
	)


func test_a_trait_named_twice_or_unknown_or_third_does_nothing() -> void:
	var before: Dictionary = _tom.traits.duplicate()
	_answer([_change("brave", "more"), _change("brave", "more"), _change("kind", "more")])
	assert_almost_eq(_tom.traits["brave"], before["brave"] + 0.025, 0.0001)
	assert_eq(_tom.traits["kind"], before["kind"])
	_answer([_change("tall", "more")])
	assert_false("tall" in _tom.traits)


func test_no_drift_changes_nothing() -> void:
	var before: Dictionary = _tom.traits.duplicate()
	_answer([])
	assert_eq(_tom.traits, before)


func test_everyone_keeps_their_own_traits_in_the_save() -> void:
	_answer([_change("brave", "more")])
	var state: Dictionary = JSON.parse_string(JSON.stringify(_tom.save_state()))
	var mira: RefCounted = _world.entities["mira"]
	mira.load_state(state)
	assert_eq(mira.traits["brave"], _tom.traits["brave"])


## Tom looks back on his week, and says that this changed him. [] for nothing.
func _answer(changes: Array) -> void:
	_tom.planned_day = 7
	while Drift.new(RULES).request_for(_tom).is_empty():
		_tom.planned_day += 1
	_world.day_ended.emit(_world, _tom)
	var body := {
		"re": _brain.got[-1]["request_id"],
		"villager_id": "tom",
		"status": "ok",
		"action": "sleep",
		"target": null,
		"reason": "Tired.",
	}
	if not changes.is_empty():
		body["drift"] = {"changes": changes, "reason": "The storm."}
	_brain.received.emit(_world, "action_response", body)


func _change(trait_id: String, change: String) -> Dictionary:
	return {"trait": trait_id, "change": change}
