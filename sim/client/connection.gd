extends RefCounted
## The client's end of the link to the sim (docs/contracts/sim-client.md).
## Connects, says hello, and tries again every few seconds when the sim is down.

## One message from the sim.
signal received(type: String, body: Dictionary, tick: int)

const VERSION := 1
const PATH := "/v1/client"
const DEFAULT_PORT := 8770
const RETRY_SECONDS := 5.0
const HEARTBEAT_SECONDS := 10.0

## A connection that isn't up by now is given up on, and tried again.
const CONNECT_TIMEOUT_SECONDS := 10.0

## Room for a snapshot of many villagers. Godot's default is 64 KB.
const INBOUND_BUFFER_BYTES := 1 << 20

var address := ""

## Tick of the last snapshot, which goes in every message sent.
var last_tick := 0

## Why the sim closed the last connection, if it said. "" once connected again.
var close_reason := ""

var _peer: WebSocketPeer  # null between attempts
var _is_open := false
var _wait := 0.0
var _attempt_seconds := 0.0
var _messages_sent := 0


## "host", "host:port" or the full "ws://host:port/v1/client" as a WebSocket
## address, or "" if it can't be one.
static func url_of(text: String) -> String:
	var parts := text.strip_edges().trim_prefix("ws://").trim_suffix(PATH).split(":")
	var host := parts[0]
	if parts.size() > 2 or host.is_empty() or host.contains("/") or host.contains(" "):
		return ""
	var port := DEFAULT_PORT
	if parts.size() == 2:
		if not parts[1].is_valid_int():
			return ""
		port = parts[1].to_int()
	if port < 1 or port > 65535:
		return ""
	return "ws://%s:%d%s" % [host, port, PATH]


## Drops any current connection and goes to this address on the next poll().
## Returns false, changing nothing, if it isn't an address.
func open(new_address: String) -> bool:
	if url_of(new_address).is_empty():
		return false
	close()
	address = new_address.strip_edges()
	close_reason = ""
	last_tick = 0
	_wait = 0.0
	return true


func close() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	_is_open = false


func is_open() -> bool:
	return _is_open


## Call once per frame with the real seconds since the last call.
func poll(delta: float) -> void:
	if address.is_empty():
		return
	if _peer == null:
		_wait -= delta
		if _wait <= 0.0:
			_dial()
		return
	_peer.poll()
	match _peer.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_attempt_seconds += delta
			if _attempt_seconds > CONNECT_TIMEOUT_SECONDS:
				_lose("")
		WebSocketPeer.STATE_OPEN:
			if not _is_open:
				_is_open = true
				close_reason = ""
				var version: String = ProjectSettings.get_setting("application/config/version")
				send("hello", {"client_version": version})
			_read()
		WebSocketPeer.STATE_CLOSED:
			_lose(_peer.get_close_reason())


## Sends one message and returns its id, or "" if there's no connection.
func send(type: String, body: Dictionary) -> String:
	if not _is_open:
		return ""
	_messages_sent += 1
	var id := "client-%06d" % _messages_sent
	var message := {"v": VERSION, "type": type, "id": id, "tick": last_tick, "body": body}
	_peer.send_text(JSON.stringify(message))
	return id


func _dial() -> void:
	_peer = WebSocketPeer.new()
	_peer.inbound_buffer_size = INBOUND_BUFFER_BYTES
	_peer.heartbeat_interval = HEARTBEAT_SECONDS
	_attempt_seconds = 0.0
	if _peer.connect_to_url(url_of(address)) != OK:
		_lose("")


func _lose(reason: String) -> void:
	_peer = null
	_is_open = false
	_wait = RETRY_SECONDS
	if not reason.is_empty():
		close_reason = reason


func _read() -> void:
	# A listener may close the connection, so check it's still there every time.
	while _peer != null and _peer.get_available_packet_count() > 0:
		var message: Variant = JSON.parse_string(_peer.get_packet().get_string_from_utf8())
		if not message is Dictionary or int(message.get("v", 0)) != VERSION:
			_peer.close()
			_lose("this client can't read that server's messages; update your client")
			return
		var tick := int(message["tick"])
		if message["type"] == "snapshot":
			last_tick = tick
		received.emit(message["type"], message["body"], tick)
