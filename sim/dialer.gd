extends RefCounted
## A WebSocket connection that this end dials, and dials again every few seconds
## whenever it's down. Knows nothing about what's in the messages.

signal opened

## The connection ended, or couldn't be made. `reason` is what the other end
## said, or "".
signal lost(reason: String)

const RETRY_SECONDS := 5.0
const HEARTBEAT_SECONDS := 10.0

## A connection that isn't up by now is given up on, and tried again.
const CONNECT_TIMEOUT_SECONDS := 10.0

## Godot's default is 64 KB.
const INBOUND_BUFFER_BYTES := 1 << 20

var _url := ""
var _peer: WebSocketPeer  # null between attempts
var _is_open := false
var _wait := 0.0
var _attempt_seconds := 0.0


## Drops any current connection and dials this ws:// address on the next poll().
func start(url: String) -> void:
	stop()
	_url = url
	_wait = 0.0


## Hangs up, without dialing again.
func stop(code := 1000, reason := "") -> void:
	if _peer != null:
		_peer.close(code, reason)
	_peer = null
	_is_open = false
	_url = ""


## Hangs up, says why, and dials again later.
func drop(code: int, reason: String) -> void:
	_peer.close(code, reason)
	_lose(reason)


func is_open() -> bool:
	return _is_open


## Call once per frame with the real seconds since the last call.
func poll(delta: float) -> void:
	if _url.is_empty():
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
				opened.emit()
		WebSocketPeer.STATE_CLOSED:
			_lose(_peer.get_close_reason())


func send_text(text: String) -> void:
	_peer.send_text(text)


## Whether next_text() has anything. Ask before every call: whoever handled the
## last message may have hung up.
func has_text() -> bool:
	return _is_open and _peer.get_available_packet_count() > 0


func next_text() -> String:
	return _peer.get_packet().get_string_from_utf8()


func _dial() -> void:
	_peer = WebSocketPeer.new()
	_peer.inbound_buffer_size = INBOUND_BUFFER_BYTES
	_peer.heartbeat_interval = HEARTBEAT_SECONDS
	_attempt_seconds = 0.0
	if _peer.connect_to_url(_url) != OK:
		_lose("")


func _lose(reason: String) -> void:
	_peer = null
	_is_open = false
	_wait = RETRY_SECONDS
	lost.emit(reason)
