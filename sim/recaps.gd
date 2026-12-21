extends RefCounted
## While you were away (decision 0036): someone who opens the panel after a while gets a
## few sentences on what they missed. The brain writes them, and only that client gets
## them. Without a brain or an answer there's no recap.

const ClientServer := preload("res://client_server.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

## Ticks. Whoever was away for this long or less missed too little. A placeholder, long
## enough that a phone doesn't cost a thought each time its screen was locked.
const SHORT_BREAK := 360

## The most lines in a request (thought_request.schema.json).
const MAX_LINES := 40

var _server: ClientServer
var _thoughts: Thoughts
var _is_waiting := false  # for one that's being written


func _init(server: ClientServer, thoughts: Thoughts) -> void:
	_server = server
	_thoughts = thoughts
	server.client_returned.connect(_on_client_returned)


## A tick ahead of the world's is from before it went back to an older save.
func _on_client_returned(world: World, client: ClientServer.Client, last_seen_tick: int) -> void:
	if _is_waiting or world.tick - last_seen_tick <= SHORT_BREAK:
		return
	var names := {}
	for villager: Villager in world.entities_of("villager"):
		names[villager.id] = villager.name
	var recap := {
		"since_tick": last_seen_tick,
		"since_text": world.calendar.time_text(last_seen_tick),
		"lines": world.chronicle.lines_since(last_seen_tick, MAX_LINES),
		"names": names,
	}
	_is_waiting = _thoughts.ask_about_village(
		world, {"kind": "recap"}, _on_answer.bind(client, last_seen_tick), {"recap": recap}
	)


func _on_answer(
	_world: World, body: Dictionary, client: ClientServer.Client, last_seen_tick: int
) -> void:
	_is_waiting = false
	if body["status"] == "ok" and body.has("recap"):
		_server.send_if_open(client, "recap", {"since_tick": last_seen_tick, "text": body["recap"]})
