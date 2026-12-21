extends RefCounted
## The simulated world. `step()` is the only thing that moves time forward,
## and it never reads real time (core rule 4).

const Calendar := preload("res://calendar.gd")
const Entity := preload("res://entity.gd")

## Game minutes since the world began. Read-only outside this class.
var tick: int:
	get:
		return _tick

## Names the save file. Never changes for the life of the world.
var world_id := ""
var calendar: Calendar

## Entity id -> Entity.
var entities: Dictionary[String, Entity] = {}

var _tick := 0

## Kind -> Callable that returns a new, empty Entity of that kind.
var _kinds: Dictionary[String, Callable] = {}


func _init(config: Dictionary) -> void:
	calendar = Calendar.new(config)
	world_id = Crypto.new().generate_random_bytes(8).hex_encode()


## Runs exactly one tick (one game minute).
func step() -> void:
	_tick += 1


func time_text() -> String:
	return calendar.time_text(_tick)


## Every kind must be registered before a save that contains it is loaded.
func register_kind(kind: String, factory: Callable) -> void:
	_kinds[kind] = factory


## Makes an empty entity of a registered kind and adds it to the world.
func spawn(kind: String, id: String) -> Entity:
	assert(kind in _kinds, "unregistered kind: %s" % kind)
	assert(id not in entities, "duplicate entity: %s" % id)
	var entity: Entity = _kinds[kind].call()
	entity.kind = kind
	entity.id = id
	entities[id] = entity
	return entity


## Replaces this world's state with a loaded save (see SaveStore.read()).
## Returns an error message, and changes nothing, if the save can't be used.
func restore(saved: Dictionary) -> String:
	var saved_tick: int = saved["tick"]
	if saved_tick < _tick:
		return "the save is at tick %d, behind this world's tick %d" % [saved_tick, _tick]
	for row: Dictionary in saved["entities"]:
		if row["kind"] not in _kinds:
			return "entity %s has unknown kind '%s'" % [row["id"], row["kind"]]
	world_id = saved["world_id"]
	_tick = saved_tick
	entities.clear()
	for row: Dictionary in saved["entities"]:
		spawn(row["kind"], row["id"]).load_state(row["state"])
	return ""
