extends RefCounted
## Streams the world to PC clients over WebSocket, as set out in
## docs/contracts/sim-client.md. It only ever reads the world. Clients can change
## its speed, which decides how often ticks run and never what one does.

## A client sent a command. `re` is the id of its message.
signal command_given(world: RefCounted, re: String, text: String, scope: Dictionary)

signal command_confirmed(command_id: String, confirmed: bool)

## `reply` is "yes", "no" or "build_it".
signal request_answered(world: RefCounted, request_id: String, reply: String)

## `body` is a chat message: `villager_id`, what to `do`, and with "say" a `text`.
signal chatted(world: RefCounted, client: Client, body: Dictionary)

## `body` is a letter_answer: the letter's `id`, what to `do`, and with "answer" a `text`.
signal letter_answered(world: RefCounted, body: Dictionary)

## A client has just been welcomed. Use send() for what it needs to catch up on.
signal client_joined(client: Client)

## The same, for one that has been here before. The tick is what it says it saw last.
signal client_returned(world: RefCounted, client: Client, last_seen_tick: int)

const DepositWorks := preload("res://deposit_works.gd")
const Calendar := preload("res://calendar.gd")
const Messages := preload("res://client_messages.gd")
const Minds := preload("res://minds.gd")
const Speed := preload("res://speed.gd")

const VERSION := 1
const PATH := "/v1/client"
const HEARTBEAT_SECONDS := 10.0

## How far back a new client gets the news.
const NEWS_DAYS := 7

## What a hello can say it is (decision 0036). Left out means the PC client.
## A watcher is a program, such as the phone alerts (#294). Nobody watches through it.
const KINDS := ["pc", "panel", "watcher"]
const WATCHER := "watcher"

## Room for the messages sent on connecting. Snapshots never queue up.
const OUTBOUND_BUFFER_BYTES := 1 << 20

## WebSocket close code for a message that breaks the contract.
const POLICY_VIOLATION := 1008

const MAX_FAST_FORWARD_DAYS := 40

const MAX_COMMAND_LENGTH := 500
const MAX_CHAT_LENGTH := 240

## The highest number a message can ask for, and the furthest spot. The rules can have less.
const MAX_COUNT := 1000
const MAX_METERS := 1000.0

const REPLIES := ["yes", "no", "build_it"]

const UPDATE_REASON := "update your client: this server speaks contract version %d"

## The most entries of the history in one message.
const HISTORY_PART := 500


class Client:
	extends RefCounted
	var peer := WebSocketPeer.new()
	var greeted := false
	var is_watcher := false  # it doesn't keep the world awake
	var static_text := ""  # the world_static body they have
	var graves := 0  # how many they know of
	var families_text := ""  # the families body they have
	var techs_text := ""  # the techs body they have
	var ground: RefCounted = null  # the ground as they have it
	var ground_version := -1  # and the version that's from
	var wilds_version := -1  # what they know of the wild things
	var history := -1  # up to which entry they have it, or -1 before the first message
	var history_from := 0  # and from which one, while older parts still have to follow
	var happened := 0  # how many happenings there had been, last time
	var today := []  # the lines about today that they have
	var news_tick := -1  # up to when they have the news, or -1 before the first message
	var snapshot_tick := -1
	var next_snapshot_msec := 0


## Where the inspector's mind fields come from. Without it they're left out.
var minds: Minds

var _listener := TCPServer.new()
var _clients: Array[Client] = []
var _speed: Speed
var _max_snapshots_per_second: float
var _messages_sent := 0
var _tick := 0  # the world's, as of the last poll
var _id_pattern := RegEx.create_from_string("^[A-Za-z0-9_.:-]{1,64}$")


func _init(max_snapshots_per_second: float, speed: Speed) -> void:
	_speed = speed
	_max_snapshots_per_second = max_snapshots_per_second


## Port 0 picks any free port; see port().
func listen(port_number: int) -> Error:
	return _listener.listen(port_number)


func port() -> int:
	return _listener.get_local_port()


func client_count() -> int:
	return _clients.size()


## Call once per frame, after the frame's ticks.
func poll(world: RefCounted) -> void:
	_tick = world.tick
	while _listener.is_connection_available():
		var client := Client.new()
		client.peer.outbound_buffer_size = OUTBOUND_BUFFER_BYTES
		client.peer.heartbeat_interval = HEARTBEAT_SECONDS
		if client.peer.accept_stream(_listener.take_connection()) == OK:
			_clients.append(client)
	for client in _clients:
		client.peer.poll()
		_read(client, world)
		if client.greeted and client.peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_send_updates(client, world)
	_clients = _clients.filter(
		func(client: Client) -> bool:
			return client.peer.get_ready_state() != WebSocketPeer.STATE_CLOSED
	)
	_speed.set_client_count(_watching_count())


## Sends a message to every client that has said hello.
func broadcast(type: String, body: Dictionary) -> void:
	for client in _clients:
		if client.greeted and client.peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			send(client, type, body)


func send(client: Client, type: String, body: Dictionary) -> void:
	_messages_sent += 1
	var id := "sim-%06d" % _messages_sent
	var message := {"v": VERSION, "type": type, "id": id, "tick": _tick, "body": body}
	client.peer.send_text(JSON.stringify(message))


## For an answer that took a while: the client may be gone by now.
func send_if_open(client: Client, type: String, body: Dictionary) -> void:
	if client.peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		send(client, type, body)


## Clients that have said hello and are still there, without watchers.
func _watching_count() -> int:
	var count := 0
	for client in _clients:
		if (
			client.greeted
			and not client.is_watcher
			and client.peer.get_ready_state() == WebSocketPeer.STATE_OPEN
		):
			count += 1
	return count


func _read(client: Client, world: RefCounted) -> void:
	while (
		client.peer.get_ready_state() == WebSocketPeer.STATE_OPEN
		and client.peer.get_available_packet_count() > 0
	):
		var packet := client.peer.get_packet()
		var problem := "messages are text"
		if client.peer.was_string_packet():
			problem = _handle(client, packet.get_string_from_utf8(), world)
		if not problem.is_empty():
			print("client: disconnected %s: %s" % [client.peer.get_connected_host(), problem])
			client.peer.close(POLICY_VIOLATION, problem)


## Acts on one message. Returns why it breaks the contract, or "".
func _handle(client: Client, text: String, world: RefCounted) -> String:
	if not client.peer.get_requested_url().ends_with(PATH):
		return "the address is %s" % PATH
	var json := JSON.new()
	var problem := "not a JSON object"
	if json.parse(text) == OK and json.data is Dictionary:
		problem = _envelope_problem(json.data)
	if not problem.is_empty():
		return problem
	var message: Dictionary = json.data
	match message["type"]:
		"hello":
			problem = _on_hello(client, message["body"], world)
		"inspect":
			problem = _on_inspect(client, message, world)
		"set_speed":
			problem = _on_set_speed(client, message["body"], world)
		"command":
			problem = _on_command(client, message, world)
		"command_confirm":
			problem = _on_command_confirm(client, message["body"])
		"chat":
			problem = _on_chat(client, message["body"], world)
		"letter_answer":
			problem = _on_letter_answer(message["body"], world)
		"use_power":
			problem = _on_use_power(client, message, world)
		"build_here":
			problem = _on_build_here(client, message, world)
		"request_answer":
			problem = _on_request_answer(client, message["body"], world)
		_:
			problem = "unknown message type"
	return problem


func _envelope_problem(message: Dictionary) -> String:
	var version: Variant = message.get("v")
	if _is_whole_number(version) and int(version) != VERSION:
		return UPDATE_REASON % VERSION
	if (
		_has_exactly(message, ["v", "type", "id", "tick", "body"])
		and _is_whole_number(version)
		and message["type"] is String
		and _is_id(message["id"])
		and _is_whole_number(message["tick"])
		and message["body"] is Dictionary
	):
		return ""
	return "bad envelope"


func _on_hello(client: Client, body: Dictionary, world: RefCounted) -> String:
	if client.greeted:
		return "already said hello"
	var version: Variant = body.get("client_version")
	if not version is String or version.is_empty() or version.length() > 64:
		return "bad hello"
	var known := ["client_version", "kind", "last_seen_tick"]
	if (
		not body.keys().all(func(key: String) -> bool: return key in known)
		or body.get("kind", KINDS[0]) not in KINDS
		or not _is_whole_number(body.get("last_seen_tick", 0.0))
	):
		return "bad hello"
	client.greeted = true
	client.is_watcher = body.get("kind", "") == WATCHER
	_speed.set_client_count(_watching_count())
	send(client, "welcome", Messages.welcome(world, _speed, _max_snapshots_per_second))
	client_joined.emit(client)
	if "last_seen_tick" in body and not client.is_watcher:
		client_returned.emit(world, client, int(body["last_seen_tick"]))
	return ""


func _on_inspect(client: Client, message: Dictionary, world: RefCounted) -> String:
	if not client.greeted:
		return "say hello first"
	var body: Dictionary = message["body"]
	if not _has_exactly(body, ["villager_id"]) or not _is_id(body["villager_id"]):
		return "bad inspect"
	var on_mind := _send_detail.bind(client, message["id"], body["villager_id"], world)
	if minds == null or body["villager_id"] not in world.entities:
		on_mind.call({})
	else:
		minds.fetch(world, body["villager_id"], on_mind)
	return ""


func _send_detail(
	mind: Dictionary, client: Client, re: String, villager_id: String, world: RefCounted
) -> void:
	send_if_open(client, "villager_detail", Messages.villager_detail(world, re, villager_id, mind))


func _on_set_speed(client: Client, body: Dictionary, world: RefCounted) -> String:
	if not client.greeted:
		return "say hello first"
	var mode: Variant = body.get("mode")
	if not mode is String or mode not in [Speed.NORMAL, Speed.FAST]:
		return "bad set_speed"
	if _has_exactly(body, ["mode"]):
		if mode == Speed.FAST:
			_speed.go_fast()
		else:
			_speed.go_normal()
		return ""
	if mode == Speed.FAST and _has_exactly(body, ["mode", "until"]) and _is_until(body["until"]):
		_speed.go_fast(Speed.target_tick(body["until"], world.tick, world.calendar))
		return ""
	return "bad set_speed"


func _on_command(client: Client, message: Dictionary, world: RefCounted) -> String:
	if not client.greeted:
		return "say hello first"
	var body: Dictionary = message["body"]
	if not _has_exactly(body, ["text", "scope"]) or not body["text"] is String:
		return "bad command"
	var length: int = body["text"].length()
	if length < 1 or length > MAX_COMMAND_LENGTH or not _is_scope(body["scope"]):
		return "bad command"
	command_given.emit(world, message["id"], body["text"], body["scope"])
	return ""


func _on_command_confirm(client: Client, body: Dictionary) -> String:
	if not client.greeted:
		return "say hello first"
	if (
		not _has_exactly(body, ["command_id", "confirmed"])
		or not _is_id(body["command_id"])
		or not body["confirmed"] is bool
	):
		return "bad command_confirm"
	command_confirmed.emit(body["command_id"], body["confirmed"])
	return ""


func _on_request_answer(client: Client, body: Dictionary, world: RefCounted) -> String:
	if not client.greeted:
		return "say hello first"
	if (
		not _has_exactly(body, ["request_id", "answer"])
		or not _is_id(body["request_id"])
		or body["answer"] not in REPLIES
	):
		return "bad request_answer"
	request_answered.emit(world, body["request_id"], body["answer"])
	return ""


func _on_use_power(client: Client, message: Dictionary, world: RefCounted) -> String:
	if not client.greeted:
		return "say hello first"
	var body: Dictionary = message["body"]
	var known := ["power", "at", "target", "count", "text", "hour"]
	if (
		not body.keys().all(func(key: String) -> bool: return key in known)
		or not _is_id(body.get("power"))
		or "at" in body and ("target" in body or not _is_spot(body["at"]))
		or "target" in body and not _is_id(body["target"])
		or "count" in body and not _is_count(body["count"])
		or "text" in body and not body["text"] is String
		or "hour" in body and not _is_hour(body["hour"])
	):
		return "bad use_power"
	var result: Dictionary = world.powers.use(body, world)
	result.merge({"re": message["id"], "power": body["power"]})
	send(client, "power_result", result)
	return ""


func _on_build_here(client: Client, message: Dictionary, world: RefCounted) -> String:
	if not client.greeted:
		return "say hello first"
	var body: Dictionary = message["body"]
	if (
		not _has_exactly(body, ["building", "place"])
		or not _is_id(body["building"])
		or not _is_id(body["place"])
	):
		return "bad build_here"
	var result := DepositWorks.build_here(body["building"], body["place"], world)
	send(client, "build_result", result.merged({"re": message["id"]}))
	return ""


func _on_chat(client: Client, body: Dictionary, world: RefCounted) -> String:
	var is_right := false
	match body.get("do"):
		"start":
			is_right = _has_exactly(body, ["villager_id", "do"])
			if "letter_id" in body:
				is_right = _has_exactly(body, ["villager_id", "do", "letter_id"])
				is_right = is_right and _is_letter(body["letter_id"])
		"end":
			is_right = _has_exactly(body, ["villager_id", "do"])
		"say":
			is_right = _has_exactly(body, ["villager_id", "do", "text"]) and _is_said(body["text"])
	if not is_right or not _is_id(body["villager_id"]):
		return "bad chat"
	chatted.emit(world, client, body)
	return ""


func _on_letter_answer(body: Dictionary, world: RefCounted) -> String:
	var is_right := false
	match body.get("do"):
		"read":
			is_right = _has_exactly(body, ["id", "do"])
		"answer":
			is_right = _has_exactly(body, ["id", "do", "text"]) and _is_said(body["text"])
	if not is_right or not _is_letter(body["id"]):
		return "bad letter_answer"
	letter_answered.emit(world, body)
	return ""


static func _is_said(text: Variant) -> bool:
	return text is String and not text.strip_edges().is_empty() and text.length() <= MAX_CHAT_LENGTH


static func _is_letter(id: Variant) -> bool:
	return id is String and id.begins_with("letter-") and id.trim_prefix("letter-").is_valid_int()


func _is_hour(value: Variant) -> bool:
	return value is float and value == floorf(value) and value >= 0 and value < 24


func _is_count(value: Variant) -> bool:
	return _is_whole_number(value) and value >= 1 and value <= MAX_COUNT


func _is_spot(value: Variant) -> bool:
	return (
		value is Dictionary
		and _has_exactly(value, ["x", "z"])
		and _is_meters(value["x"])
		and _is_meters(value["z"])
	)


func _is_meters(value: Variant) -> bool:
	return (value is float or value is int) and absf(value) <= MAX_METERS


## {"all": true} or {"villagers": [at least one id, no id twice]}.
func _is_scope(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if _has_exactly(value, ["all"]):
		return value["all"] is bool and value["all"]
	if not _has_exactly(value, ["villagers"]) or not value["villagers"] is Array:
		return false
	var ids: Array = value["villagers"]
	return (
		not ids.is_empty()
		and ids.all(_is_id)
		and ids.all(func(id: String) -> bool: return ids.count(id) == 1)
	)


## {"next": "morning"}, {"next": "season"} or {"days": 1 to 40}.
func _is_until(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if _has_exactly(value, ["next"]):
		return value["next"] is String and value["next"] in ["morning", "season"]
	return (
		_has_exactly(value, ["days"])
		and _is_whole_number(value["days"])
		and value["days"] >= 1
		and value["days"] <= MAX_FAST_FORWARD_DAYS
	)


## Sends the static world, the graves, the families, the techs, the history and the news if they're
## new to them, and a snapshot if there's a tick they haven't seen, they aren't getting
## them too fast and the last one is out the door. A slow client therefore skips to the
## newest.
func _send_updates(client: Client, world: RefCounted) -> void:
	var now := Time.get_ticks_msec()
	if (
		client.snapshot_tick == world.tick
		or now < client.next_snapshot_msec
		or client.peer.get_current_outbound_buffered_amount() > 0
	):
		return
	var static_body := Messages.world_static(world)
	var static_text := JSON.stringify(static_body)
	if static_text != client.static_text:
		client.static_text = static_text
		send(client, "world_static", static_body)
	var graves: int = world.deaths.buried().size()
	if graves != client.graves:
		client.graves = graves
		send(client, "graves", Messages.graves(world))
	_send_ground(client, world)
	_send_wilds(client, world)
	_send_chronicle(client, world)
	var families := Messages.families(world)
	var families_text := JSON.stringify(families)
	if families_text != client.families_text:
		client.families_text = families_text
		send(client, "families", families)
	# Progress only moves on the hour, so this goes out at most once a game hour (#310).
	var techs := Messages.techs(world)
	var techs_text := JSON.stringify(techs)
	if techs_text != client.techs_text:
		client.techs_text = techs_text
		send(client, "techs", techs)
	var is_first := client.snapshot_tick < 0
	send(client, "snapshot", Messages.snapshot(world, _speed))
	var new: Array = [] if is_first else world.happenings.since(client.happened)
	client.happened = world.happenings.count
	if not new.is_empty():
		send(client, "happenings", Messages.happenings(new, world))
	client.snapshot_tick = world.tick
	client.next_snapshot_msec = now + ceili(1000.0 / _max_snapshots_per_second)


## All of it once, and after that what looks different, at most once a game day.
func _send_ground(client: Client, world: RefCounted) -> void:
	if not world.ground.is_made() or client.ground_version == world.ground.version:
		return
	client.ground_version = world.ground.version
	if client.ground == null:
		client.ground = world.ground.copy()
		send(client, "ground", world.ground.describe())
		return
	var changed: Array = world.ground.changes_since(client.ground)
	if not changed.is_empty():
		world.ground.keep_for(client.ground, changed)
		send(client, "ground", world.ground.describe_changes(changed))


## All of it once, and after that what's different (#727).
func _send_wilds(client: Client, world: RefCounted) -> void:
	var known := client.wilds_version
	if not world.wilds.is_made() or known == world.wilds.version:
		return
	client.wilds_version = world.wilds.version
	var body: Dictionary = world.wilds.describe() if known < 0 else world.wilds.changes_since(known)
	if not body.is_empty():
		send(client, "wilds", body)


## Once everything they need, and after that what's new.
func _send_chronicle(client: Client, world: RefCounted) -> void:
	var count: int = world.chronicle.history.size()
	if client.history < 0:
		client.history_from = maxi(count - HISTORY_PART, 0)
		_send_history(client, client.history_from, count, {}, world)
		client.history = count
	elif client.history_from > 0:
		var from := maxi(client.history_from - HISTORY_PART, 0)
		var to := client.history_from
		client.history_from = from
		_send_history(client, from, to, {"older": true}, world)
	if count > client.history:
		var from := maxi(client.history, count - HISTORY_PART)
		send(client, "history", Messages.history(world, from, count))
		client.history = count
	var is_first := client.news_tick < 0
	var since: int = world.tick - NEWS_DAYS * Calendar.MINUTES_PER_DAY
	if not is_first:
		since = client.news_tick
	var news := Messages.news(world, since)
	news["today"] = Messages.today(world)
	if is_first or not news["entries"].is_empty() or news["today"] != client.today:
		client.today = news["today"]
		send(client, "news", news)
		client.news_tick = (
			0 if world.chronicle.news.is_empty() else world.chronicle.news[-1]["tick"]
		)


## In parts, the newest first, because a message can't be as long as a whole history.
func _send_history(
	client: Client, from: int, to: int, extra: Dictionary, world: RefCounted
) -> void:
	var body := Messages.history(world, from, to).merged(extra)
	if from > 0:
		body["more"] = true
	send(client, "history", body)


func _has_exactly(object: Dictionary, keys: Array) -> bool:
	return object.size() == keys.size() and object.has_all(keys)


func _is_id(value: Variant) -> bool:
	return value is String and _id_pattern.search(value) != null


## JSON numbers arrive as floats.
func _is_whole_number(value: Variant) -> bool:
	return value is float and value >= 0.0 and value == floorf(value)
