extends RefCounted
## The scholars' book of ideas (#733, decision 0069), content/ideas/: what people thought up and
## wrote down. The entries that fit a village best are examples for its scholars. The `bad` ones
## are only there to train our own model with.

const Content := preload("res://content.gd")
const IdeaWords := preload("res://idea_words.gd")
const Villager := preload("res://villager.gd")

## As many as a request can have (thought_request.schema.json).
const MOST := 3

## What an entry `answers`, for each kind of need in village_needs.gd.
const ANSWERS := {
	"food": "food",
	"houses": "homes",
	"spoiling": "spoiling",
	"far_store": "far",
	"tools": "tools",
	"cold": "cold",
}

## For an idea that solves no problem.
const NICE := [
	"evenings",
	"children",
	"animals",
	"beauty",
	"dark",
	"remembering",
	"water",
	"weather",
	"sick",
]

var _entries: Array


func _init() -> void:
	_entries = Content.load_all_if_any("ideas").filter(
		func(entry: Dictionary) -> bool: return "bad" not in entry
	)


## Up to three as {title, reason}, for a kind of need or "" for something nice. `there` are the ids
## of what the village has to go on from. The more of what an entry grows from is there, the
## better it fits, and between equals it's luck, so that a scholar gets others the next time.
func examples(kind: String, there: Array, villager: Villager, world: RefCounted) -> Array:
	var wanted: Array = NICE if kind.is_empty() else [ANSWERS.get(kind, "")]
	var fitting := []
	for entry: Dictionary in _entries:
		var has: int = (
			entry["grows_from"].filter(func(id: String) -> bool: return id in there).size()
		)
		if entry["answers"] in wanted and has > 0 and not _is_there(entry, world):
			var luck: float = world.ageing.roll(
				villager.id, "%s %d" % [entry["id"], world.tick], world
			)
			fitting.append([has + luck, entry])
	fitting.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return fitting.slice(0, MOST).map(
		func(one: Array) -> Dictionary:
			return {"title": one[1]["title"], "reason": one[1]["reason"]}
	)


## Whether somebody asked for it already, under any name, or it's about a skill or a building that
## they have.
static func _is_there(entry: Dictionary, world: RefCounted) -> bool:
	var title: String = entry["title"]
	var reason: String = entry["reason"]
	if world.techs.knows(IdeaWords.tech_for(title, reason)):
		return true
	var building := IdeaWords.building_for(title, reason)
	if not building.is_empty() and world.self_build.has_one(building, world):
		return true
	return world.requests.board.any(
		func(request: Dictionary) -> bool: return IdeaWords.is_same(title, request["title"])
	)
