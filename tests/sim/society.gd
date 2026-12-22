extends RefCounted
## What year.gd counts about people: how pairs get along, feuds, guilds, and trades that nobody
## keeps (#340, #395).

const Jobs := preload("res://jobs.gd")
const Villager := preload("res://villager.gd")

const FRIENDS := 0.6
const RIVALS := -0.4

## Lines with one of these get listed. The last two are how a taboo begins and ends (#342).
const TOLD := ["feud", "peace", "guild", "quarreled", "nobody goes to", "People go to"]

## A trade is needed from this much shortage on.
const NEEDED := 0.5

var _talks := 0
var _moods: Dictionary[String, int] = {}
var _friends_after: Dictionary[String, int] = {}  # pair of singles -> the day they got there
var _rivals_after: Dictionary[String, int] = {}
var _empty: Dictionary[String, int] = {}  # trade -> days in a row that it's needed and empty
var _longest_empty: Dictionary[String, int] = {}
var _lines: Array[String] = []


func _init(world: RefCounted) -> void:
	world.talk_started.connect(
		func(w: RefCounted, _a: Villager, _b: Villager) -> void:
			_talks += 1
			_moods[w.talks.mood] = _moods.get(w.talks.mood, 0) + 1
	)


## At midnight, with the lines since the last one.
func count(world: RefCounted, lines: Array) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	for line: String in lines:
		if TOLD.any(func(word: String) -> bool: return word in line):
			_lines.append("%d: %s" % [today, line])
	for pair: Array in _pairs(world):
		var name := "%s-%s" % [pair[0].id, pair[1].id]
		var score: float = world.relationships.score(pair[0], pair[1])
		if score >= FRIENDS and name not in _friends_after:
			_friends_after[name] = today
		if score <= RIVALS and name not in _rivals_after:
			_rivals_after[name] = today
	for trade: String in Jobs.all():
		var has_one: bool = world.entities_of("villager").any(
			func(v: Villager) -> bool: return v.trade == trade
		)
		var is_needed: bool = world.routine.work._jobs.shortage(trade, world) >= NEEDED
		_empty[trade] = 0 if has_one or not is_needed else _empty.get(trade, 0) + 1
		_longest_empty[trade] = maxi(_longest_empty.get(trade, 0), _empty[trade])


## Everyone from different families.
static func _pairs(world: RefCounted) -> Array:
	var all: Array = world.entities_of("villager")
	var found := []
	for i in all.size():
		for j in range(i + 1, all.size()):
			if all[i].family != all[j].family:
				found.append([all[i], all[j]])
	return found


func report(world: RefCounted) -> void:
	var days: float = world.tick / 1440.0
	var people: int = world.entities_of("villager").size()
	print("  talks: %.1f a day for each, %s" % [2.0 * _talks / days / people, _moods])
	var bins := [0, 0, 0, 0, 0]
	for pair: Array in _pairs(world):
		var score: float = world.relationships.score(pair[0], pair[1])
		bins[clampi(int((score + 1.0) / 0.4), 0, 4)] += 1
	print("  pairs now, from -1 to 1 in steps of 0.4: %s" % [bins])
	var friends := _friends_after.values()
	friends.sort()
	print("  pairs that got to %.1f, by day: %s" % [FRIENDS, friends])
	var rivals := _rivals_after.values()
	rivals.sort()
	print("  pairs that got to %.1f, by day: %s" % [RIVALS, rivals])
	print("  longest a needed trade had nobody, in days: %s" % [_longest_empty])
	print("  %s" % "\n  ".join(_lines))
