extends RefCounted
## How each pair of villagers feels about each other: -1 (rival) to 1 (close
## friend), the same both ways (decision 0022). A pair nothing has happened to yet
## has its starting score, and isn't stored.

const Villager := preload("res://villager.gd")

const WARM := "warm"
const TENSE := "tense"

var _rules: Dictionary
var _scores: Dictionary[String, Dictionary] = {}  # id -> later id -> score


## `rules` is relationships from content/config/world.json.
func _init(rules: Dictionary) -> void:
	_rules = rules


func score(a: Villager, b: Villager) -> float:
	var pair := _sorted(a.id, b.id)
	if pair[0] in _scores and pair[1] in _scores[pair[0]]:
		return _scores[pair[0]][pair[1]]
	return _rules["start_family" if a.family == b.family else "start_other"]


## Moves their score a step by how a talk went. A neutral one changes nothing.
func nudge(a: Villager, b: Villager, tone: String) -> void:
	var step := 0.0
	if tone == WARM:
		step = _rules["warm_step"]
	elif tone == TENSE:
		step = -_rules["tense_step"]
	if step == 0.0:
		return
	var pair := _sorted(a.id, b.id)
	var changed := clampf(score(a, b) + step, -1.0, 1.0)
	_scores.get_or_add(pair[0], {})[pair[1]] = changed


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
