extends GutTest
## What the tests of the request board share: a new world, and a brain that a test answers for.

const BrainLink := preload("res://brain_link.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Memories := preload("res://memories.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Plans := preload("res://plans.gd")
const SaveStore := preload("res://save_store.gd")
const Speed := preload("res://speed.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const REASON := "We have nowhere to put the logs."


class PretendBrain:
	extends BrainLink
	var got: Array[Dictionary] = []

	func is_open() -> bool:
		return true

	func send(type: String, body: Dictionary, _tick := -1) -> void:
		got.append({"type": type, "body": body})

	func request_of(villager_id: String) -> Dictionary:
		var found := {}  # the latest
		for message in got:
			if message["type"] != "thought_request":
				continue
			if message["body"]["villager"]["id"] == villager_id:
				found = message["body"]
		return found


var _world: World
var _brain: PretendBrain
var _listeners: Array


func before_each() -> void:
	_start(100)  # so everyone's plan can ask


## A new world on its first morning.
func _start(offers_per_day: int) -> void:
	var config := Content.load_object("config", "world")
	config["proposals"]["offers_per_day"] = offers_per_day
	config["proposals"]["max_open"] = 3
	config["self_build"]["on"] = false  # so that they ask
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_brain = PretendBrain.new()
	_listeners = [
		Plans.new(_world, Thoughts.new(_brain, config)),
		Memories.new(_world, _brain, config["memory_importance"]),
	]
	_world.step()


func _villager(id: String) -> Villager:
	return _world.entities[id]


## Answers this morning's plan of a villager, with a building in it.
func _ask(id: String, building := "storehouse", near: Variant = "forest_1") -> void:
	var request := _brain.request_of(id)
	var body := {"re": request["request_id"], "villager_id": id, "status": "ok"}
	body.merge({"action": "go_to", "target": "well", "reason": "I feel like it."})
	body["propose"] = {"building": building, "near": near, "reason": REASON}
	_brain.received.emit(_world, "action_response", body)


## The board, as clients get it.
func _open() -> Array:
	var snapshot := Messages.snapshot(_world, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	return snapshot.get("requests", [])


## Answers this morning's plan of a villager by backing a request.
func _back(id: String, request_id: String) -> void:
	var request := _brain.request_of(id)
	var body := {"re": request["request_id"], "villager_id": id, "status": "ok"}
	body.merge({"action": "go_to", "target": "well", "reason": "I feel like it."})
	body["back"] = {"request_id": request_id}
	_brain.received.emit(_world, "action_response", body)


func _post_idea(id := "ana", title := "a windmill to grind grain") -> void:
	assert_true(_world.requests.post_idea(_villager(id), title, "My arms hurt.", _world))


func _askers(request: Dictionary) -> Array:
	return request["askers"].map(func(a: Dictionary) -> String: return a["villager_id"])


func _memories() -> Array:
	return (
		_brain
		. got
		. filter(func(m: Dictionary) -> bool: return m["type"] == "memory_event")
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
		. filter(func(b: Dictionary) -> bool: return b["kind"] == "god")
		. map(func(b: Dictionary) -> Array: return [b["villager_ids"], b["text"]])
	)


func _needs() -> Array:
	return _world.requests.offer(_villager("tom"), _world).get("village_needs", [])


func _stock(item: String, count: int) -> void:
	_world.entities["food_store"].stock[item] = count


func _finish(building: String) -> void:
	var spot := Construction.find_site(building, _world.entities["forest_1"], _world)
	Construction.begin(building, spot, _world).finish(Construction.kind(building)["place"])


## Who could ask in the last plan they made.
func _offered() -> Array:
	var ids: Array = _world.entities_of("villager").map(func(v: Villager) -> String: return v.id)
	return ids.filter(func(id: String) -> bool: return "proposals" in _brain.request_of(id))
