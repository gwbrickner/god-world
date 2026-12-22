extends RefCounted
## What villagers can plan to do in their free time, from content/goals/
## (decision 0022). A villager's `goals` holds the ones still to do.

const Content := preload("res://content.gd")
const Gathering := preload("res://gathering.gd")
const Menu := preload("res://menu.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const CARRY_ON := "carry_on"

static var _kinds: Dictionary[String, Dictionary] = {}


## The content of one kind of goal.
static func kind(id: String) -> Dictionary:
	return _all()[id]


static func menu(villager: Villager, world: RefCounted) -> Array:
	return Menu.entries(_all().values(), world, villager.id, _is_possible.bind(world))


## The goals to do from a plan's choices (each `action` and `target`). Anything
## that isn't on the menu is left out, and so is carrying on, which is what
## villagers do without a goal.
static func from_choices(choices: Array, villager: Villager, world: RefCounted) -> Array:
	var options := menu(villager, world)
	var goals := []
	for choice: Dictionary in choices:
		var id: String = choice["action"]
		if id != CARRY_ON and Menu.has_choice(options, id, choice["target"]):
			var goal := {"id": id, "target": choice["target"], "is_reached": false}
			if id == Gathering.GATHER:
				goal["until_tick"] = 0  # one load, see gathering.gd
			goals.append(goal)
	return goals


static func is_valid(goal: Dictionary, villager: Villager, world: RefCounted) -> bool:
	if goal["id"] == Gathering.GATHER:  # others may have taken the last of it since
		return Gathering.is_spot(world.entities.get(goal["target"]) as Place)
	return Menu.has_choice(menu(villager, world), goal["id"], goal["target"])


static func _is_possible(kind_of_goal: Dictionary, target: RefCounted, world: RefCounted) -> bool:
	if target is Place and world.taboos.is_taboo((target as Place).id, world):
		return false
	if kind_of_goal["id"] != Gathering.GATHER:
		return true
	return Gathering.problem_with(target as Place, world).is_empty()


static func _all() -> Dictionary[String, Dictionary]:
	if _kinds.is_empty():
		for content in Content.load_all("goals"):
			_kinds[content["id"]] = content
	return _kinds
