extends RefCounted
## Asks scholars for something new the village could have, and puts what they come up
## with on the request board (decisions 0034 and 0036). An idea that could lead to something
## they can learn now helps with that instead (#311).

const Ageing := preload("res://ageing.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const IdeaBook := preload("res://idea_book.gd")
const IdeaWords := preload("res://idea_words.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Shelter := preload("res://shelter.gd")
const Studies := preload("res://studies.gd")
const Techs := preload("res://techs.gd")
const Thinking := preload("res://thinking.gd")
const Thoughts := preload("res://thoughts.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

## A request always has a menu, but there's nothing to choose here.
const MENU := [{"id": Thinking.THINK, "hint": "Think about what the village could have."}]

const MAX_LINE := 160

## As many as a request can have to go on from (thought_request.schema.json).
const MOST_STEPS := 40

const ANIMALS := {"sheep": "sheep", "chicken": "chickens"}

## The most problems a request can list (thought_request.schema.json).
const MAX_PROBLEMS := 4

## How many techs a scholar can choose from, and how often it's about them. Placeholders.
const MOST_TO_LEARN := 4
const SHARE_LEARNING := 0.5

## How often an idea is about no problem, but about something nice. A placeholder.
const SHARE_NICER := 0.33
const COLD := "cold"
const FAR := "far_store"

## The news has the first idea about each tech, and after that one in so many days (#439).
const DAYS_BETWEEN := 5

var _thoughts: Thoughts
var _book := IdeaBook.new()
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
	world.study_worked.connect(_on_study_worked)


func _on_idea_due(world: World, villager: Villager) -> void:
	# With a full board, too: one should see what they do, and they learn meanwhile (#733).
	if world.studies.is_on and Shelter.of(world) == null and not world.studies.has_one(villager):
		world.studies.begin(villager, _questions(world, villager), world)
	var is_study: bool = (
		world.studies.is_at(villager, Studies.THINK)
		and not world.studies.going[villager.id].get("asked", false)
	)
	var learn := [] if is_study else _to_learn(villager, world)
	if learn.is_empty() and world.requests.is_full() and not is_study:
		return  # there'd be no room for it, and a thought is worth something
	var problems := _problems(villager, not learn.is_empty(), world)
	if world.studies.is_on and learn.is_empty():
		problems = _question_of(villager, world)
		if problems.is_empty():
			world.techs.add_scholar_points(world)  # they watch, and learn from it
			return
	var about := {
		"problems": problems.map(func(one: Dictionary) -> String: return one["line"]),
		"known": _known(world),
	}
	var steps := []
	if learn.is_empty():
		steps = _builds_on(world)
		about["builds_on"] = steps
		var kind: String = problems[0]["kind"]
		var there := steps.map(func(step: Dictionary) -> String: return step["id"])
		var examples := _book.examples(kind, there, villager, world)
		if not examples.is_empty():
			about["examples"] = examples
		var fails: Array = world.studies.going.get(villager.id, {}).get("fails", [])
		if not fails.is_empty():
			about["tried"] = fails.duplicate()
	else:
		about["learn"] = learn
	var extra := {"idea": about, "depth": "deep"}
	var on_answer := _on_answer.bind(villager.id, steps)
	_thoughts.ask(world, villager, {"kind": "idea"}, MENU, on_answer, [], extra)


## What it should help with. An idea is about one problem, or one time in three about a wish: then
## it's something that makes life nicer (#710). With all of them in front of it the model took the
## same one again and again. Someone who thinks about learning sees them all. As {line, kind}.
func _problems(villager: Villager, is_learning: bool, world: World) -> Array:
	var firewood: String = world.cold.needs_line(world)
	var problems := [] if firewood.is_empty() else [{"line": firewood, "kind": COLD}]
	var lines := [firewood]
	for need: Dictionary in VillageNeeds.find(_building_ids, world):
		if need["line"] not in lines and not _is_cared_for(need, world):
			lines.append(need["line"])
			var near := need["near"] as Place
			var is_there: bool = near != null and need["kind"] == FAR and not near.get("wild")
			var where: String = near.id if is_there else ""
			problems.append({"line": need["line"], "kind": need["kind"], "where": where})
	if is_learning:
		return problems.slice(0, MAX_PROBLEMS)
	var luck: float = world.ageing.roll(villager.id, "problem %d" % world.tick, world)
	if luck < SHARE_NICER or problems.is_empty():
		var wishes: Array = IdeaBook.NICE.keys()
		var pick := Ageing.roll(villager.id, "wish %d" % world.tick, world)
		var wish: String = wishes[int(pick * wishes.size()) % wishes.size()]
		return [{"line": IdeaBook.NICE[wish], "kind": wish}]
	luck = (luck - SHARE_NICER) / (1.0 - SHARE_NICER)
	return [problems[int(luck * problems.size()) % problems.size()]]


## With the question that they've thought about for days (#733), as in _problems(). [] while they
## only watch.
func _question_of(villager: Villager, world: World) -> Array:
	var studies := world.studies
	if studies.is_at(villager, Studies.THINK):
		var study: Dictionary = studies.going[villager.id]
		if study.get("asked", false):
			return []
		study["asked"] = true
		return [{"line": study["line"], "kind": study["kind"]}]
	return []


## All that they could begin with, as {line, kind, where, share}.
func _questions(world: World, villager: Villager) -> Array:
	var questions := []
	var problems := _problems(villager, true, world)
	for one: Dictionary in problems:
		questions.append(one.merged({"share": (1.0 - SHARE_NICER) / problems.size()}))
	for wish: String in IdeaBook.NICE:
		var share := (SHARE_NICER if not problems.is_empty() else 1.0) / IdeaBook.NICE.size()
		questions.append({"line": IdeaBook.NICE[wish], "kind": wish, "share": share})
	for one: Dictionary in questions:
		if one.get("where", "").is_empty():
			one["where"] = Studies.where_for(one["kind"], villager, world)
	return questions


## Whether a request on the board, being made or not, is about the same building or skill, or they
## put it up already.
static func _is_cared_for(need: Dictionary, world: World) -> bool:
	var coming: Array = world.self_build.wanted.duplicate()
	for site: Place in Construction.sites(world):
		coming.append(site.building)
	var techs := []
	for request: Dictionary in world.requests.board:
		if request["kind"] == "building":
			coming.append(request["building"])
		elif request["kind"] == "idea":
			coming.append(IdeaWords.building_for(request["title"], request["reason"]))
			techs.append(IdeaWords.tech_for(request["title"], request["reason"]))
	if need["building"] in coming:
		return true
	for building: String in coming:
		if not building.is_empty():
			techs.append_array(Construction.kind(building)["place"].get("teaches", {}).keys())
	return techs.any(
		func(id: String) -> bool:
			return (
				not id.is_empty() and need["kind"] in Techs.tech(id)["learned_by"].get("needs", [])
			)
	)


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
	var animals := _animals(world).map(
		func(one: Dictionary) -> String: return "%d %s" % [one["count"], one["label"]]
	)
	return (
		_list("animals", animals if not animals.is_empty() else ["none"])
		+ _list("buildings and places", buildings)
		+ _list("items", _item_names)
		+ _list("on the board", asked)
	)


## What the village has to go on from: every idea is the next step from one of them (0066).
## Buildings that stand and places first, then what they know, their animals and their goods.
static func _builds_on(world: World) -> Array:
	var found := {}
	for place: Place in world.entities_of("place"):
		if not place.is_built() or place.id == Shelter.LANDING:
			continue
		var id: String = place.id if place.building.is_empty() else place.building
		var label: String = place.name_in_text()
		if not place.building.is_empty():
			label = Construction.kind(place.building)["label"]
		found.get_or_add(id, label.to_lower())
	for id: String in world.techs.known:
		found.get_or_add(id, Techs.tech(id)["label"].to_lower())
	for one: Dictionary in _animals(world):
		found.get_or_add(one["id"], one["label"])
	var stock: Dictionary = world.stores.totals(world)
	for item: String in stock:
		if stock[item] > 0:
			found.get_or_add(item, Items.plural(item))
	var steps := []
	for id: String in found:
		steps.append({"id": id, "label": found[id]})
	return steps.slice(0, MOST_STEPS)


## Which animals the village has, as {id, label, count}.
static func _animals(world: World) -> Array:
	var found := []
	for id: String in ANIMALS:
		var count := 0
		for pen: Place in world.animals.pens(world):
			count += int(pen.herd.get(id, 0))
		if count > 0:
			found.append({"id": id, "label": ANIMALS[id], "count": count})
	return found


## "items: wood, stone", on as many lines as it takes.
static func _list(what: String, names: Array) -> Array:
	var lines := []
	for name: String in names:
		if lines.is_empty() or lines[-1].length() + name.length() + 2 > MAX_LINE:
			lines.append("%s: %s" % [what, name])
		else:
			lines[-1] += ", %s" % name
	return lines


func _on_answer(world: World, body: Dictionary, villager_id: String, steps: Array) -> void:
	var villager := world.entities.get(villager_id) as Villager
	if villager == null or body["status"] != "ok":
		return
	var is_study: bool = world.studies.is_at(villager, Studies.THINK) and not steps.is_empty()
	if body.get("idea") == null:
		if is_study:
			world.studies.done(villager)
		world.techs.add_scholar_points(world)
		return
	var idea: Dictionary = body["idea"]
	if "tech" in idea:
		if idea["tech"] in world.techs.learnable():  # and not learned since they were asked
			_think_ahead(villager, idea["tech"], idea["title"], world)
		return
	var step := steps.filter(
		func(one: Dictionary) -> bool: return one["id"] == idea.get("builds_on", "")
	)
	if step.is_empty():
		return  # out of thin air
	if is_study:
		world.studies.thought_of(villager, idea, step, world)
		return
	_use(villager, idea, step, world)


## It worked and the others have seen it, so now it's worth something. They say that they tried it.
func _on_study_worked(world: World, villager: Villager, study: Dictionary) -> void:
	var idea: Dictionary = study["idea"].duplicate()
	var tries: int = study["tried"]
	var said := " I tried it with %s, and it works." % study["with"]
	if tries > 0:
		said = " It took me %d tries, but it works." % (tries + 1)
	idea["reason"] = idea["reason"].left(MAX_LINE - said.length()) + said
	study["waits"] = not _use(villager, idea, study["steps"], world)


## It helps with something they can learn or build, or else it goes on the board. Returns false, and
## does nothing, if it needs room there and there's none.
func _use(villager: Villager, idea: Dictionary, step: Array, world: World) -> bool:
	var building := IdeaWords.building_for(idea["title"], idea["reason"])
	if not building.is_empty() and _has_or_can(building, villager, idea, world):
		return true
	var id := IdeaWords.tech_for(idea["title"], idea["reason"])
	if not building.is_empty():  # one they can't put up yet: it's about what they'd have to learn
		id = _missing_for(building, world)
	if world.techs.takes_idea(id, world):
		_think_ahead(villager, id, idea["title"], world)
		return true
	if world.studies.is_on and world.requests.is_full():
		return false
	world.techs.add_scholar_points(world)
	var grows_out_of: String = step[0]["label"]
	if not world.requests.post_idea(villager, idea["title"], idea["reason"], world, grows_out_of):
		print("idea: %s can't post %s" % [villager.id, idea["title"]])
	return true


## An idea for a building that the game has. Whether that settles it: they have one already, or they
## can put one up. Then it's their next, or if it's too big for them, they ask their god for it.
func _has_or_can(building: String, villager: Villager, idea: Dictionary, world: World) -> bool:
	if world.self_build.has_one(building, world):
		world.techs.add_scholar_points(world)
		return true
	if building not in Construction.known(world):
		return false
	world.techs.add_scholar_points(world)
	if world.self_build.is_theirs(building, world):
		world.self_build.want(building, world)
	else:
		var asked := {"building": building, "near": null, "reason": idea["reason"]}
		world.requests.ask_for(villager, asked, world)
	return true


static func _missing_for(building: String, world: World) -> String:
	for id: String in Construction.kind(building)["requires_tech"]:
		if not world.techs.knows(id):
			return id
	return ""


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
