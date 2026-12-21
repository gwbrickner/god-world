extends GutTest
## Fetching what's on a villager's mind from the brain, for the inspector.

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const Minds := preload("res://minds.gd")
const NewWorld := preload("res://new_world.gd")
const World := preload("res://world.gd")

const MIND := {
	"thought": "I'm thirsty.",
	"memories": [{"tick": 7, "text": "Tom went to the well"}],
	"reflection": {"tick": 3, "text": "A good day."},
}


class PretendBrain:
	extends BrainLink
	var is_there := true
	var got: Array[Dictionary] = []  # whole messages

	func is_open() -> bool:
		return is_there

	func send(type: String, body: Dictionary, tick := -1) -> void:
		var id := "sim-%d" % got.size()
		got.append({"v": 1, "type": type, "id": id, "tick": tick, "body": body})

	func answer(world: World, number: int, mind: Dictionary) -> void:
		var request: Dictionary = got[number]["body"]
		var body := {"re": request["request_id"], "villager_id": request["villager_id"]}
		received.emit(world, "mind_reply", body.merged(mind))


var _world: World
var _brain: PretendBrain
var _minds: Minds
var _heard: Array


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_brain = PretendBrain.new()
	_minds = Minds.new(_brain)
	_heard = []


func _fetch(villager_id: String) -> void:
	_minds.fetch(_world, villager_id, _on_mind)


func _on_mind(mind: Dictionary) -> void:
	_heard.append(mind)


func test_the_reply_is_passed_on() -> void:
	_fetch("tom")
	assert_eq(_heard, [], "waits for the brain")
	assert_eq(MessageSchemas.new().check(JSON.parse_string(JSON.stringify(_brain.got[0]))), "")
	_brain.answer(_world, 0, MIND)
	assert_eq(_heard, [MIND])
	_brain.answer(_world, 0, MIND)
	assert_eq(_heard.size(), 1, "only once")


func test_each_villager_is_asked_about_once_a_minute() -> void:
	_fetch("tom")
	_fetch("tom")
	_fetch("ana")
	assert_eq(_brain.got.size(), 2, "the second one waits for the first's answer")
	_brain.answer(_world, 0, MIND)
	assert_eq(_heard, [MIND, MIND])
	_fetch("tom")
	assert_eq(_heard.size(), 3, "already known")
	assert_eq(_brain.got.size(), 2)
	_world.step()
	_fetch("tom")
	assert_eq(_brain.got.size(), 3, "a new minute")


func test_without_a_brain_there_is_no_mind() -> void:
	_brain.is_there = false
	_fetch("tom")
	assert_eq(_heard, [{}])
	assert_eq(_brain.got.size(), 0)


func test_a_brain_that_leaves_answers_nobody() -> void:
	_fetch("tom")
	_fetch("ana")
	_brain.answer(_world, 0, MIND)
	_brain.is_there = false
	_brain.lost.emit()
	assert_eq(_heard, [MIND, {}])
	_fetch("tom")
	assert_eq(_heard[2], {}, "what was known is gone too")


func test_a_brain_that_hangs_is_not_waited_for() -> void:
	_fetch("tom")
	_minds.poll()
	assert_eq(_heard, [])
	_minds._open.values()[0].asked_msec -= Minds.GIVE_UP_MSEC + 1
	_minds.poll()
	assert_eq(_heard, [{}])
	_brain.answer(_world, 0, MIND)
	assert_eq(_heard.size(), 1, "too late")


func test_the_mind_goes_in_the_details() -> void:
	var details: Dictionary = Messages.villager_detail(_world, "client-1", "tom", MIND)["villager"]
	assert_eq(details["thought"], "I'm thirsty.")
	assert_eq(details["memories"], MIND["memories"])
	assert_eq(details["reflection"], "A good day.")
	assert_almost_eq(details["trust"], 0.5, 0.0001)
	assert_almost_eq(details["fear"], 0.2, 0.0001)
	details = Messages.villager_detail(_world, "client-1", "tom")["villager"]
	for field: String in ["thought", "memories", "reflection"]:
		assert_does_not_have(details, field)
	assert_has(details, "relationships")
	assert_has(details, "trust")
