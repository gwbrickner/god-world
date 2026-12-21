extends SceneTree
## A small PC client for tests: connects, says hello, inspects two villagers,
## fast-forwards to the next morning, and prints every message it gets as one
## JSON line. Quits after the second snapshot, with exit code 1 if that takes
## over 20 seconds.
##
##   godot --headless --path sim -s <this file> -- <port>

const GIVE_UP_MSEC := 20_000

var _peer := WebSocketPeer.new()
var _greeted := false
var _snapshots := 0


func _initialize() -> void:
	_peer.connect_to_url("ws://127.0.0.1:%s/v1/client" % OS.get_cmdline_user_args()[0])


func _process(_delta: float) -> bool:
	_peer.poll()
	if _peer.get_ready_state() == WebSocketPeer.STATE_OPEN and not _greeted:
		_greeted = true
		_send("hello", {"client_version": "probe"})
		_send("inspect", {"villager_id": "ana"})
		_send("inspect", {"villager_id": "nobody"})
		_send("set_speed", {"mode": "fast", "until": {"next": "morning"}})
	while _peer.get_available_packet_count() > 0:
		var text := _peer.get_packet().get_string_from_utf8()
		print(text)
		if JSON.parse_string(text)["type"] == "snapshot":
			_snapshots += 1
	if _snapshots >= 2:
		quit(0)
	elif Time.get_ticks_msec() > GIVE_UP_MSEC:
		printerr("ERROR: gave up waiting for the server")
		quit(1)
	return false


func _send(type: String, body: Dictionary) -> void:
	var message := {"v": 1, "type": type, "id": "client-%s" % type, "tick": 0, "body": body}
	_peer.send_text(JSON.stringify(message))
