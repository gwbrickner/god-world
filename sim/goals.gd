extends RefCounted
## What villagers can plan to do in their free time, from content/goals/
## (decision 0022). A villager's `goals` holds the ones still to do.

const Content := preload("res://content.gd")
const Menu := preload("res://menu.gd")
const Villager := preload("res://villager.gd")

const CARRY_ON := "carry_on"

static var _kinds: Dictionary[String, Dictionary] = {}


## The content of one kind of goal.
static func kind(id: String) -> Dictionary:
	return _all()[id]


static func menu(villager: Villager, world: RefCounted) -> Array:
	return Menu.entries(_all().values(), world, villager.id)


## The goals to do from a plan's choices (each `action` and `target`). Anything
## that isn't on the menu is left out, and so is carrying on, which is what
## villagers do without a goal.
static func from_choices(choices: Array, villager: Villager, world: RefCounted) -> Array:
	var options := menu(villager, world)
	var goals := []
	for choice: Dictionary in choices:
		var id: String = choice["action"]
		if id != CARRY_ON and Menu.has_choice(options, id, choice["target"]):
			goals.append({"id": id, "target": choice["target"], "is_reached": false})
	return goals


static func is_valid(goal: Dictionary, villager: Villager, world: RefCounted) -> bool:
	return Menu.has_choice(menu(villager, world), goal["id"], goal["target"])


static func _all() -> Dictionary[String, Dictionary]:
	if _kinds.is_empty():
		for content in Content.load_all("goals"):
			_kinds[content["id"]] = content
	return _kinds
