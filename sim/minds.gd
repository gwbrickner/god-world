extends RefCounted
## Fetches what's in a villager's mind from the brain, for the inspector
## (docs/contracts/sim-brain.md, mind_request). Asks about each villager at most
## once a game minute, however many clients look at them.

const BrainLink := preload("res://brain_link.gd")
const World := preload("res://world.gd")

## The brain answers at once, unless something is wrong with it.
const GIVE_UP_MSEC := 2000


class Question:
	extends RefCounted
	var villager_id := ""
	var tick := 0
	var asked_msec := 0
	var listeners: Array[Callable] = []


var _brain: BrainLink
var _open: Dictionary[String, Question] = {}  # request id -> what was asked
var _known: Dictionary[String, Dictionary] = {}  # villager id -> tick and mind
var _requests_sent := 0


func _init(brain: BrainLink) -> void:
	_brain = brain
	brain.received.connect(_on_brain_message)
	brain.lost.connect(_on_brain_lost)


## Calls `on_mind` once, now or a little later, with a mind_reply's `thought`,
## `memories` and `reflection`, or with {} if the brain can't say. Not a lambda
## that uses its own object: that would never be freed.
func fetch(world: World, villager_id: String, on_mind: Callable) -> void:
	if not _brain.is_open():
		on_mind.call({})
		return
	if villager_id in _known and _known[villager_id]["tick"] == world.tick:
		on_mind.call(_known[villager_id]["mind"])
		return
	for question: Question in _open.values():
		if question.villager_id == villager_id:
			question.listeners.append(on_mind)
			return
	var question := Question.new()
	question.villager_id = villager_id
	question.tick = world.tick
	question.asked_msec = Time.get_ticks_msec()
	question.listeners.append(on_mind)
	_requests_sent += 1
	var id := "mind-%d" % _requests_sent
	_open[id] = question
	_brain.send("mind_request", {"request_id": id, "villager_id": villager_id}, world.tick)


## Call once per frame, so that a brain that hangs doesn't keep anyone waiting.
func poll() -> void:
	for id: String in _open.keys():
		if Time.get_ticks_msec() - _open[id].asked_msec > GIVE_UP_MSEC:
			_answer(id, {})


func _on_brain_message(_world: World, type: String, body: Dictionary) -> void:
	if type != "mind_reply" or body["re"] not in _open:
		return
	var mind := body.duplicate()
	mind.erase("re")
	mind.erase("villager_id")
	var question := _open[body["re"]]
	_known[question.villager_id] = {"tick": question.tick, "mind": mind}
	_answer(body["re"], mind)


func _on_brain_lost() -> void:
	_known.clear()
	for id: String in _open.keys():
		_answer(id, {})


func _answer(id: String, mind: Dictionary) -> void:
	var listeners := _open[id].listeners
	_open.erase(id)
	for on_mind in listeners:
		on_mind.call(mind)
