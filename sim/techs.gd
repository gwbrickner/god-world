extends RefCounted
## The tech tree (decision 0045, #310). Villagers learn by doing: every villager-hour of work
## in a job that a tech lists under `learned_by.jobs`, or at an action under `actions`, adds a
## point to every tech they can learn now, the ones whose `requires` are all known. While one of
## a tech's `learned_by.needs` is among what the village lacks, its points count `need_factor`
## times. At `cost` points the tech is known for good. Only rules, never a thought.
##
## Known techs unlock buildings with `requires_tech`, and their `effects` change numbers:
## `farming_harvest`, `work_speed` by job and `spoil_factor`, multiplied when there are several.

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Families := preload("res://families.gd")
const Jobs := preload("res://jobs.gd")
const Trades := preload("res://trades.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")

const MINUTES_PER_HOUR := 60

const EFFECT_LINES := {
	"farming_harvest": "Bigger harvests", "spoil_factor": "Food keeps longer in the stores"
}
const MOST_LINES := 10

## Progress is kept in steps this small, so that a save has it exactly.
const STEP := 1.0 / 64.0

static var _techs: Dictionary = {}

## id -> the tick it became known.
var known: Dictionary[String, int] = {}
## id -> points so far, for techs that aren't known yet.
var progress: Dictionary[String, float] = {}
## id -> the season in which a scholar last had an idea about it.
var idea_seasons: Dictionary = {}
## id -> the day on which the village last heard that a scholar had an idea about it.
var ideas_told: Dictionary = {}

var _rules: Dictionary
## What was done this hour: job or action id -> family -> minutes.
var _minutes: Dictionary = {}
var _actions: Dictionary = {}  # the action ids that some tech counts


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["techs"]
	for tech: Dictionary in all_techs().values():
		for action: String in tech["learned_by"].get("actions", []):
			_actions[action] = true


## Every tech in content/techs, by id.
static func all_techs() -> Dictionary:
	if _techs.is_empty():
		for tech in Content.load_all_if_any("techs"):
			_techs[tech["id"]] = tech
	return _techs


static func tech(id: String) -> Dictionary:
	return all_techs()[id]


func knows(id: String) -> bool:
	return id in known


func knows_all(ids: Array) -> bool:
	return ids.all(knows)


## What a tech makes possible, a short line each, for the knowledge page. All of it comes from
## content/: buildings, what its `effects` do, and the techs that build on it.
static func unlocks(id: String) -> Array:
	var lines := []
	for building in Construction.all_kinds():
		if id in building.get("requires_tech", []):
			lines.append("Building: %s" % building["label"])
	var effects: Dictionary = tech(id).get("effects", {})
	for effect: String in EFFECT_LINES:
		if effect in effects:
			lines.append(EFFECT_LINES[effect])
	for job: String in effects.get("work_speed", {}):
		lines.append("A %s works faster" % Jobs.label(job))
	for other: Dictionary in all_techs().values():
		if id in other["requires"]:
			lines.append("Learning: %s" % other["label"].to_lower())
	return lines.slice(0, MOST_LINES)


## How many of an era's key techs are known, and how many there are.
func key_count(era: Dictionary) -> Dictionary:
	var ids: Array = era["key_techs"]
	return {"known": ids.filter(knows).size(), "all": ids.size()}


## The ones that aren't known yet but whose `requires` all are, in id order.
func learnable() -> Array:
	var ids := all_techs().keys().filter(
		func(id: String) -> bool: return not knows(id) and knows_all(tech(id)["requires"])
	)
	ids.sort()
	return ids


## Once a tick, after everyone has done what they do.
func step(world: RefCounted) -> void:
	for villager: Villager in world.entities_of("villager"):
		var doing := _job_at_work(villager)
		if not doing.is_empty():
			_count(doing, villager.family)
		if villager.activity in _actions:
			_count(villager.activity, villager.family)
	if world.tick % MINUTES_PER_HOUR == 0:
		_add_hour(world)


## The job they're working at right now, or "". A healer caring for someone counts too.
static func _job_at_work(villager: Villager) -> String:
	if not villager.job.is_empty() and Trades.is_working_at(villager, villager.job):
		return villager.job
	if not villager.trade.is_empty() and Trades.is_working_at(villager, villager.trade):
		return villager.trade
	return ""


func _count(doing: String, family: String, minutes := 1) -> void:
	var families: Dictionary = _minutes.get_or_add(doing, {})
	families[family] = families.get(family, 0) + minutes


## Turns this hour's work into points, and learns what's done.
func _add_hour(world: RefCounted) -> void:
	if _minutes.is_empty():
		return
	var pressing := pressing_needs(world)
	for id: String in learnable():
		var learned_by: Dictionary = tech(id)["learned_by"]
		var minutes := 0
		for doing: String in learned_by["jobs"] + learned_by.get("actions", []):
			for family: String in _minutes.get(doing, {}):
				minutes += _minutes[doing][family]
		if minutes == 0:
			continue
		var points := minutes / float(MINUTES_PER_HOUR)
		if learned_by.get("needs", []).any(func(need: String) -> bool: return need in pressing):
			points *= _rules["need_factor"]
		add_points(id, points, world)
	_minutes.clear()


## Adds progress to a tech that can be learned now, and learns it at its cost. With `is_early` also
## to one that has to wait for others (#708): that counts as soon as they know those.
func add_points(id: String, points: float, world: RefCounted, is_early := false) -> void:
	var can := knows_all(tech(id)["requires"])
	if knows(id) or not can and not is_early:
		return
	progress[id] = snappedf(progress.get(id, 0.0) + points, STEP)
	if can and progress[id] >= tech(id)["cost"]:
		_learn(id, world)


## What they can learn now, closest to done first and then by id.
func closest() -> Array:
	var ids := learnable()
	ids.sort_custom(
		func(a: String, b: String) -> bool:
			var ahead := _share_done(a) - _share_done(b)
			return a < b if ahead == 0.0 else ahead > 0.0
	)
	return ids


## Whether a scholar's idea about this one counts (#311): one a season for each, so that the
## board still gets some.
func takes_idea(id: String, world: RefCounted) -> bool:
	if id.is_empty() or knows(id):
		return false
	return idea_seasons.get(id, -1) != world.calendar.seasons_elapsed(world.tick)


## The one itself if they can learn it now, or else what they need for it first.
func first_missing(id: String) -> String:
	for other: String in tech(id)["requires"]:
		if not knows(other):
			return first_missing(other)
	return id


func add_idea(id: String, world: RefCounted) -> void:
	idea_seasons[id] = world.calendar.seasons_elapsed(world.tick)
	add_points(first_missing(id), _rules["idea_points"], world)


## For every other thought of a scholar: `scholar_points` to the one closest to done.
func add_scholar_points(world: RefCounted) -> void:
	var can := closest()
	if not can.is_empty():
		add_points(can[0], _rules["scholar_points"], world)


func _share_done(id: String) -> float:
	return progress.get(id, 0.0) / float(tech(id)["cost"])


func _learn(id: String, world: RefCounted) -> void:
	known[id] = world.tick
	progress.erase(id)
	var who := _who_learned(id)
	var text: String = tech(id)["label"].to_lower()
	var line := (
		"%s worked out %s"
		% ["The village" if who.is_empty() else "The %s" % Families.plural(who), text]
	)
	world.happenings.tell("tech", line, [], world)


## The family that did the most of its work this hour, or "".
func _who_learned(id: String) -> String:
	var learned_by: Dictionary = tech(id)["learned_by"]
	var by_family := {}
	for doing: String in learned_by["jobs"] + learned_by.get("actions", []):
		for family: String in _minutes.get(doing, {}):
			by_family[family] = by_family.get(family, 0) + _minutes[doing][family]
	var best := ""
	for family: String in by_family:
		if not family.is_empty() and (best.is_empty() or by_family[family] > by_family[best]):
			best = family
	return best


## The kinds of need (as in `learned_by.needs`) that the village has right now.
static func pressing_needs(world: RefCounted) -> Dictionary:
	var kinds := {}
	for need: Dictionary in VillageNeeds.find(Construction.known(world), world):
		kinds[need["kind"]] = true
	return kinds


## What known techs do to farming's harvest.
func farming_harvest() -> float:
	return _product("farming_harvest")


## How fast someone in this job works, from known techs.
func work_speed(job: String) -> float:
	var factor := 1.0
	for id: String in known:
		factor *= tech(id).get("effects", {}).get("work_speed", {}).get(job, 1.0)
	return factor


## What known techs do to how fast food spoils.
func spoil_factor() -> float:
	return _product("spoil_factor")


func _product(effect: String) -> float:
	var factor := 1.0
	for id: String in known:
		factor *= tech(id).get("effects", {}).get(effect, 1.0)
	return factor


## For the save: a row for each tech that's known or has progress, and one with this hour's
## work so far, which isn't points yet.
func save_rows() -> Array:
	var rows := []
	for id: String in known:
		rows.append({"id": id, "progress": tech(id)["cost"], "known_tick": known[id]})
	for id: String in progress:
		rows.append({"id": id, "progress": progress[id], "known_tick": null})
	if not _minutes.is_empty():
		rows.append({"this_hour": _minutes.duplicate(true)})
	return rows


func load_rows(rows: Array) -> void:
	known.clear()
	progress.clear()
	_minutes.clear()
	for row: Dictionary in rows:
		if "this_hour" in row:
			for doing: String in row["this_hour"]:
				for family: String in row["this_hour"][doing]:
					_count(doing, family, int(row["this_hour"][doing][family]))
		elif row["id"] not in all_techs():
			continue  # a tech that's gone from content/
		elif row["known_tick"] != null:
			known[row["id"]] = int(row["known_tick"])
		else:
			progress[row["id"]] = float(row["progress"])
