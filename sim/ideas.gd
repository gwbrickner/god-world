extends RefCounted
## Asks scholars for something new the village could have, and puts what they come up
## with on the request board (decisions 0034 and 0036). An idea that could lead to something
## they can learn now helps with that instead (#311).

const Content := preload("res://content.gd")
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

## And the most techs.
const MAX_TECHS := 8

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
	if world.requests.is_full():
		return  # there'd be no room for it, and a thought is worth something
	var about := {
		"problems": VillageNeeds.lines(_building_ids, world).slice(0, MAX_PROBLEMS),
		"known": _known(world),
	}
	var techs: Array = world.techs.closest().slice(0, MAX_TECHS)
	if not techs.is_empty():
		about["techs"] = techs.map(_describe_tech)
	var extra := {"idea": about, "depth": "deep"}
	var on_answer := _on_answer.bind(villager.id)
	_thoughts.ask(world, villager, {"kind": "idea"}, MENU, on_answer, [], extra)


static func _describe_tech(id: String) -> Dictionary:
	var tech := Techs.tech(id)
	return {"id": id, "label": tech["label"], "line": tech["line"]}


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
	var id: String = body["tech"] if body.get("tech") != null else ""
	if body.get("idea") == null or id not in world.techs.learnable():
		world.techs.add_scholar_points(world)
	if body.get("idea") == null:
		return
	var idea: Dictionary = body["idea"]
	if id in world.techs.learnable():
		_think_ahead(villager, id, idea["title"], world)
		return
	if not world.requests.post_idea(villager, idea["title"], idea["reason"], world):
		print("idea: %s can't post %s" % [villager_id, idea["title"]])


## The idea is a step towards something they can learn. The news has it, and not the board.
static func _think_ahead(villager: Villager, id: String, title: String, world: World) -> void:
	var name := villager.name.get_slice(" ", 0)
	var what: String = Techs.tech(id)["label"].to_lower()
	var line := "%s has an idea that could lead to %s: %s" % [name, what, title]
	world.happenings.tell("idea", line, [villager.id], world)
	world.techs.add_idea_points(id, world)
