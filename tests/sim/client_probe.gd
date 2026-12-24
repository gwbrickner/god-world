extends SceneTree
## A small PC client for tests: connects, says hello, inspects two villagers,
## fast-forwards to the next morning, gives a command and cancels its plan, gives
## it again and confirms it, talks with a villager, and prints every message it
## gets as one JSON line. Quits once that's carried out (or, without a brain, the
## first one failed), the talk has its answer or is over, and the second snapshot
## is in, with exit code 1 if that takes over 20 seconds.
##
##   godot --headless --path sim -s <this file> -- <port>

const GIVE_UP_MSEC := 20_000
const COMMAND := {"text": "everyone go to the well", "scope": {"all": true}}

var _peer := WebSocketPeer.new()
var _greeted := false
var _snapshots := 0
var _has_cancelled := false
var _is_command_over := false
var _is_answered := false


func _initialize() -> void:
	_peer.inbound_buffer_size = 1 << 20  # as the app
	_peer.connect_to_url("ws://127.0.0.1:%s/v1/client" % OS.get_cmdline_user_args()[0])


func _process(_delta: float) -> bool:
	_peer.poll()
	if _peer.get_ready_state() == WebSocketPeer.STATE_OPEN and not _greeted:
		_greeted = true
		_send("hello", {"client_version": "probe"})
		_send("inspect", {"villager_id": "ana"})
		_send("inspect", {"villager_id": "nobody"})
		_send("set_speed", {"mode": "fast", "until": {"next": "morning"}})
		_send("command", COMMAND)
		_send("chat", {"villager_id": "tom", "do": "start"})
		_send("chat", {"villager_id": "tom", "do": "say", "text": "How is the well?"})
	while _peer.get_available_packet_count() > 0:
		var text := _peer.get_packet().get_string_from_utf8()
		print(text)
		var message: Dictionary = JSON.parse_string(text)
		if message["type"] == "snapshot":
			_snapshots += 1
		elif message["type"] == "command_status":
			_on_status(message["body"])
		elif message["type"] == "chat_state":
			var lines: Array = message["body"]["lines"]
			var has_answer: bool = lines.any(
				func(line: Dictionary) -> bool: return line["from"] == "villager"
			)
			_is_answered = _is_answered or has_answer or "ended" in message["body"]
	if _snapshots >= 2 and _is_command_over and _is_answered:
		quit(0)
	elif Time.get_ticks_msec() > GIVE_UP_MSEC:
		printerr("ERROR: gave up waiting for the server")
		quit(1)
	return false


func _on_status(body: Dictionary) -> void:
	match body["status"]:
		"planned":
			_send(
				"command_confirm", {"command_id": body["command_id"], "confirmed": _has_cancelled}
			)
		"cancelled":
			_has_cancelled = true
			_send("command", COMMAND)
		"carried_out", "failed":
			_is_command_over = true


func _send(type: String, body: Dictionary) -> void:
	var message := {"v": 1, "type": type, "id": "client-%s" % type, "tick": 0, "body": body}
	_peer.send_text(JSON.stringify(message))
