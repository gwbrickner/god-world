extends RefCounted
## The god talks with one villager (#332). His lines come from any client, and theirs from the
## brain. While it goes on they stand still and listen: whatever they were doing waits, and goes on
## afterwards just where it was. There's one chat at a time. It can't change the world by itself.
## A line that sounds like a request goes to the interpreter as a command to that one villager, so
## he sees what it would do and says yes or no, as ever.
##
## A chat isn't saved. What they remember of it is, once it's over. The numbers are `chat` in the
## config.

const BrainLink := preload("res://brain_link.gd")
const ClientServer := preload("res://client_server.gd")
const Commands := preload("res://commands.gd")
const Messages := preload("res://client_messages.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")
const World := preload("res://world.gd")

const GOD := "god"
const VILLAGER := "villager"
## What happened between the two of them, and nobody said. The model reads it too, and there "you"
## is the villager. So it names everyone.
const NOTE := "note"

## As many as fit in a message (chat_state.schema.json).
const MOST_LINES := 200
const MOST_LETTERS := 400  # for a letter. What's said has 240 at most, checked where it comes in

## How a talk went -> which way it moves their trust. A neutral one leaves it as it is.
const TRUST_BY := {"warm": 1.0, "tense": -1.0}

const TOOK_BACK := "The god took the request back."
const NO_ANSWER := "No answer came."

var villager_id := ""  # whom he's talking with, or ""

var _world: World
var _server: ClientServer
var _thoughts: Thoughts
var _rules: Dictionary
var _lines: Array[Dictionary] = []
var _was_asleep := false
var _is_thinking := false
var _has_more := false  # he said something while they were thinking
var _so_far := ""
var _number := 0  # of the chat, so that a late answer isn't taken for one in the next chat
var _last_line_msec := 0
var _answering := {}  # his line that they are thinking about
var _commands_made := 0
var _requests: Dictionary[String, Dictionary] = {}  # the id of a command -> the line it came from


## `config` is content/config/world.json.
func _init(
	world: World,
	server: ClientServer,
	brain: BrainLink,
	thoughts: Thoughts,
	commands: Commands,
	config: Dictionary
) -> void:
	_world = world
	_server = server
	_thoughts = thoughts
	_rules = config["chat"]
	server.chatted.connect(_on_chatted)
	server.client_joined.connect(_on_client_joined)
	brain.received.connect(_on_brain_message)
	commands.finished.connect(_on_command_finished)
	world.need_got_urgent.connect(_on_need_got_urgent)
	world.died.connect(_on_died)


## Call once a frame. It ends by itself when he has said nothing for long, or when they can't stay.
func poll(world: World) -> void:
	if villager_id.is_empty():
		return
	var villager := world.entities.get(villager_id) as Villager
	if villager == null or villager.ill_until > 0:
		_end("They're too weak to go on talking.", world)
	elif Time.get_ticks_msec() - _last_line_msec > int(_rules["end_seconds"]) * 1000:
		_end("You were quiet for a long time, so %s went on with their day." % villager.name, world)


func _on_chatted(world: World, client: ClientServer.Client, body: Dictionary) -> void:
	var id: String = body["villager_id"]
	match body["do"]:
		"start":
			var problem := _start(id, world, body.get("letter_id", ""))
			if not problem.is_empty():
				var none := {"villager_id": id, "lines": [], "is_thinking": false, "ended": problem}
				_server.send(client, "chat_state", none)
		"say":
			if id == villager_id:
				_say(body["text"], world)
		"end":
			if id == villager_id:
				_end("The talk is over.", world)


## Returns why it can't be, or "".
func _start(id: String, world: World, letter_id := "") -> String:
	if id == villager_id:
		_tell()
		return ""
	var villager := world.entities.get(id) as Villager
	var problem := _why_not(villager, world)
	if not problem.is_empty():
		return problem
	var name := villager.name.get_slice(" ", 0)
	villager_id = id
	_number += 1
	_lines.clear()
	_requests.clear()
	_so_far = ""
	_is_thinking = false
	_has_more = false
	_answering = {}
	_was_asleep = world.routine != null and world.routine.doing_of(villager, world) == "sleep"
	_last_line_msec = Time.get_ticks_msec()
	_listen(villager, world)
	if _was_asleep:
		_add(NOTE, "The god woke %s up." % name, world)
	var letter: Dictionary = world.letters.find(letter_id)
	if letter.get("villager_id") == id:  # that's what they're talking about
		_add(VILLAGER, letter["text"], world)
	_tell()
	return ""


func _why_not(villager: Villager, world: World) -> String:
	if villager == null:
		return "Nobody like that lives here."
	if not villager_id.is_empty():
		return "You're talking with %s already." % world.entities[villager_id].name
	var name := villager.name.get_slice(" ", 0)
	if villager.age < _rules["from_age"]:
		var doing := Messages.activity_text(villager, world)
		return "%s is too small to talk with you. Right now: %s." % [name, doing]
	if villager.ill_until > 0:
		return "%s is too weak to talk." % name
	if not _thoughts.can_ask():
		return "%s can't answer right now, because the brain isn't connected." % name
	return ""


## They stop where they are.
static func _listen(villager: Villager, world: World) -> void:
	villager.leave_talk(world)
	villager.settle(world)
	villager.is_listening = true
	villager.arrival_tick = 0  # nobody counts the way that's left until it's over


func _say(text: String, world: World) -> void:
	_last_line_msec = Time.get_ticks_msec()
	_add(GOD, " ".join(text.split("\n", false)).strip_edges(), world)
	if _is_thinking:
		_has_more = true
	else:
		_ask(world)
	_tell()


func _add(from: String, text: String, world: World) -> void:
	_lines.append({"from": from, "text": text.left(MOST_LETTERS), "tick": world.tick})
	if _lines.size() > MOST_LINES:
		_lines.pop_front()


func _ask(world: World) -> void:
	_has_more = false
	_so_far = ""
	_answering = _his_last_line()
	_is_thinking = _thoughts.ask_in_chat(
		world, world.entities[villager_id], _describe(), _on_answer.bind(_number)
	)
	if not _is_thinking:
		_add(NOTE, NO_ANSWER, world)


func _describe() -> Dictionary:
	var last := _lines.slice(-int(_rules["lines"])).map(
		func(line: Dictionary) -> Dictionary: return {"from": line["from"], "text": line["text"]}
	)
	return {"lines": last}.merged({"was_asleep": true} if _was_asleep else {})


func _on_answer(world: World, body: Dictionary, number: int) -> void:
	if number != _number or villager_id.is_empty():
		return
	_is_thinking = false
	_so_far = ""
	if body["status"] == "ok" and "says" in body.get("chat", {}):
		_add(VILLAGER, body["chat"]["says"], world)
		if body["chat"]["asks"]:
			_make_command(world)
	else:
		_add(NOTE, NO_ANSWER, world)
	if _has_more:
		_ask(world)
	_tell()


## The line they just answered goes to the interpreter, as if he had typed it as a command to them.
## By now he may have said something else.
func _make_command(world: World) -> void:
	if _answering.is_empty() or "asks" in _answering:
		return
	_answering["asks"] = true
	_commands_made += 1
	var re := "chat-%d-%d" % [_number, _commands_made]
	_requests[re] = _answering
	_server.command_given.emit(world, re, _answering["text"], {"villagers": [villager_id]})


## His newest line, or {}.
func _his_last_line() -> Dictionary:
	for i in range(_lines.size() - 1, -1, -1):
		if _lines[i]["from"] == GOD:
			return _lines[i]
	return {}


## They hear about it when he changes his mind.
func _on_command_finished(re: String, status: String) -> void:
	if re not in _requests:
		return
	_requests.erase(re)
	if status == "cancelled" and not villager_id.is_empty():  # it may be over by now
		_add(NOTE, TOOK_BACK, _world)
		_tell()


## An answer that's still being written.
func _on_brain_message(_world: World, type: String, body: Dictionary) -> void:
	if type == "chat_part" and _is_thinking and body["villager_id"] == villager_id:
		_so_far = body["so_far"]
		_tell()


func _on_client_joined(client: ClientServer.Client) -> void:
	if not villager_id.is_empty():
		_server.send(client, "chat_state", _state())


func _on_need_got_urgent(world: World, villager: Villager, need: Dictionary) -> void:
	if villager.id == villager_id:
		var name := villager.name.get_slice(" ", 0)
		_end("%s has to go now: their %s is urgent." % [name, need["label"].to_lower()], world)


func _on_died(world: World, one: Dictionary, _mourners: Array) -> void:
	if one["id"] == villager_id:
		_end("%s died." % one["name"], world)


func _end(why: String, world: World) -> void:
	var villager := world.entities.get(villager_id) as Villager
	_server.broadcast("chat_state", _state().merged({"ended": why, "is_thinking": false}, true))
	villager_id = ""
	_is_thinking = false
	_so_far = ""
	if villager == null:
		return
	villager.is_listening = false
	villager.settle(world)
	if _lines.any(func(line: Dictionary) -> bool: return line["from"] == GOD):
		var where := villager.place
		var talk := {"villager": villager, "where": where, "tick": world.tick}
		var chat := _describe().merged({"ended": true})
		if not _thoughts.ask_in_chat(world, villager, chat, _on_summary.bind(talk)):
			_remember("", talk, world)


func _on_summary(world: World, body: Dictionary, talk: Dictionary) -> void:
	_remember(body.get("chat", {}).get("about", ""), talk, world)
	_feel_it(body.get("chat", {}).get("tone", ""), talk["villager"], world)


## One line for them, which they may tell others. The village sees that the god talked with them.
func _remember(about: String, talk: Dictionary, world: World) -> void:
	var villager: Villager = talk["villager"]
	if world.entities.get(villager.id) != villager:
		return
	var line := "The god talked with %s" % Wording.name_of(villager, world)
	if not talk["where"].is_empty():
		line += " at %s" % Wording.place(talk["where"], world)
	if not about.is_empty():
		line += ": %s" % about
	var more := {"where": talk["where"], "tick": talk["tick"], "cause": GOD}
	world.happenings.tell("chat", line, [villager.id], world, more)


## Kind words help a little and harsh ones hurt (decision 0061), but only the first talk of a day.
## So nobody can be talked into loyalty.
func _feel_it(tone: String, villager: Villager, world: World) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	if tone not in TRUST_BY or villager.talked_day == today:
		return
	villager.talked_day = today
	villager.set_trust(villager.trust + TRUST_BY[tone] * _rules["trust_step"])


func _tell() -> void:
	_server.broadcast("chat_state", _state())


func _state() -> Dictionary:
	var state := {
		"villager_id": villager_id, "lines": _lines.duplicate(true), "is_thinking": _is_thinking
	}
	if not _so_far.is_empty():
		state["so_far"] = _so_far
	return state
