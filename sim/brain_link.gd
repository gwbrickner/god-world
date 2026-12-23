extends RefCounted
## The sim's end of the link to the brain (docs/contracts/sim-brain.md). Dials
## the brain, says hello, and keeps trying while it's down. It never changes the
## world (core rule 1).

## A message from the brain that follows the contract.
signal received(world: World, type: String, body: Dictionary)

## The connection ended, or couldn't be made.
signal lost

const Dialer := preload("res://dialer.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const World := preload("res://world.gd")

const VERSION := 1

## The types the brain may send. The schemas don't say which way a message goes.
const FROM_BRAIN := ["action_response", "chat_part", "command_plan", "god_orders", "mind_reply"]

## How long a connection has to last before it's worth a line in the log. A brain
## that turns the sim away does so at once, and again on every retry.
const STEADY_SECONDS := 1.0

## WebSocket close code for a message that breaks the contract.
const POLICY_VIOLATION := 1008

var _dialer := Dialer.new()
var _schemas: MessageSchemas
var _url := ""
var _open_seconds := 0.0
var _last_log := ""
var _messages_sent := 0
var _tick := 0  # the world's, as of the last poll


func _init() -> void:
	_dialer.lost.connect(_on_lost)


static func is_url(text: String) -> bool:
	return text.begins_with("ws://") and text.length() > 5 and not text.contains(" ")


func start(url: String) -> void:
	_schemas = MessageSchemas.new()
	if not _schemas.problem.is_empty():
		printerr("ERROR: running without a brain: %s" % _schemas.problem)
		return
	_url = url
	_dialer.start(url)


func stop() -> void:
	_dialer.stop()


func is_open() -> bool:
	return _dialer.is_open()


## Call once per frame with the real seconds since the last call. Does nothing
## before start().
func poll(delta: float, world: World) -> void:
	_tick = world.tick
	var was_open := is_open()
	_dialer.poll(delta)
	if not is_open():
		return
	if not was_open:
		_open_seconds = 0.0
		var version := str(ProjectSettings.get_setting("application/config/version"))
		send("hello", {"world_id": world.world_id, "sim_version": version})
	_open_seconds += delta
	if _open_seconds >= STEADY_SECONDS:
		_log("connected to %s" % _url)
	while _dialer.has_text():
		_read(_dialer.next_text(), world)


## Does nothing if the brain isn't connected. `tick` is when it happened, if that
## wasn't at the last poll: several ticks can run between two of them.
func send(type: String, body: Dictionary, tick := _tick) -> void:
	if not is_open():
		return
	_messages_sent += 1
	var id := "sim-%06d" % _messages_sent
	var message := {"v": VERSION, "type": type, "id": id, "tick": tick, "body": body}
	_dialer.send_text(JSON.stringify(message))


func _read(text: String, world: World) -> void:
	var json := JSON.new()
	var wrong := "not JSON"
	if json.parse(text) == OK:
		if _is_other_version(json.data):
			_dialer.drop(POLICY_VIOLATION, "this sim speaks contract version %d" % VERSION)
			return
		wrong = _schemas.check(json.data)
	if wrong.is_empty() and json.data["type"] not in FROM_BRAIN:
		wrong = "%s goes the other way" % json.data["type"]
	if not wrong.is_empty():
		print("brain: ignored an invalid message: %s" % wrong)
		return
	received.emit(world, json.data["type"], json.data["body"])


static func _is_other_version(message: Variant) -> bool:
	return message is Dictionary and message.get("v") is float and message["v"] != VERSION


func _on_lost(reason: String) -> void:
	var why := "" if reason.is_empty() else ": %s" % reason
	_log("not connected to %s%s (trying every %d s)" % [_url, why, Dialer.RETRY_SECONDS])
	lost.emit()


## Leaves out repeats, so retrying doesn't fill the log.
func _log(line: String) -> void:
	if line != _last_log:
		_last_log = line
		print("brain: %s" % line)
