extends RefCounted
## What grows and lies on the island by itself, as the sim tells it (#727): each thing has a number,
## a kind, a spot, a size and what's left of it. All of them come once, and then what's different.

const Woods := preload("res://client/look/woods.gd")

## What the sim's kinds of trees look like, as Woods calls them. Which one it is goes by its number.
const TREES := {
	"oak": ["broad", "broad", "broad", "broad", "oak"],
	"meadow_oak": ["oak", "broad"],
	"birch": ["birch"],
}
## How old a tree of each size is, from 0 to 1, and by how much one differs from the next.
const AGES := {"seedling": 0.05, "young": 0.25, "grown": 0.55, "tall": 0.95}
const UNEVEN := 0.04
const SEEDLING := "seedling"
const CHOP := "chop"
const GATHER := "gather"
const DIG := "dig"
const LOOSE: Array[String] = ["stones", "ore", "clay"]  # what one digs for
const FISHES := "fish"  # what they do
const SHOAL := "fish"  # and the kind
const SHELLS := "shells"
## The sim's names for where they do it.
const SHELL_SANDS := "shell_sands"
## Whoever works at one stands about 1.3 m away from it.
const REACH := 2.4
## And a shoal is this far out, seen from the sand.
const CASTS := 14.0
const DRAWER := 8.0  # metres


class Thing:
	extends RefCounted
	var number := 0  # never used again
	var kind := ""
	var label := ""
	var at := Vector2.ZERO
	var size := ""
	var left := 0


var things: Dictionary[int, Thing] = {}
## How often somebody's work was looked for, for tests.
var searches := 0
## Goes up when all of it is new.
var whole := 0
## What has changed since take_news(): numbers -> true, and [Thing, why, by] for what's gone.
var changed := {}
var gone: Array[Array] = []

var _kinds: Array = []
var _near := {}  # drawer -> the things in it, to find what's close to somebody
var _works_at := {}  # who -> [where, what they do, the place, the Thing or null]
var _most := {}  # kind -> the most that one of them ever had


## Another server, or the same one again.
func clear() -> void:
	things.clear()
	_most.clear()
	_near.clear()
	_works_at.clear()
	_kinds = []
	take_news()
	whole += 1


## Whether the sim has any of this. An older one doesn't, and then the app has trees of its own.
func is_there() -> bool:
	return not _kinds.is_empty()


func apply(body: Dictionary) -> void:
	if "kinds" in body:
		clear()
		_kinds = body["kinds"]
	_works_at.clear()  # something nearer may have come up, or theirs is gone
	for row: Array in body.get("things", []):
		if int(row[1]) < _kinds.size():
			_put(row, _kinds[int(row[1])])
	for one: Dictionary in body.get("gone", []):
		var number := int(one["number"])
		if number in things:
			gone.append([things[number], one["why"], one.get("by", "")])
			_near[_drawer_of(things[number].at)].erase(things[number])
			things.erase(number)
			changed.erase(number)


func _put(row: Array, kind: Dictionary) -> void:
	var number := int(row[0])
	var is_new := number not in things
	var thing: Thing = things.get_or_add(number, Thing.new())
	thing.number = number
	thing.kind = kind["id"]
	thing.label = kind["label"]
	thing.at = Vector2(row[2], row[3])  # it never moves
	if is_new:
		_near.get_or_add(_drawer_of(thing.at), []).append(thing)
	thing.size = kind["sizes"][mini(int(row[4]), kind["sizes"].size() - 1)]
	thing.left = int(row[5])
	_most[thing.kind] = maxi(_most.get(thing.kind, 1), thing.left)
	changed[number] = true


## Whoever draws it has seen it.
func take_news() -> void:
	changed = {}
	gone = []


## How much of it is left, from 0 to 1. The sim only says how many units, and it says so for
## many of a kind, so the fullest one is a full one.
func share_left(thing: Thing) -> float:
	return clampf(thing.left / float(_most.get(thing.kind, 1)), 0.0, 1.0)


## What somebody works at who's there, or null: chopping it's a tree, fishing a shoal or, at `place`
## by the sim's name for it, shells, digging what lies loose, and gathering anything else.
## It's only looked for again when they or the things around have changed: with every snapshot, for
## everybody, it would be seen.
func at_work(who: String, from: Vector2, doing: String, place := "") -> Thing:
	if doing not in [CHOP, GATHER, DIG, FISHES]:
		return null
	var last: Array = _works_at.get(who, [])
	if last.is_empty() or last[0] != from or last[1] != doing or last[2] != place:
		last = [from, doing, place, _find_work(from, doing, place)]
		_works_at[who] = last
	return last[3]


static func _drawer_of(at: Vector2) -> Vector2i:
	return Vector2i((at / DRAWER).floor())


func _find_work(from: Vector2, doing: String, place: String) -> Thing:
	searches += 1
	var is_at_sea := doing == FISHES and place != SHELL_SANDS
	var best: Thing = null
	var nearest := CASTS if is_at_sea else REACH
	var around := []
	var first := _drawer_of(from - Vector2.ONE * nearest)
	var last := _drawer_of(from + Vector2.ONE * nearest)
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			around.append_array(_near.get(Vector2i(x, z), []))
	for thing: Thing in around:
		var fits := not is_tree(thing) and thing.kind != SHOAL
		if doing == CHOP:
			fits = is_tree(thing) and thing.size != SEEDLING
		elif doing == DIG:
			fits = thing.kind in LOOSE
		elif doing == FISHES:
			fits = thing.kind == (SHOAL if is_at_sea else SHELLS)
		var distance := thing.at.distance_to(from)
		if fits and distance < nearest:
			best = thing
			nearest = distance
	return best


static func is_tree(thing: Thing) -> bool:
	return thing.kind in TREES


## A number from 0 to 1 that's always the same for the same thing.
static func luck_of(thing: Thing, what := "") -> float:
	return absi(hash("%s %d" % [what, thing.number])) % 1000 / 1000.0


## The model for a tree, and at what size.
static func look_of_tree(thing: Thing) -> Array:
	var kinds: Array = TREES[thing.kind]
	var age: float = AGES.get(thing.size, 1.0) + (luck_of(thing, "age") * 2.0 - 1.0) * UNEVEN
	return Woods.look(kinds[int(luck_of(thing, "kind") * kinds.size())], age)


## From the middle of a trunk to its bark, in metres. 0 for what one can step over.
static func thickness(thing: Thing) -> float:
	if not is_tree(thing) or thing.size == SEEDLING:
		return 0.0
	var look := look_of_tree(thing)
	return Woods.CUTS[look[0]][1] * look[1]
