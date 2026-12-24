extends RefCounted
## People don't work like machines (#529). Each has a pace of their own, no two swings take equally
## long, and now and then somebody stops for a moment to rest. It's what one sees, and the sounds
## follow it, so two who work side by side never strike together for long.

## What's hard work, by the sim's words.
const HARD: Array[String] = ["chop", "build", "craft", "dig", "harvest"]
## How much faster or slower somebody is than the others, and one swing than the next.
const OWN := 0.08
const UNEVEN := 0.13
## A new pace every so many seconds, about a swing.
const CHANGES := Vector2(1.2, 2.8)
## So many seconds they work, and so many they rest.
const WORKS := Vector2(22.0, 50.0)
const RESTS := Vector2(3.0, 7.0)

## Off for tests that wait long for something else.
var has_rests := true

var _random: RandomNumberGenerator
var _own: Dictionary[String, float] = {}
var _tempo: Dictionary[String, float] = {}
var _changes_in: Dictionary[String, float] = {}
var _rests_in: Dictionary[String, float] = {}  # below 0 while they rest


func _init(random := RandomNumberGenerator.new()) -> void:
	_random = random


## Once a frame for whoever is at their work. Returns how fast they go, as a share.
func go(id: String, delta: float) -> float:
	if id not in _own:
		_own[id] = _random.randf_range(1.0 - OWN, 1.0 + OWN)
		_rests_in[id] = _random.randf_range(WORKS.x, WORKS.y)
	_changes_in[id] = _changes_in.get(id, 0.0) - delta
	if _changes_in[id] <= 0.0:
		_changes_in[id] = _random.randf_range(CHANGES.x, CHANGES.y)
		_tempo[id] = _own[id] * _random.randf_range(1.0 - UNEVEN, 1.0 + UNEVEN)
	if _rests_in[id] > 0.0:
		_rests_in[id] -= delta
		if _rests_in[id] <= 0.0:
			_rests_in[id] = -_random.randf_range(RESTS.x, RESTS.y)
	else:
		_rests_in[id] += delta
		if _rests_in[id] >= 0.0:
			_rests_in[id] = _random.randf_range(WORKS.x, WORKS.y)
	return _tempo[id]


func is_resting(id: String) -> bool:
	return has_rests and _rests_in.get(id, 1.0) <= 0.0


## They do something else now.
func leave(id: String) -> void:
	for about: Dictionary in [_own, _tempo, _changes_in, _rests_in]:
		about.erase(id)
