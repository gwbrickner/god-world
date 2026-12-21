extends RefCounted
## Hands Graeson's orders to villagers (decision 0020). Every order is checked
## first, since it was chosen by the AI. The routine then sees each one through
## (see routine.gd).

const Content := preload("res://content.gd")
const Villager := preload("res://villager.gd")

const CARRY_ON := "carry_on"
const GO_HOME := "go_home"

## How close to stand to someone, in meters.
const BESIDE := 1.5

var _kinds: Dictionary[String, Dictionary] = {}  # order id -> its content


## Takes the parsed content/orders/.
func _init(kinds := Content.load_all("orders")) -> void:
	for kind in kinds:
		_kinds[kind["id"]] = kind


## What villagers can be told to do right now, as a god_command's menu.
func menu(world: RefCounted) -> Array:
	var entries := []
	for id in _kinds:
		var entry := {"id": id, "hint": _kinds[id]["hint"]}
		var targets := []
		if _kinds[id]["target"] == "place":
			for place in world.entities_of("place"):
				targets.append({"id": place.id, "label": place.label})
		elif _kinds[id]["target"] == "villager":
			for villager in world.entities_of("villager"):
				targets.append({"id": villager.id, "label": villager.name})
		if not targets.is_empty():
			entry["targets"] = targets
		entries.append(entry)
	return entries


## Gives one order from a god_orders message to everyone in its scope. Returns
## why it can't be done, with nobody told, or "".
func hand_out(order: Dictionary, world: RefCounted) -> String:
	var problem := _problem_with(order, world)
	if not problem.is_empty():
		return problem
	var stuck := PackedStringArray()
	for villager: Villager in _scope(order, world):
		if not _give(order, villager, world):
			stuck.append(villager.name)
	return "" if stuck.is_empty() else "%s can't get there" % ", ".join(stuck)


## Whether a villager's order is one that could have come from the menu.
func is_valid(villager: Villager, world: RefCounted) -> bool:
	var id: String = villager.order.get("id", "")
	if id not in _kinds or id == CARRY_ON:
		return false
	var target: String = villager.order["target"]
	if _kinds[id]["target"] == "none":
		return target.is_empty()
	return target in world.entities and world.entities[target].kind == _kinds[id]["target"]


func _problem_with(order: Dictionary, world: RefCounted) -> String:
	var id: String = order["action"]
	if id not in _kinds:
		return "there's no order called %s" % id
	var problem := _problem_with_target(id, order["target"], world)
	if problem.is_empty() and "until_tick" in order:
		if not _kinds[id]["can_wait"]:
			problem = "%s can't have an end time" % id
		elif order["until_tick"] <= world.tick:
			problem = "its end time has already passed"
	if problem.is_empty():
		problem = _problem_with_scope(order, world)
	return problem


func _problem_with_target(id: String, target_id: Variant, world: RefCounted) -> String:
	var kind: String = _kinds[id]["target"]
	if kind == "none":
		if target_id != null:
			return "%s takes no target" % id
		return "" if id in [CARRY_ON, GO_HOME] else "villagers can't do %s yet" % id
	var target: RefCounted = null if target_id == null else world.entities.get(target_id)
	if target == null or target.kind != kind:
		return "%s needs a %s to go to" % [id, kind]
	return ""


func _problem_with_scope(order: Dictionary, world: RefCounted) -> String:
	for villager_id: String in order["scope"].get("villagers", []):
		if villager_id not in world.entities or world.entities[villager_id].kind != "villager":
			return "nobody here is called %s" % villager_id
		if villager_id == order["target"]:
			return "%s can't go to themselves" % world.entities[villager_id].name
	return ""


func _scope(order: Dictionary, world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool:
			var is_included: bool = villager.id in order["scope"].get("villagers", [villager.id])
			return is_included and villager.id != order["target"]
	)


## Replaces any older order. Returns false, changing nothing, if they can't get
## there.
func _give(order: Dictionary, villager: Villager, world: RefCounted) -> bool:
	var id: String = order["action"]
	if id == CARRY_ON:
		if not villager.order.is_empty():
			villager.order = {}
			villager.activity = "idle"
			var cancel := {"id": id, "target": "", "until_tick": 0}
			world.order_obeyed.emit(world, villager, cancel)
		return true
	# They set off from where they really are, on the way somewhere or not.
	villager.settle(world)
	var can_go := false
	if id == GO_HOME:
		can_go = villager.house in world.entities and villager.walk_to(villager.house, world)
	elif _kinds[id]["target"] == "villager":
		var other: Villager = world.entities[order["target"]]
		other.settle(world)
		can_go = villager.walk_beside(other, BESIDE, world)
	else:
		can_go = villager.walk_to(order["target"], world)
	if not can_go:
		return false
	villager.leave_talk(world)
	villager.linger_until = 0
	villager.activity = id
	villager.order = {
		"id": id,
		"target": "" if order["target"] == null else order["target"],
		"until_tick": int(order.get("until_tick", 0)),
	}
	world.order_obeyed.emit(world, villager, villager.order)
	return true
