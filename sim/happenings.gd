extends RefCounted
## One way to say that something happened (#380, decision 0053). The kinds are the files in
## content/happenings/: whether it's kept in the history, who remembers it and how strongly. The
## chronicle, the history and the memories all come from here. This is only for telling: what has
## to follow from an event goes through the world's signals.

const Content := preload("res://content.gd")
const Families := preload("res://families.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

## What or who made it happen, if it wasn't a villager (then it's their id).
const GOD := "god"
const NATURE := "nature"
const UNKNOWN := "unknown"

## Who can hear of it. Someone who's more than one of these counts as the first.
const THEM := "them"
const FAMILY := "family"
const NEAR := "near"
const EVERYONE := "everyone"
## As many as fit in one message to a client.
const MOST_RECENT := 50

const HEARERS := [THEM, FAMILY, NEAR, EVERYONE]

## How many there have been that clients hear of. Not saved: it's only to know what's new.
var count := 0

var _recent: Array[Dictionary] = []  # the newest of those, oldest first
var _kinds: Dictionary[String, Dictionary] = {}
var _near := 0.0


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_near = config["happenings"]["near"]
	for kind in Content.load_all("happenings"):
		_kinds[kind["id"]] = kind


## `who` it's about, as villager ids. `more` can have `where` (a place id), what else it was
## `about` (an id, only for memories), the `cause`, and
## who hears of it when that's not who it's about or who stands near: `them` and `near`, as
## villagers. And the `tick`, if it wasn't just now.
func tell(kind: String, text: String, who: Array, world: RefCounted, more := {}) -> void:
	var about := _kinds[kind]
	var one := {
		"tick": more.get("tick", world.tick),
		"kind": kind,
		"text": text.left(world.chronicle.MAX_LINE),
		"villager_ids": who,
		"where": more.get("where", ""),
		"cause": more.get("cause", UNKNOWN),
	}
	if more.get("about") != null:
		one["about"] = more["about"]
	if "look" in more:  # something to draw at a spot (#725)
		one.merge({"look": more["look"], "x": more["at"].x, "z": more["at"].y})
	if about.get("keep", false):
		var kept := {"cause": one["cause"]}
		if not one["where"].is_empty():
			kept["where"] = one["where"]
		world.chronicle.keep(one["tick"], kind, text, who, kept)
	elif not about.get("quiet", false):
		world.chronicle.add(one["tick"], text)
	if not about.get("quiet", false):
		count += 1
		_recent.append(one)
		if _recent.size() > MOST_RECENT:
			_recent.pop_front()
	world.happened.emit(world, one, about.get("memory", ""), _heard(about, one, more, world))


## What happened after the first `known`, but at most the newest MOST_RECENT.
func since(known: int) -> Array:
	return _recent.slice(-mini(count - known, _recent.size())) if count > known else []


## How strongly -> who remembers it like that. Small children never do.
func _heard(about: Dictionary, one: Dictionary, more: Dictionary, world: RefCounted) -> Dictionary:
	var hears: Dictionary = about.get("hears", {})
	var heard := {}
	if hears.is_empty():
		return heard
	var left: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return not world.ageing.is_small(villager)
	)
	for word: String in HEARERS:
		if word not in hears:
			continue
		var found := left.filter(_is_one_of.bind(word, one, more, world))
		left = left.filter(func(villager: Villager) -> bool: return villager not in found)
		if not found.is_empty():
			heard.get_or_add(float(hears[word]), []).append_array(found)
	return heard


func _is_one_of(
	villager: Villager, word: String, one: Dictionary, more: Dictionary, world: RefCounted
) -> bool:
	match word:
		THEM:
			return villager in more["them"] if THEM in more else villager.id in one["villager_ids"]
		FAMILY:
			return Families.kin(villager, world).any(
				func(kin: Dictionary) -> bool: return kin["villager_id"] in one["villager_ids"]
			)
		NEAR:
			if NEAR in more:
				return villager in more["near"]
			var place := world.entities.get(one["where"]) as Place
			return place != null and villager.position.distance_to(place.position) <= _near
	return true
