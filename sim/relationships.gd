extends RefCounted
## How each pair of villagers feels about each other: -1 (rival) to 1 (close
## friend), the same both ways (decision 0022). A pair nothing has happened to yet
## has its starting score, and isn't stored.

const Villager := preload("res://villager.gd")

## What a pair has agreed to be, one step after the other (decision 0040). A villager is in at
## most one such pair.
const COURTING := "courting"
const ENGAGED := "engaged"
const MARRIED := "married"

const WARM := "warm"
const TENSE := "tense"

## Family -> what being from it adds for a stranger. From reputation.gd.
var first_impressions: Dictionary = {}

var _rules: Dictionary
var _scores: Dictionary[String, Dictionary] = {}  # id -> later id -> score
var _bonds: Dictionary[String, Dictionary] = {}  # id -> their `partner` and `stage`, both ways


## `rules` is relationships from content/config/world.json.
func _init(rules: Dictionary) -> void:
	_rules = rules


func score(a: Villager, b: Villager) -> float:
	var pair := _sorted(a.id, b.id)
	if pair[0] in _scores and pair[1] in _scores[pair[0]]:
		return _scores[pair[0]][pair[1]]
	var is_family := a.family == b.family or a.id in b.parents or b.id in a.parents
	if is_family:
		return _rules["start_family"]
	var heard: float = first_impressions.get(a.family, 0.0) + first_impressions.get(b.family, 0.0)
	return _rules["start_other"] + heard / 2.0


## Moves their score a step by how a talk went. For a neutral one see get_used_to(), and `share`
## is how much of the usual step it counts.
func nudge(a: Villager, b: Villager, tone: String, share := 1.0) -> void:
	var step := 0.0
	if tone == WARM:
		step = _rules["warm_step"] * share
	elif tone == TENSE:
		step = -_rules["tense_step"] * share
	if step == 0.0:
		return
	var pair := _sorted(a.id, b.id)
	var changed := clampf(score(a, b) + step, -1.0, 1.0)
	_scores.get_or_add(pair[0], {})[pair[1]] = changed


## Two who see each other often get used to each other, up to `most`, whatever they talk about.
func get_used_to(a: Villager, b: Villager, step: float, most: float) -> void:
	var now := score(a, b)
	if now < most:
		var pair := _sorted(a.id, b.id)
		_scores.get_or_add(pair[0], {})[pair[1]] = minf(now + step, most)


## What others and someone who died felt about each other.
func forget(id: String) -> void:
	_scores.erase(id)
	for first: String in _scores.keys():
		_scores[first].erase(id)
		if _scores[first].is_empty():
			_scores.erase(first)


## Makes two villagers a pair at this stage, or no pair with "". Neither may have another partner.
func set_stage(a: String, b: String, stage: String) -> void:
	assert(partner_of(a) in ["", b] and partner_of(b) in ["", a], "%s or %s has a partner" % [a, b])
	_bonds.erase(a)
	_bonds.erase(b)
	if not stage.is_empty():
		_bonds[a] = {"partner": b, "stage": stage}
		_bonds[b] = {"partner": a, "stage": stage}


## The id of who they're courting, engaged to or married to, or "".
func partner_of(id: String) -> String:
	return _bonds[id]["partner"] if id in _bonds else ""


## The stage they're at with their partner, or "" without one.
func stage_of(id: String) -> String:
	return _bonds[id]["stage"] if id in _bonds else ""


## Every pair as [id, id, stage], in a fixed order.
func save_stage_rows() -> Array:
	var rows := []
	for id in _bonds:
		if id < _bonds[id]["partner"]:
			rows.append([id, _bonds[id]["partner"], _bonds[id]["stage"]])
	rows.sort()
	return rows


func load_stage_rows(rows: Array) -> void:
	_bonds.clear()
	for row: Array in rows:
		set_stage(row[0], row[1], row[2])


## Every stored score as [id, id, score], in a fixed order.
func save_rows() -> Array:
	var rows := []
	for first in _scores:
		for second: String in _scores[first]:
			rows.append([first, second, _scores[first][second]])
	rows.sort()
	return rows


func load_rows(rows: Array) -> void:
	_scores.clear()
	for row: Array in rows:
		_scores.get_or_add(row[0], {})[row[1]] = float(row[2])


static func _sorted(a: String, b: String) -> Array[String]:
	if a < b:
		return [a, b]
	return [b, a]
