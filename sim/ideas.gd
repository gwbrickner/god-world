extends RefCounted
## Asks scholars for something new the village could have, and puts what they come up
## with on the request board (decisions 0034 and 0036). An idea that could lead to something
## they can learn now helps with that instead (#311).

const Content := preload("res://content.gd")
const IdeaWords := preload("res://idea_words.gd")
const Place := preload("res://place.gd")
const Techs := preload("res://techs.gd")
const Thinking := preload("res://thinking.gd")
const Thoughts := preload("res://thoughts.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

## A request always has a menu, but there's nothing to choose here.
const MENU := [{"id": Thinking.THINK, "hint": "Think about what the village could have."}]

const MAX_LINE := 160

## The most problems a request can list (thought_request.schema.json).
const MAX_PROBLEMS := 4

## How many techs a scholar can choose from, and how often it's about them. Placeholders.
const MOST_TO_LEARN := 4
const SHARE_LEARNING := 0.5

## The news has the first idea about each tech, and after that one in so many days (#439).
const DAYS_BETWEEN := 5

var _thoughts: Thoughts
var _building_ids := []
var _building_names := []
var _item_names := []


func _init(world: World, thoughts: Thoughts) -> void:
	_thoughts = thoughts
	for building in Content.load_all("buildings"):
		_building_ids.append(building["id"])
		_building_names.append(building["label"].to_lower())
	for item in Content.load_all("items"):
		_item_names.append(item["id"].replace("_", " "))
	world.idea_due.connect(_on_idea_due)


func _on_idea_due(world: World, villager: Villager) -> void:
	var learn := _to_learn(villager, world)
	if learn.is_empty() and world.requests.is_full():
		return  # there'd be no room for it, and a thought is worth something
	var about := {
		"problems": VillageNeeds.lines(_building_ids, world).slice(0, MAX_PROBLEMS),
		"known": _known(world),
	}
	if not learn.is_empty():
		about["learn"] = learn
	var extra := {"idea": about, "depth": "deep"}
	var on_answer := _on_answer.bind(villager.id)
	_thoughts.ask(world, villager, {"kind": "idea"}, MENU, on_answer, [], extra)


## With a full board a scholar thinks only about what the village could learn next, and otherwise
## about every second time (#439). It looks random, but it's always the same for the same tick. So
## the village learns on, however long its god takes to answer. Closest to done first.
static func _to_learn(villager: Villager, world: World) -> Array:
	var luck: float = world.ageing.roll(villager.id, "learning %d" % world.tick, world)
	if not world.requests.is_full() and luck >= SHARE_LEARNING:
		return []
	return world.techs.closest().slice(0, MOST_TO_LEARN).map(
		func(id: String) -> Dictionary:
			var tech := Techs.tech(id)
			return {"id": id, "label": tech["label"], "line": tech["line"]}
	)


## What the village has or could make already, and what's on the board, so that the idea
## is something new.
func _known(world: World) -> Array:
	var buildings := _building_names.duplicate()
	for place: Place in world.entities_of("place"):
		if place.label.to_lower() not in buildings:
			buildings.append(place.label.to_lower())
	var asked := world.requests.board.map(
		func(request: Dictionary) -> String: return request["title"]
	)
	return (
		_list("buildings and places", buildings)
		+ _list("items", _item_names)
		+ _list("on the board", asked)
	)


## "items: wood, stone", on as many lines as it takes.
static func _list(what: String, names: Array) -> Array:
	var lines := []
	for name: String in names:
		if lines.is_empty() or lines[-1].length() + name.length() + 2 > MAX_LINE:
			lines.append("%s: %s" % [what, name])
		else:
			lines[-1] += ", %s" % name
	return lines


func _on_answer(world: World, body: Dictionary, villager_id: String) -> void:
	var villager := world.entities.get(villager_id) as Villager
	if villager == null or body["status"] != "ok":
		return
	if body.get("idea") == null:
		world.techs.add_scholar_points(world)
		return
	var idea: Dictionary = body["idea"]
	if "tech" in idea:
		if idea["tech"] in world.techs.learnable():  # and not learned since they were asked
			_think_ahead(villager, idea["tech"], idea["title"], world)
		return
	var id := IdeaWords.tech_for(idea["title"], idea["reason"])
	if world.techs.takes_idea(id, world):
		_think_ahead(villager, id, idea["title"], world)
		return
	world.techs.add_scholar_points(world)
	if not world.requests.post_idea(villager, idea["title"], idea["reason"], world):
		print("idea: %s can't post %s" % [villager_id, idea["title"]])


## The idea is a step towards something they can learn. The news has it now and then, and the
## board never.
static func _think_ahead(villager: Villager, id: String, title: String, world: World) -> void:
	world.techs.add_idea(id, world)
	if not _is_news(id, world):
		return
	var name := villager.name.get_slice(" ", 0)
	var what := [name, _name_of(id), title]
	var line := "%s has an idea that could lead to %s: %s" % what
	var first: String = world.techs.first_missing(id)
	if first != id:
		line += ". First they need %s" % _name_of(first)
	world.happenings.tell("idea", line, [villager.id], world)


static func _is_news(id: String, world: World) -> bool:
	var told: Dictionary = world.techs.ideas_told
	var today: int = world.calendar.days_elapsed(world.tick)
	if id in told and told.values().max() > today - DAYS_BETWEEN:
		return false
	told[id] = today
	return true


static func _name_of(id: String) -> String:
	return Techs.tech(id)["label"].to_lower()
