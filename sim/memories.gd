extends RefCounted
## Tells the brain what villagers will remember (docs/contracts/sim-brain.md,
## memory_event). The lines are written here by rules. Only what a talk was about
## comes from the AI. Without a brain they're lost: nothing waits for one.

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Goals := preload("res://goals.gd")
const Messages := preload("res://client_messages.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const MAX_LINE := 160

var _brain: BrainLink
var _importance: Dictionary
var _orders: Dictionary[String, Dictionary] = {}  # order id -> its content
var _events_sent := 0

## Keeps ids from being used again after a restart.
var _id_prefix := "ev-%d" % int(Time.get_unix_time_from_system())


## `importance` is memory_importance from content/config/world.json.
func _init(world: World, brain: BrainLink, importance: Dictionary) -> void:
	_brain = brain
	_importance = importance
	for order in Content.load_all("orders"):
		_orders[order["id"]] = order
	world.need_got_urgent.connect(_on_need_got_urgent)
	world.order_obeyed.connect(_on_order_obeyed)
	world.goal_reached.connect(_on_goal_reached)


## A talk that just ended, for remember_talk() to send now or later.
func describe_talk(world: World, a: Villager, b: Villager) -> Dictionary:
	var line := "%s and %s talked" % [_name(a, world), _name(b, world)]
	# One of them may have just set off.
	var place := b.place if a.place.is_empty() else a.place
	var related := [] if place.is_empty() else [place]
	if not place.is_empty():
		line += " at %s" % _place(place, world)
	return {"who": [a, b], "line": line, "related": related, "tick": world.tick}


## `talk` is from describe_talk(). `summary` is what it was about, if anyone knows.
func remember_talk(world: World, talk: Dictionary, summary: String) -> void:
	var line: String = talk["line"]
	if not summary.is_empty():
		line += ": %s" % summary
	_send(world, "talk", talk["who"], line, talk["related"], talk["tick"])


func _on_need_got_urgent(world: World, villager: Villager, need: Dictionary) -> void:
	var name := _name(villager, world)
	var fallback: String = "{name}'s %s got urgent" % need["id"]
	var line: String = need.get("urgent_memory", fallback).replace("{name}", name)
	_send(world, "need", [villager], line)


func _on_order_obeyed(world: World, villager: Villager, order: Dictionary) -> void:
	var name := _name(villager, world)
	var target: String = order["target"]
	var line := "The god told %s to %s, and %s obeyed" % [name, _task(order, world), name]
	_send(world, "order", [villager], line, [] if target.is_empty() else [target])


func _on_goal_reached(world: World, villager: Villager, goal: Dictionary) -> void:
	var other := world.entities[goal["target"]] as Villager
	var target := _place(goal["target"], world) if other == null else _name(other, world)
	var line: String = Goals.kind(goal["id"])["did_memory"]
	line = line.replace("{name}", _name(villager, world)).replace("{target}", target)
	_send(world, "did", [villager], line, [goal["target"]])


## For example "walk to the well" or "wait at the well until 12:00".
func _task(order: Dictionary, world: World) -> String:
	var kind := _orders[order["id"]]
	var until: int = order["until_tick"]
	var target: String = order["target"]
	var where := ""
	if target in world.entities:
		var other := world.entities[target] as Villager
		where = _place(target, world) if other == null else _name(other, world)
	# The plan's wording for several villagers fits after "to" as well.
	var wording: Dictionary = kind.get("readback", {})
	var task: String = wording.get("many_until" if until > 0 else "many", "")
	if task.is_empty():
		task = "%s %s" % [kind["label"].to_lower(), where]
	task = task.replace("{target}", where).strip_edges()
	if until == 0:
		return task
	var end := world.calendar.time_text(until)
	return "%s until %s" % [task, end if until - world.tick >= 1440 else end.right(5)]


## `tick` is when it happened, if that wasn't just now.
func _send(world: World, kind: String, who: Array, line: String, related := [], tick := -1) -> void:
	if not _brain.is_open():
		return
	_events_sent += 1
	var body := {
		"event_id": "%s-%d" % [_id_prefix, _events_sent],
		"villager_ids": who.map(func(villager: Villager) -> String: return villager.id),
		"kind": kind,
		"text": line.left(MAX_LINE),
		"importance": _importance[kind],
	}
	if not related.is_empty():
		body["related_ids"] = related
	_brain.send("memory_event", body, world.tick if tick < 0 else tick)


## Their first name, or the full one if someone else has the same first name.
func _name(villager: Villager, world: World) -> String:
	var first := villager.name.get_slice(" ", 0)
	for other: Villager in world.entities_of("villager"):
		if other != villager and other.name.get_slice(" ", 0) == first:
			return villager.name
	return first


## "the well", or "the Holt house" for a place someone lives in.
func _place(id: String, world: World) -> String:
	for villager: Villager in world.entities_of("villager"):
		if villager.house == id:
			return "the %s" % world.entities[id].label
	return Messages.place_text(id, world)
