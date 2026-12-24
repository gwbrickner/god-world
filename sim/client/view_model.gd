extends RefCounted
## What the client knows about the world, built only from the sim's messages.
## Draws nothing, so tests can check it without a window.

## The contract's snap rule: villagers slide to a snapshot that's at most this
## many ticks after the last one. After a bigger jump, or time going backward,
## they're put in their new spots at once.
const MAX_SLIDE_TICKS := 2

## How long a slide takes: as long as the gap between the last two snapshots,
## within these limits.
const MIN_SLIDE_SECONDS := 0.05
const MAX_SLIDE_SECONDS := 15.0

## Snapshots after which a requested speed counts as answered, even if it isn't
## what the world runs at (someone else changed it, or it was over right away).
## The first one may have been on its way when the request was sent.
const MAX_REQUEST_SNAPSHOTS := 2

const LANDING := "landing"

## The sim calls messages like this that come out of a talk.
const FROM_CHAT := "chat-"

## A villager as a capsule standing on the ground, for clicks. Wider than what's
## drawn, so they're easy to hit from far away.
const CLICK_RADIUS := 0.9
const HEIGHT := 1.7

## A game minute in seconds until it's been measured, and never longer than the second.
const MINUTE := 5.0
const LONGEST_MINUTE := 20.0
const GRAVE_HEIGHT := 0.9

## In the sim's own words (content/config/world.json).
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]

const Hills := preload("res://client/hills.gd")
const Worn := preload("res://client/worn.gd")
const Wilds := preload("res://client/wilds.gd")

## Their word for whoever takes animals home that got out.
const LEAD := "lead_animal"


class Villager:
	extends RefCounted
	var name := ""
	var family := ""
	var activity := ""
	var needs := {}
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var place := ""  # where they are, or "" on the way
	var doing := ""  # one fixed word for a movement, or "" from an older sim
	var leads := false  # animals that got out, back to their pen
	var gesture := ""
	var carrying := ""  # an item id
	var has_cart := false  # what they carry is in it (#709)
	var trade := ""  # their job's id
	var health := ""  # what's wrong with them, or "" while they're well
	var punished := 0  # the highest step of the ladder used on them (#330)
	var beside := {}  # who matters most to them of those near: {id, how}, or {} (#532)
	var mourns := false
	var feels := ""  # `trust` or `fear` of the god, when it's a lot
	## Family ids, a patch for each generation that had the cloak they wear today. Empty without.
	var cloak: Array = []
	var is_inside := false
	var looks := {}  # as in world_static

	## Whether they were put where they are, and didn't walk there.
	var is_put := true

	## What the island view does with them: whether they're drawn, how far that is from where the
	## sim has them, with y for a floor above the ground, and whether they're taking steps of
	## their own, to their work or back from it.
	var is_drawn := true
	var aside := Vector3.ZERO
	var strays := false


var time_text := ""
var world_id := ""  # the same world has the same plants
var island_radius := 0.0
var places: Array = []  # as in world_static, without the landings
## Where a ship once lay. Nothing stands there and nobody can do anything with it, but the beach is
## still the same (#593).
var landings: Array = []
var powers: Array = []  # what the god can do, as in world_static. Older sims have none.
var blessed := {}  # ids of fields and building sites that are blessed right now -> true
var dreaming: Array = []  # who dreams what the god sent them right now
var has_omen := false
var is_festival := false
## As in a snapshot, or {} on any other day.
var lantern_boats := {}
var wedding := {}
## Somebody old who says goodbye tonight, from a quarter of an hour before.
var farewell := {}
var funeral := {}
var gifts: Array = []  # of his that still lie about, as in a snapshot
var visit := 0  # goes up with every welcome
var stores := {}  # place id -> item -> count, as in a snapshot
var resources := {}  # place id -> how many are left there, as in a snapshot
var is_tide_low := false  # the sea has gone out for some hours
var weather := {}  # as in a snapshot, or {} from an older sim
var minute_of_day := -1  # -1 from an older sim
var era := ""  # the id of the village's era, or "" from an older sim
var projects: Array = []  # buildings going up, as in a snapshot
var wilds := Wilds.new()  # what grows and lies on the island by itself (#727)
var fields := {}  # place id -> its state, like "ripe", or `stubble`
var animals: Array = []  # dogs and geese, as in a snapshot
var cats := {}  # place id of a store -> how many cats live there
var pens := {}  # place id -> its entry in a snapshot's `pens`
var homes := {}  # place id -> its entry in a snapshot's `houses`
var requests: Array = []  # what villagers ask for, as in a snapshot

## Ids of the requests this client answered.
var answered_requests: Array[String] = []

## Goes up when the places or the villagers' names change.
var static_version := 0

## Goes up with every snapshot.
var snapshot_version := 0

var tick := -1
var villagers: Dictionary[String, Villager] = {}

## Id of the villager the inspector shows, or "".
var selected := ""

## Their latest villager_detail, or {} until it arrives.
var details := {}

## As in the last message from the sim.
var speed := {"mode": "idle", "until_tick": null}

## The set_speed this client sent that no snapshot has confirmed yet, or {}.
var requested_speed := {}

## The talk with one villager, as in chat_state, or {} for none. When it's over it stays until he
## closes it.
var chat := {}
## Villager id -> why a talk with them couldn't begin.
var chat_refusal := {}
var can_chat := true  # an older sim can't
## Lines of his in this talk that he made an order himself, and the ids of those messages.
var ordered_lines: Array[Dictionary] = []
var chat_orders: Array[String] = []

## Command id -> its last command_status: the ones still open, and the ones that
## went wrong until they're dismissed.
var commands: Dictionary[String, Dictionary] = {}

## Ids of the plans this client confirmed or cancelled.
var answered_commands: Array[String] = []

## Everyone who ever lived here, by id, as in the `families` message, and how often it came.
var people := {}
var people_version := 0
## Family id -> its number for good, also when it has died out. {} from an older sim.
var family_numbers := {}

var hills := Hills.new()
var worn := Worn.new()
var graves: Array = []  # as in the `graves` message
var happenings: Array = []  # what has happened since the app connected, oldest first
var history: Array = []  # what the village keeps for good, oldest first
## Whether all of it is there. A long history comes in parts.
var is_history_whole := false
var news: Array = []  # the daily news of the last days, oldest first
var today: Array = []  # what happened since midnight, oldest first
var village_says: Array = []  # how the village sees its god right now, in plain words

## What happened while this viewer was away, until it's closed. "" without any.
var recap := ""

var _never_planted := {}  # fields that stood empty while others grew -> true
var _date := {}  # the last snapshot, for its season, day and year
var _request_snapshots := 0
var _who := {}  # villager id -> their entry in world_static
var _slide_ticks := 1
var _minutes_per_second := 0.0
var _minutes_measured := 0.0
var _seconds_measured := 0.0
var _slide_seconds := MIN_SLIDE_SECONDS
var _since_snapshot := 0.0


func advance(real_seconds: float) -> void:
	_since_snapshot += real_seconds


func apply(type: String, body: Dictionary, message_tick: int) -> void:
	match type:
		"welcome":
			world_id = body.get("world_id", "")
			time_text = body["time_text"]
			speed = body["speed"]
			requested_speed = {}
			commands.clear()  # the sim sends the open ones again
			answered_commands.clear()
			answered_requests.clear()
			chat = {}  # and the talk, if one is going on
			chat_refusal = {}
			visit += 1
			gifts = []
			tick = -1  # the first snapshot places everyone without sliding
			people = {}  # an older server sends none of these
			family_numbers = {}
			people_version += 1
			hills.clear()
			wilds.clear()
			worn.clear()
			graves = []
			happenings = []
			history = []
			is_history_whole = false
			news = []
			recap = ""
		"world_static":
			_apply_static(body)
		"snapshot":
			_apply_snapshot(body, message_tick)
		"villager_detail":
			_apply_detail(body)
		"chat_state":
			_apply_chat(body)
		"command_status":
			_apply_command_status(body)
		"families":
			people = {}
			for person: Dictionary in body["people"]:
				people[person["id"]] = person
			family_numbers = body.get("numbers", {})
			people_version += 1
		"wilds":
			wilds.apply(body)
		"ground":
			hills.apply(body, island_radius, _minute_seconds())
			worn.apply(body)
		"graves":
			graves = body["graves"]
		"history":
			# Older parts of a long one come after the newest.
			var older: bool = body.get("older", false)
			history = body["entries"] + history if older else history + body["entries"]
			if older or history.size() == body["entries"].size():
				is_history_whole = not body.get("more", false)
		"happenings":
			happenings.append_array(body["happenings"])
		"news":
			news.append_array(body["entries"])
			today = body.get("today", [])
		"recap":
			recap = body["text"]


## Where to draw a villager now, in meters from the island center (x, z).
func position_of(id: String) -> Vector2:
	var villager := villagers[id]
	return villager.from.lerp(villager.to, minf(_since_snapshot / _slide_seconds, 1.0))


## How long until everybody is where the last snapshot has them, in seconds.
func seconds_left() -> float:
	return maxf(_slide_seconds - _since_snapshot, 0.0)


func seconds_per_tick() -> float:
	return _slide_seconds / _slide_ticks


## Where a villager's feet are drawn.
func drawn_at(id: String) -> Vector3:
	var aside := villagers[id].aside
	var at := position_of(id) + Vector2(aside.x, aside.z)
	return on_ground(at) + Vector3.UP * aside.y


## The same spot in the 3D world, on top of the hills.
func on_ground(spot: Vector2) -> Vector3:
	return Vector3(spot.x, hills.height_at(spot.x, spot.y), spot.y)


## The time of day in hours, or noon if nobody knows. From an older sim it's the end of
## `time_text`, "…, 21:30".
func hour() -> float:
	if minute_of_day >= 0:
		return minute_of_day / 60.0
	var clock := time_text.right(5).split(":")
	return 12.0 if clock.size() < 2 else clock[0].to_int() + clock[1].to_int() / 60.0


## The season, its day from 1 on, and whether it's the very first one of the world. No message
## has them as numbers, so they come from `time_text`, "summer day 3, year 1, 21:30".
func date() -> Dictionary:
	var found := {"season": SEASONS[1], "day": 5, "is_first": false}
	if _date.get("season", "") in SEASONS:
		var is_first: bool = _date["season"] == SEASONS[0] and _date.get("year", 0) == 1
		return {
			"season": _date["season"], "day": int(_date.get("season_day", 5)), "is_first": is_first
		}
	var words := time_text.replace(",", "").split(" ")
	if words.size() < 5 or words[0] not in SEASONS:
		return found
	found["season"] = words[0]
	found["day"] = words[2].to_int()
	found["is_first"] = words[0] == SEASONS[0] and words[4].to_int() == 1
	return found


## How fast the world runs right now.
func minutes_per_second() -> float:
	return _minutes_per_second


## Whether days fly by. What goes by real seconds is left out then.
func is_fast() -> bool:
	return speed.get("mode", "normal") not in ["normal", "idle"]


## How long a game minute takes, in seconds: a hill that grows gets where the last message has
## it just when the next one comes. 0 when everything goes at once.
func _minute_seconds() -> float:
	if is_fast() or tick < 0:
		return 0.0
	if _minutes_per_second <= 0.0:
		return MINUTE
	return clampf(1.0 / _minutes_per_second, 0.0, LONGEST_MINUTE)


func request_speed(body: Dictionary) -> void:
	requested_speed = body
	_request_snapshots = 0


## The command to show: a plan waiting for an answer first, then what went wrong,
## then what's being thought about. The oldest of each. "" if there are none.
## Those from a talk are only shown there, with `in_chat`, while it's on the card.
func shown_command(in_chat := false) -> String:
	for statuses: Array in [["planned"], ["failed", "carried_out"], ["thinking"]]:
		for id in commands:
			if commands[id]["status"] in statuses and _is_from_chat(commands[id]) == in_chat:
				return id
	return ""


## Forgets the commands that are over.
func dismiss_finished_commands() -> void:
	for id: String in commands.keys():
		if commands[id]["status"] in ["failed", "carried_out"]:
			commands.erase(id)


## Who a command goes to: the selected villager, or everyone.
func command_scope() -> Dictionary:
	return {"villagers": [selected]} if selected in villagers else {"all": true}


func addressee() -> String:
	return villagers[selected].name if selected in villagers else "everyone"


## Someone who died has a card too.
func is_dead(id: String) -> bool:
	return "died" in people.get(id, {})


func select(id: String) -> void:
	selected = id
	details = {}


## The villager a line from the camera hits first, or "".
func villager_on_line(from: Vector3, direction: Vector3, length := 1000.0) -> String:
	var hit := ""
	var hit_distance := INF
	for id in villagers:
		if not villagers[id].is_drawn:
			continue
		var feet := drawn_at(id)
		var points := Geometry3D.get_closest_points_between_segments(
			from, from + direction * length, feet, feet + Vector3.UP * HEIGHT
		)
		var distance := from.distance_to(points[0])
		if points[0].distance_to(points[1]) <= CLICK_RADIUS and distance < hit_distance:
			hit = id
			hit_distance = distance
	return hit


## The grave a line from the camera hits first, or {}.
func grave_on_line(from: Vector3, direction: Vector3, length := 1000.0) -> Dictionary:
	var hit := {}
	var hit_distance := INF
	for grave: Dictionary in graves:
		var foot := on_ground(Vector2(grave["x"], grave["z"]))
		var points := Geometry3D.get_closest_points_between_segments(
			from, from + direction * length, foot, foot + Vector3.UP * GRAVE_HEIGHT
		)
		var distance := from.distance_to(points[0])
		if points[0].distance_to(points[1]) <= CLICK_RADIUS and distance < hit_distance:
			hit = grave
			hit_distance = distance
	return hit


## Only whoever asked hears that a talk couldn't begin, and another may be going on.
func _apply_chat(body: Dictionary) -> void:
	if body["villager_id"].is_empty():
		return  # about a talk that's over
	var partner: String = "" if "ended" in chat else chat.get("villager_id", "")
	if "ended" in body and body["lines"].is_empty() and body["villager_id"] != partner:
		chat_refusal = {body["villager_id"]: body["ended"]}
		return
	if body["villager_id"] != partner:
		ordered_lines.clear()
	chat = body
	chat_refusal = {}


## Whether a command came out of the talk that's on the card. The sim calls those that a villager
## noticed "chat-…".
func _is_from_chat(command: Dictionary) -> bool:
	if selected.is_empty() or chat.get("villager_id", "") != selected:
		return false
	return command["re"].begins_with(FROM_CHAT) or command["re"] in chat_orders


func _apply_command_status(body: Dictionary) -> void:
	var id: String = body["command_id"]
	var is_over: bool = body["status"] in ["carried_out", "cancelled"]
	# Carried out with a detail means that there's something to tell about it.
	if is_over and "detail" not in body:
		commands.erase(id)
	else:
		commands[id] = body
	if body["status"] != "planned":
		answered_commands.erase(id)


func _apply_static(body: Dictionary) -> void:
	island_radius = body["island_radius"]
	var is_landing := func(place: Dictionary) -> bool: return place.get("looks_like", "") == LANDING
	landings = body["places"].filter(is_landing)
	places = body["places"].filter(func(place: Dictionary) -> bool: return place not in landings)
	powers = body.get("powers", [])
	era = body.get("era", {}).get("id", "")
	_who.clear()
	for entry: Dictionary in body["villagers"]:
		_who[entry["id"]] = entry
	for id in villagers:
		_introduce(id)
	static_version += 1


func _apply_snapshot(body: Dictionary, message_tick: int) -> void:
	var slides := tick >= 0 and message_tick > tick and message_tick - tick <= MAX_SLIDE_TICKS
	var present := {}
	var has_sheep_out: bool = body.get("pens", []).any(
		func(pen: Dictionary) -> bool: return pen.get("loose", {}).get("sheep", 0) > 0
	)
	for entry: Dictionary in body["villagers"]:
		var id: String = entry["id"]
		present[id] = true
		var to := Vector2(entry["x"], entry["z"])
		var is_new := id not in villagers
		if is_new:
			villagers[id] = Villager.new()
			_introduce(id)
		var villager := villagers[id]
		# Slide on from where they're drawn, so an early snapshot can't jerk them.
		villager.from = position_of(id) if slides and not is_new else to
		villager.to = to
		villager.is_put = not slides or is_new
		villager.activity = entry["activity"]
		villager.place = _word(entry, "place")
		villager.doing = _word(entry, "doing")
		villager.leads = villager.doing == LEAD
		if villager.leads and not has_sheep_out:
			villager.doing = "walk"  # nobody leads a hen
		villager.gesture = _word(entry, "gesture")
		villager.carrying = _word(entry, "carrying")
		villager.has_cart = entry.get("cart", false)
		villager.trade = _word(entry, "trade")
		villager.health = _word(entry, "health")
		villager.punished = int(entry.get("punished", 0))
		villager.is_inside = entry.get("inside", false)
		villager.cloak = entry.get("cloak", {}).get("patches", [])
		villager.beside = entry.get("beside", {})
		villager.mourns = entry.get("mourns", false)
		villager.feels = _word(entry, "feels")
		villager.needs = entry["needs"]
	for id: String in villagers.keys():
		if id not in present:
			villagers.erase(id)
	stores = body.get("stores", {})
	resources = body.get("resources", {})
	projects = body.get("projects", [])
	gifts = body.get("gifts", [])
	dreaming = body.get("dreaming", [])
	has_omen = "omen" in body
	is_festival = "festival" in body
	lantern_boats = body.get("lantern_boats", {})
	wedding = body.get("wedding", {})
	farewell = body.get("farewell", {})
	funeral = body.get("funeral", {})
	blessed = {}
	for site: Dictionary in projects:
		if site.get("blessed", false):
			blessed[site["id"]] = true
	era = body.get("era", {}).get("id", era)
	_date = body
	fields = {}
	for field: Dictionary in body.get("fields", []):
		fields[field["place"]] = _look_of_field(field["place"], field["state"])
		if field.get("blessed", false):
			blessed[field["place"]] = true
	animals = body.get("animals", [])
	cats = body.get("cats", {})
	pens = {}
	for pen: Dictionary in body.get("pens", []):
		pens[pen["place"]] = pen
	homes = {}
	for home: Dictionary in body.get("houses", []):
		homes[home["place"]] = home
	snapshot_version += 1
	requests = body.get("requests", [])
	time_text = body["time_text"]
	weather = body.get("weather", {})
	is_tide_low = body.get("tide", "") == "low"
	village_says = body.get("village_says", [])
	minute_of_day = int(body.get("minute_of_day", -1))
	_apply_speed(body["speed"])
	# The first one after connecting says nothing about it.
	if tick >= 0:
		_measure_speed(message_tick - tick)
	_slide_ticks = message_tick - tick if slides else 1
	tick = message_tick
	_slide_seconds = clampf(_since_snapshot, MIN_SLIDE_SECONDS, MAX_SLIDE_SECONDS)
	_since_snapshot = 0.0


## Over a second or more: now and then two snapshots come at once, and that isn't fast.
func _measure_speed(minutes: int) -> void:
	_minutes_measured += maxi(minutes, 0)
	_seconds_measured += _since_snapshot
	if _seconds_measured >= 1.0:
		_minutes_per_second = _minutes_measured / _seconds_measured
		_minutes_measured = 0.0
		_seconds_measured = 0.0


func _apply_speed(new_speed: Dictionary) -> void:
	speed = new_speed
	if requested_speed.is_empty():
		return
	_request_snapshots += 1
	var is_confirmed: bool = (
		speed["mode"] == requested_speed["mode"]
		and (speed["until_tick"] != null) == ("until" in requested_speed)
	)
	if is_confirmed or _request_snapshots >= MAX_REQUEST_SNAPSHOTS:
		requested_speed = {}


func _apply_detail(body: Dictionary) -> void:
	if not body["found"]:
		if not is_dead(selected):
			select("")
	elif body["villager"]["id"] == selected:
		details = body["villager"]


func _introduce(id: String) -> void:
	var entry: Dictionary = _who.get(id, {})
	villagers[id].name = entry.get("name", id)
	villagers[id].family = entry.get("family", "")
	villagers[id].looks = entry.get("looks", {})


## A word that may be null or left out.
static func _word(entry: Dictionary, field: String) -> String:
	var word: Variant = entry.get(field)
	return word if word is String else ""


## What a field looks like. The sim only says that it's empty. In autumn that's after the harvest,
## and then there's stubble, unless it was seen empty in summer.
func _look_of_field(place: String, state: String) -> String:
	var season: String = date()["season"]
	if state != "empty":
		_never_planted.erase(place)
	elif season in ["spring", "summer"]:
		_never_planted[place] = true
	elif season == "autumn" and place not in _never_planted:
		return "stubble"
	return state
