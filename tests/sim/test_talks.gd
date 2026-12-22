extends GutTest
## How a talk goes, by rule (#395).

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World
var _tom: Villager
var _lise: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_lise = _world.entities["lise"]


## How many of 400 talks between the two would go this way.
func _moods() -> Dictionary:
	var counts := {"warm": 0, "neutral": 0, "tense": 0}
	for i in 400:
		_world._tick = i * 60
		counts[_world.talks._mood_of(_tom, _lise, _world)] += 1
	_world._tick = 0
	return counts


func _make(kind: float, unlike: float) -> void:
	for villager: Villager in [_tom, _lise]:
		villager.traits = {"brave": 0.5, "curious": 0.5, "driven": 0.5, "kind": kind}
	_lise.traits["brave"] = 0.5 + unlike
	_lise.traits["curious"] = 0.5 + unlike
	_lise.traits["driven"] = 0.5 - unlike


func test_who_fits_gets_along_and_who_does_not_quarrels() -> void:
	_config["talks"]["luck"] = 0.0
	_make_world()
	_make(0.9, 0.0)
	assert_gt(_world.talks.fit(_tom, _lise, _world), 0.5)
	var good := _moods()
	_make(0.1, 0.5)
	assert_lt(_world.talks.fit(_tom, _lise, _world), -0.5)
	var bad := _moods()
	assert_gt(good["warm"], 3 * bad["warm"])
	assert_gt(bad["tense"], 3 * good["tense"])


func test_a_pair_is_the_same_both_ways_and_forever() -> void:
	var fit: float = _world.talks.fit(_tom, _lise, _world)
	_world._tick = 500 * DAY
	assert_eq(_world.talks.fit(_lise, _tom, _world), fit)
	assert_eq(
		_world.talks._mood_of(_lise, _tom, _world), _world.talks._mood_of(_tom, _lise, _world)
	)


func test_a_bad_day_makes_a_talk_worse() -> void:
	var usual := _moods()
	_tom.set_need("hunger", 5.0)
	_lise.mourning = {"Hanne Fenn": 99999}
	var bad := _moods()
	assert_gt(bad["tense"], usual["tense"])
	assert_lt(bad["warm"], usual["warm"])


func test_people_get_used_to_each_other_and_no_more_than_that() -> void:
	var relationships: RefCounted = _world.relationships
	_world.talks.count(_tom, _lise, "neutral", _world)
	var step: float = _config["talks"]["used_to_step"]
	assert_almost_eq(relationships.score(_tom, _lise), step, 0.0001)
	for i in 100:
		_world.talks.count(_tom, _lise, "neutral", _world)
	assert_almost_eq(relationships.score(_tom, _lise), 0.3, 0.0001)
	relationships.load_rows([["lise", "tom", 0.7]])
	_world.talks.count(_tom, _lise, "neutral", _world)
	assert_eq(relationships.score(_tom, _lise), 0.7)


func test_each_step_is_smaller_near_the_ends() -> void:
	var relationships: RefCounted = _world.relationships
	var warm: float = _config["relationships"]["warm_step"]
	var tense: float = _config["relationships"]["tense_step"]
	relationships.load_rows([["lise", "tom", 0.8]])
	_world.talks.count(_tom, _lise, "warm", _world)
	assert_almost_eq(relationships.score(_tom, _lise), 0.8 + warm * 0.2, 0.0001)
	relationships.load_rows([["lise", "tom", 0.5]])
	_world.talks.count(_tom, _lise, "tense", _world)
	assert_almost_eq(relationships.score(_tom, _lise), 0.5 - tense * 1.5, 0.0001)


func test_a_talk_counts_when_it_starts() -> void:
	var before: float = _world.relationships.score(_tom, _lise)
	_world.talks.start(_tom, _lise, _world)
	assert_ne(_world.relationships.score(_tom, _lise), before)
	_config["talks"]["on"] = false
	_make_world()
	_world.talks.start(_tom, _lise, _world)
	assert_eq(_world.relationships.score(_tom, _lise), before, "then the model says how it went")
