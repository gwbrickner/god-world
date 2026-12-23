extends RefCounted
## The request board (decision 0036): what villagers ask their god for, until he answers.
## A `building` comes from a morning plan (decisions 0031 and 0033), so it costs no
## thought of its own. An `idea` is something new that the game doesn't have.
##
## `help` is for someone sick (`about`), who needs food or care (`what`). It goes when
## they're better or dead.
##
## A request is a Dictionary, and that's also how it's saved: `id`, `kind`, `title`,
## `reason`, `askers` (who asked first, then who backed it, each `villager_id` and
## `name`), `status` ("open" or "being_made") and the `day` it was made. A building also
## has `building`, `near` (a place id, or null), and how many there were of it (`count`).

const Construction := preload("res://construction.gd")
const Families := preload("res://families.gd")
const IdeaWords := preload("res://idea_words.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Punishments := preload("res://punishments.gd")
const Villager := preload("res://villager.gd")
const VillageNeeds := preload("res://village_needs.gd")

const BUILDING := "building"
const IDEA := "idea"
const HELP := "help"

## What a `help` request can be about.
const FOOD := "food"
const CARE := "care"

## What a couple without a home asks for.
## They put these up themselves when it's time, or not at all.
const NOT_ASKED_FOR := ["monument", "pen", "dug_well"]

const HOUSE := "house"

const OPEN := "open"
const BEING_MADE := "being_made"

const MINUTES_PER_HOUR := 60

## The most open requests that a morning plan can list.
const MAX_LISTED := 8

## For the GitHub issue about an idea, until the game has villages with names and eras.
const VILLAGE := "the first village"

## How many there have ever been. Ids come from it, so an answer can't be about a later one.
var made := 0

## All of them, oldest first.
var board: Array[Dictionary] = []

## After how many days a building nobody answered is taken down.
var expire_days := 0

var _max_open := 0
var _offers_per_day := 0


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_max_open = int(config["proposals"]["max_open"])
	expire_days = int(config["proposals"]["expire_days"])
	_offers_per_day = int(config["proposals"]["offers_per_day"])


## Once a game hour: closes the buildings that nobody answered in time, or that don't
## make sense anymore. Ideas stay until they're answered.
func step(world: RefCounted) -> void:
	if world.tick % MINUTES_PER_HOUR != 0:
		return
	for request: Dictionary in _open(BUILDING):
		if _is_over(request, world):
			board.erase(request)


## What a villager can ask for or back in this morning's plan, as in a thought_request.
## {} if it isn't their turn, or if there's nothing to ask for or back (decisions 0033
## and 0036).
func offer(villager: Villager, world: RefCounted) -> Dictionary:
	if not _has_turn(villager, world) or Punishments.is_withheld(villager, world):
		return {}
	var menu := Construction.menu_entry({"id": Construction.BUILD, "hint": ""}, world)
	var offered := {"buildings": _buildings_for(villager, menu, world), "near": menu["near"]}
	var ids: Array = offered["buildings"].map(
		func(target: Dictionary) -> String: return target["id"]
	)
	var needs := VillageNeeds.lines(ids, world)
	if needs.is_empty():
		offered["buildings"] = []  # the village lacks nothing that they could ask for
	else:
		offered["village_needs"] = needs
	var others := _open().filter(
		func(request: Dictionary) -> bool: return not _is_asker(villager, request)
	)
	if not others.is_empty():
		offered["open"] = others.slice(0, MAX_LISTED).map(_describe_to_villager)
	return {} if needs.is_empty() and others.is_empty() else offered


## The adults take turns by the day, so nothing about it needs saving.
func _has_turn(villager: Villager, world: RefCounted) -> bool:
	var adults: Array = world.entities_of("villager").filter(world.routine.work.is_worker)
	var turn := adults.find(villager)
	if turn == -1:
		return false
	var first: int = world.calendar.days_elapsed(world.tick) * _offers_per_day
	return posmod(turn - first, adults.size()) < _offers_per_day + world.favor.more_offers()


## The buildings from the build menu that a villager can ask for. Not the ones they can put up
## themselves (self_build.gd), that are going up or were asked for already. None while the
## board is full or while they wait for an answer about another building.
func _buildings_for(villager: Villager, menu: Dictionary, world: RefCounted) -> Array:
	var asked := _open(BUILDING)
	var is_waiting := asked.any(
		func(request: Dictionary) -> bool: return request["askers"][0]["villager_id"] == villager.id
	)
	if is_waiting or is_full():
		return []
	var taken := asked.map(func(request: Dictionary) -> String: return request["building"])
	for site: Place in Construction.sites(world):
		taken.append(site.building)
	return menu["targets"].filter(
		func(target: Dictionary) -> bool:
			var id: String = target["id"]
			return (
				id not in taken
				and id not in NOT_ASKED_FOR
				and not world.self_build.is_theirs(id, world)
			)
	)


static func _describe_to_villager(request: Dictionary) -> Dictionary:
	return {"id": request["id"], "title": request["title"], "backers": request["askers"].size()}


## Posts the building from a plan. Returns whether it's still one they can ask for.
func ask_for(villager: Villager, asked: Dictionary, world: RefCounted) -> bool:
	var building: String = asked["building"]
	var menu := Construction.menu_entry({"id": Construction.BUILD, "hint": ""}, world)
	var is_offered := _buildings_for(villager, menu, world).any(
		func(target: Dictionary) -> bool: return target["id"] == building
	)
	if not is_offered or not _has_room(building, asked["near"], world):
		return false
	var about := {"building": building, "near": asked["near"], "count": _count(building, world)}
	_post(villager, BUILDING, title_of(building), asked["reason"], world, about)
	return true


## For a couple with no room to live together. If someone asked for a house already, they back
## that. Nothing happens if the village can build one itself, while one is going up, or when
## the board is full.
func ask_for_house(a: Villager, b: Villager, world: RefCounted) -> void:
	if world.self_build.is_theirs(HOUSE, world):
		return
	for request: Dictionary in _open(BUILDING):
		if request["building"] == HOUSE:
			back(a, request["id"])
			back(b, request["id"])
			return
	var is_coming := Construction.sites(world).any(
		func(site: Place) -> bool: return site.building == HOUSE
	)
	if is_coming or is_full() or not _has_room(HOUSE, null, world):
		return
	var reason := "%s and %s are married, and no house has room for them both." % [a.name, b.name]
	var about := {"building": HOUSE, "near": null, "count": _count(HOUSE, world)}
	_post(a, BUILDING, title_of(HOUSE), reason, world, about)
	back(b, board[-1]["id"])


## Whether there's no room for another request.
func is_full() -> bool:
	return _open().size() >= _max_open


## Posts something new. Returns false if the board is full, or has one with that title.
## `grows_out_of` is the label of what it's the next step from (#710).
func post_idea(
	villager: Villager, title: String, reason: String, world: RefCounted, grows_out_of := ""
) -> bool:
	if Punishments.is_withheld(villager, world):
		return false
	for request: Dictionary in board:
		if request["title"].to_lower() == title.to_lower() or _is_same_idea(request, title, reason):
			back(villager, request["id"])
			return false
	if is_full():
		return false
	var about := {} if grows_out_of.is_empty() else {"builds_on": grows_out_of}
	_post(villager, IDEA, title, reason, world, about)
	return true


## The same under another name: about the same building or tech, or with nearly the same words.
static func _is_same_idea(request: Dictionary, title: String, reason: String) -> bool:
	if request["kind"] != IDEA:
		return false
	var about := IdeaWords.building_for(title, reason) + IdeaWords.tech_for(title, reason)
	var other := IdeaWords.building_for(request["title"], request["reason"])
	other += IdeaWords.tech_for(request["title"], request["reason"])
	if not about.is_empty() and about == other:
		return true
	return IdeaWords.is_same(title, request["title"])


## Asks for `what` someone who's sick needs, also when the board is full. The starving ask
## themselves, and for care it's the family, if there is any.
func ask_for_help(villager: Villager, what: String, world: RefCounted) -> void:
	var asker := villager
	var title := "Food for %s" % villager.name
	var reason := "%s hasn't eaten for days and is sick from hunger." % villager.name
	if what == CARE:
		title = "Care for %s" % villager.name
		reason = (
			"%s is old and very ill. With someone at their side they might live." % villager.name
		)
		var family := Families.adults_of(villager, world)
		asker = villager if family.is_empty() else family[0]
	_post(asker, HELP, title, reason, world, {"about": villager.id, "what": what})


## The ids of those who asked for something with one of these words in it, and wait for an answer.
func askers_about(words: Array) -> Array:
	var ids := []
	for request: Dictionary in _open():
		var text: String = ("%s %s" % [request["title"], request["reason"]]).to_lower()
		if words.any(func(word: String) -> bool: return word in text):
			for asker: Dictionary in request["askers"]:
				ids.append(asker["villager_id"])
	return ids


func close_help(villager_id: String, what: String) -> void:
	for request: Dictionary in _open(HELP):
		if request["about"] == villager_id and request["what"] == what:
			board.erase(request)


## Someone died: what they asked for goes, and others' requests have one backer less. What
## the god is already making stays.
func forget(villager_id: String) -> void:
	for request: Dictionary in _open():
		request["askers"] = request["askers"].filter(
			func(asker: Dictionary) -> bool: return asker["villager_id"] != villager_id
		)
		if request["askers"].is_empty():
			board.erase(request)


## Adds a villager to those who want an open request. Returns false if it isn't open
## anymore, or if they asked for it already.
func back(villager: Villager, id: String) -> bool:
	var request := _find(id)
	if request.is_empty() or _is_asker(villager, request):
		return false
	request["askers"].append(_asker(villager.id, villager.name))
	return true


## The god's answer: "yes", "no" or "build_it". Yes to a building makes a site, and hands
## out the day's jobs again so that it gets builders. Does nothing for a request that's
## answered by now, or an answer that isn't possible.
func answer(id: String, reply: String, world: RefCounted) -> void:
	var request := _find(id)
	if request.is_empty():
		return
	match reply:
		"yes":
			if not _can_grant(request, world):
				return
			board.erase(request)
			var site := Construction.find_site(
				request["building"], _place(request["near"], world), world
			)
			var granted := Construction.begin(request["building"], site, world)
			granted.project["askers"] = request["askers"].duplicate(true)
			world.routine.work.hand_out_again(world)
		"no":
			board.erase(request)
		"build_it":
			if request["kind"] != IDEA:
				return
			request["status"] = BEING_MADE
		_:
			return
	world.request_answered.emit(world, request, reply)


## Takes down the requests of this world that the game now has what they asked for, and
## tells whoever listens. A building among it is what they put up next. `fulfilments` are the
## files in content/fulfilments/, for any world. Returns whether there were any.
func close_made(fulfilments: Array, world: RefCounted) -> bool:
	var is_any := false
	for fulfilment: Dictionary in fulfilments:
		if fulfilment["world"] != world.world_id:
			continue
		for request: Dictionary in board.duplicate():
			if request["id"] == fulfilment["request"] and request["status"] == BEING_MADE:
				board.erase(request)
				world.request_made.emit(world, request, fulfilment["line"])
				world.self_build.want(fulfilment["made"][0], world)
				is_any = true
	return is_any


## The whole board, as in a snapshot.
func describe(world: RefCounted) -> Array:
	return board.map(_describe.bind(world))


func save_rows() -> Array:
	return board.duplicate(true)


## `made_before` is how many there had ever been.
func load_rows(rows: Array, made_before: int) -> void:
	made = made_before
	board.clear()
	for row: Dictionary in rows:
		var request := row.duplicate(true)
		for field: String in ["day", "count"]:  # JSON has no integers
			if field in request:
				request[field] = int(request[field])
		board.append(request)


## The board for a save from before there was one (v4 and older), when a building that a
## villager asked for was part of that villager.
static func from_proposals(entities: Array) -> Array:
	var rows := []
	for entity: Dictionary in entities:
		var proposal: Dictionary = entity["state"].get("proposal", {})
		if proposal.is_empty():
			continue
		var row := {
			"id": _id_of(rows.size() + 1),
			"kind": BUILDING,
			"title": title_of(proposal["building"]),
			"askers": [_asker(entity["id"], entity["state"]["name"])],
			"status": OPEN,
		}
		row.merge(proposal)
		rows.append(row)
	return rows


## For example "A drying rack".
static func title_of(building: String) -> String:
	var label: String = Construction.kind(building)["label"]
	return "%s %s" % ["An" if label[0] in "aeiou" else "A", label]


static func _id_of(number: int) -> String:
	return "request-%d" % number


static func _asker(villager_id: String, name: String) -> Dictionary:
	return {"villager_id": villager_id, "name": name}


static func _is_asker(villager: Villager, request: Dictionary) -> bool:
	return request["askers"].any(
		func(asker: Dictionary) -> bool: return asker["villager_id"] == villager.id
	)


func _post(
	villager: Villager,
	kind: String,
	title: String,
	reason: String,
	world: RefCounted,
	about := {},
) -> void:
	made += 1
	var request := {
		"id": _id_of(made),
		"kind": kind,
		"title": title,
		"reason": reason,
		"askers": [_asker(villager.id, villager.name)],
		"status": OPEN,
		"day": world.calendar.days_elapsed(world.tick),
	}
	request.merge(about)
	board.append(request)


## The ones waiting for an answer, of one kind or of all.
func _open(kind := "") -> Array[Dictionary]:
	return board.filter(
		func(request: Dictionary) -> bool:
			return request["status"] == OPEN and (kind.is_empty() or request["kind"] == kind)
	)


## An open request, or {}.
func _find(id: String) -> Dictionary:
	for request in _open():
		if request["id"] == id:
			return request
	return {}


func _describe(request: Dictionary, world: RefCounted) -> Dictionary:
	var about := {"can_grant": _can_grant(request, world)}
	for field: String in ["id", "kind", "title", "reason", "askers", "status"]:
		about[field] = request[field]
	if request["kind"] == BUILDING:
		about.merge(_describe_building(request, world))
	elif request["kind"] == IDEA:
		about["issue_text"] = _issue_text(request, world)
		if "builds_on" in request:
			about["builds_on"] = request["builds_on"]
	return about


static func _describe_building(request: Dictionary, world: RefCounted) -> Dictionary:
	var about := {
		"building": request["building"],
		"near": request["near"],
		"detail": Construction.detail(request["building"], world),
	}
	var near := _place(request["near"], world)
	if near != null:
		about["near_label"] = near.label
	return about


## The body of the GitHub issue that asks for an idea to be made.
static func _issue_text(request: Dictionary, world: RefCounted) -> String:
	var names: Array = request["askers"].map(
		func(asker: Dictionary) -> String: return asker["name"]
	)
	var first := world.entities.get(request["askers"][0]["villager_id"]) as Villager
	var who: String = names[0]
	if first != null and Jobs.exists(first.job):
		who += " (%s)" % Jobs.label(first.job)
	var lines := ["%s asked for: %s" % [who, request["title"]], "Why: %s" % request["reason"]]
	if names.size() > 1:
		lines.append("Backed by: %s" % ", ".join(names.slice(1)))
	if "builds_on" in request:
		lines.append("Grows out of: %s" % request["builds_on"])
	lines.append("Village: %s" % VILLAGE)
	lines.append("Era: %s" % world.eras.current)
	# Whoever makes it puts these in content/fulfilments/, see close_made().
	lines.append("request: %s/%s" % [world.world_id, request["id"]])
	return "\n\n".join(lines)


## Whether the god can say yes: the game has it, and there's still room and need for it.
func _can_grant(request: Dictionary, world: RefCounted) -> bool:
	return (
		request["kind"] == BUILDING and request["status"] == OPEN and not _is_over(request, world)
	)


func _is_over(request: Dictionary, world: RefCounted) -> bool:
	var building: String = request["building"]
	return (
		world.calendar.days_elapsed(world.tick) - request["day"] >= expire_days
		or _count(building, world) > request["count"]
		or not _has_room(building, request["near"], world)
	)


static func _has_room(building: String, near: Variant, world: RefCounted) -> bool:
	if not Construction.problem_with(building, near, world).is_empty():
		return false
	return Construction.find_site(building, _place(near, world), world) != Vector2.INF


static func _place(id: Variant, world: RefCounted) -> Place:
	return null if id == null else world.entities.get(id)


## How many there are of a building, finished or not.
static func _count(building: String, world: RefCounted) -> int:
	return (
		world
		. entities_of("place")
		. filter(func(place: Place) -> bool: return place.building == building)
		. size()
	)
