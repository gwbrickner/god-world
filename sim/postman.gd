extends RefCounted
## Brings letters (#333): asks the brain for the words in the evening, tells every client about
## letters, and takes back what he does with them. Without a brain nobody writes.

const ClientServer := preload("res://client_server.gd")
const Letters := preload("res://letters.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const EVENING := 20 * 60
const REAL_DAY := 24 * 60 * 60

var _world: World
var _server: ClientServer
var _thoughts: Thoughts
var _most := 0
var _written_at: Array[float] = []  # real seconds, so that a fast night doesn't fill his mailbox
var _is_waiting := false


## `config` is content/config/world.json.
func _init(world: World, server: ClientServer, thoughts: Thoughts, config: Dictionary) -> void:
	_world = world
	_server = server
	_thoughts = thoughts
	_most = int(config["letters"]["most_a_real_day"])
	world.minute_passed.connect(_on_minute)
	world.letters.changed.connect(_on_changed)
	server.client_joined.connect(_on_client_joined)
	server.letter_answered.connect(_on_answered)


func _on_minute(world: World) -> void:
	if _is_waiting or world.calendar.minute_of_day(world.tick) != EVENING:
		return
	var now := Time.get_unix_time_from_system()
	_written_at = _written_at.filter(func(at: float) -> bool: return now - at < REAL_DAY)
	if _written_at.size() >= _most:
		return
	var reason: Dictionary = world.letters.pick(world)
	if reason.is_empty():
		return
	var letter := {"why": reason["why"], "about": reason["about"]}
	var writer: Villager = world.entities[reason["who"]]
	_is_waiting = _thoughts.ask_for_letter(world, writer, letter, _on_written.bind(reason))


## If the model had no words, the reason is still there tomorrow.
func _on_written(world: World, body: Dictionary, reason: Dictionary) -> void:
	_is_waiting = false
	if body["status"] == "ok" and "letter" in body and reason["who"] in world.entities:
		_written_at.append(Time.get_unix_time_from_system())
		world.letters.write(reason, body["letter"], world)


func _on_changed(letter: Dictionary) -> void:
	_server.broadcast("letters", {"entries": [letter]})


func _on_client_joined(client: ClientServer.Client) -> void:
	if not _world.letters.kept.is_empty():
		_server.send(client, "letters", {"entries": _world.letters.kept})


func _on_answered(world: World, body: Dictionary) -> void:
	if body["do"] == "read":
		world.letters.read(body["id"])
	else:
		world.letters.answer(body["id"], " ".join(body["text"].split("\n", false)), world)
