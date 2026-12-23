extends RefCounted
## Animals that got out, on their way home (#630). Whoever fetched them walks ahead with a sheep on
## a rope, the other sheep come after it in the same steps, and the hens run in front of them all.

const Beast := preload("res://client/beast.gd")
const Lead := preload("res://client/look/lead.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Person := preload("res://client/person.gd")

## The steps they go in are so far from each other, in metres.
const STEP := 0.25
## How far behind the person the first sheep walks, and how far each other one behind the last.
const BEHIND := 1.1
const APART := 0.95
## How far in front the hens are, and how far from each other.
const AHEAD := 1.7
const HENS_APART := 0.45
const SCATTER := 0.35
## Farther off than this nobody can be tied to a rope yet.
const ROPE := 2.2
const SLOWEST := 0.3
const FASTEST := 2.6
const CATCHES_UP := 1.4

var person := ""

var _steps: Array[Vector2] = []  # where the person has walked
var _went := {}  # beast -> how many of the steps it has been sent along
var _way: Array[Vector2] = []  # that the person still has before them
var _rope: Lead
var _held_by: Person


func _init(who: String) -> void:
	person = who


## The person's way to the pen, with each snapshot, for the hens.
func set_way(way: Array[Vector2]) -> void:
	_way = way


## Once a frame, before the animals move. `sheep` and `hens` are always in the same order.
func go(
	body: Person, feet: Vector3, sheep: Array[Beast], hens: Array[Beast], models: ModelSet
) -> void:
	var at := Vector2(feet.x, feet.z)
	while _steps.is_empty() or _steps[-1].distance_to(at) >= STEP:
		_steps.append(at if _steps.is_empty() else _steps[-1].move_toward(at, STEP))
	for i in sheep.size():
		_follow(sheep[i], roundi((BEHIND + i * APART) / STEP))
	for i in hens.size():
		_run_ahead(hens[i], at, i)
	if not sheep.is_empty() and body != null:
		_tie(body, sheep[0], models)


## In the person's own steps, so it comes through the same gap and around the same corners.
func _follow(beast: Beast, late: int) -> void:
	var to := _steps.size() - late
	var from: int = _went.get(beast, -1)
	if from < 0:
		beast.route.clear()
		from = 0
	for i in range(from, to):
		beast.route.append(_steps[i])
	_went[beast] = maxi(from, to)
	_hurry(beast)


func _run_ahead(beast: Beast, at: Vector2, number: int) -> void:
	var before := at
	var left := AHEAD + number * HENS_APART
	for i in range(_closest(at), _way.size()):
		var length := before.distance_to(_way[i])
		if length >= left:
			before = before.move_toward(_way[i], left)
			break
		left -= length
		before = _way[i]
	var side := SCATTER * (1.0 if number % 2 == 0 else -1.0)
	beast.route = [before + Vector2(side, -side)]
	_hurry(beast)


## The first corner of the way that the person hasn't come by.
func _closest(at: Vector2) -> int:
	var best := 0
	var shortest := INF
	for i in range(1, _way.size()):
		var on := Geometry2D.get_closest_point_to_segment(at, _way[i - 1], _way[i])
		if on.distance_to(at) < shortest:
			shortest = on.distance_to(at)
			best = i
	return best


static func _hurry(beast: Beast) -> void:
	var far := 0.0
	var at := beast.at
	for step in beast.route:
		far += at.distance_to(step)
		at = step
	beast.speed = clampf(far * CATCHES_UP, SLOWEST, FASTEST)


func _tie(body: Person, beast: Beast, models: ModelSet) -> void:
	if is_instance_valid(_rope) or body.position.distance_to(beast.feet()) > ROPE:
		return
	_held_by = body
	_rope = Lead.tie(models, body.model, beast.model())


## They're home, or somebody has let go of them.
func end() -> void:
	if is_instance_valid(_held_by) and is_instance_valid(_rope):
		Lead.untie(_held_by.model)
	_rope = null
