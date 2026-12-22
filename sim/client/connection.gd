extends RefCounted
## The client's end of the link to the sim (docs/contracts/sim-client.md).
## Connects, says hello, and tries again every few seconds when the sim is down.

## One message from the sim.
signal received(type: String, body: Dictionary, tick: int)

const Dialer := preload("res://dialer.gd")

const VERSION := 1
const PATH := "/v1/client"
const DEFAULT_PORT := 8770
const RETRY_SECONDS := Dialer.RETRY_SECONDS

var address := ""

## Tick of the last snapshot, which goes in every message sent.
var last_tick := 0

## Why the sim closed the last connection, if it said. "" once connected again.
var close_reason := ""

## The last tick this PC saw of the server's world, which goes in the hello for a recap. -1
## for never.
var seen_tick := -1

var _dialer := Dialer.new()
var _messages_sent := 0


func _init() -> void:
	_dialer.opened.connect(_on_opened)
	_dialer.lost.connect(_on_lost)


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
	address = new_address.strip_edges()
	close_reason = ""
	last_tick = 0
	seen_tick = -1
	_dialer.start(url_of(address))
	return true


func close() -> void:
	_dialer.stop()


func is_open() -> bool:
	return _dialer.is_open()


## Call once per frame with the real seconds since the last call.
func poll(delta: float) -> void:
	_dialer.poll(delta)
	while _dialer.has_text():
		_read(_dialer.next_text())


## Sends one message and returns its id, or "" if there's no connection.
func send(type: String, body: Dictionary) -> String:
	if not is_open():
		return ""
	_messages_sent += 1
	var id := "client-%06d" % _messages_sent
	var message := {"v": VERSION, "type": type, "id": id, "tick": last_tick, "body": body}
	_dialer.send_text(JSON.stringify(message))
	return id


func _on_opened() -> void:
	close_reason = ""
	var version: String = ProjectSettings.get_setting("application/config/version")
	var body := {"client_version": version, "kind": "pc"}
	if seen_tick >= 0:
		body["last_seen_tick"] = seen_tick
	send("hello", body)


func _on_lost(reason: String) -> void:
	if not reason.is_empty():
		close_reason = reason


func _read(text: String) -> void:
	var message: Variant = JSON.parse_string(text)
	if not message is Dictionary or int(message.get("v", 0)) != VERSION:
		_dialer.drop(1000, "this client can't read that server's messages; update your client")
		return
	var tick := int(message["tick"])
	if message["type"] == "snapshot":
		last_tick = tick
		seen_tick = tick
	received.emit(message["type"], message["body"], tick)
