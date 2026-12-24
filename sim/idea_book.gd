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

## What would make life nicer, when an idea is about no need of the village: what an entry `answers`
## -> what the scholar hears about it. One of them at a time. With several to choose from, the model
## thought of lanterns every time.
const NICE := {
	"animals": "The animals and birds get little care from anybody",
	"beauty": "The village looks plain, and nothing is there only to be pretty",
	"children": "The children have nothing of their own to play with",
	"dark": "After sunset nobody sees where they're going",
	"evenings": "In the evenings there's little that people do together",
	"remembering": "What happened here gets forgotten, and nothing reminds of it",
	"sick": "The sick and the old have no quiet place to rest",
	"water": "Fetching water and washing takes long and tires everybody",
	"weather": "Rain and storms catch people outside every time",
}

var _entries: Array


func _init() -> void:
	_entries = Content.load_all_if_any("ideas").filter(
		func(entry: Dictionary) -> bool: return "bad" not in entry
	)


## Up to three as {title, reason}, for a kind of need or one of NICE. `there` are the ids
## of what the village has to go on from. The more of what an entry grows from is there, the
## better it fits, and between equals it's luck, so that a scholar gets others the next time.
func examples(kind: String, there: Array, villager: Villager, world: RefCounted) -> Array:
	var wanted: String = ANSWERS.get(kind, kind)
	var fitting := []
	for entry: Dictionary in _entries:
		var has: int = (
			entry["grows_from"].filter(func(id: String) -> bool: return id in there).size()
		)
		if entry["answers"] == wanted and has > 0 and not _is_there(entry, world):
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
