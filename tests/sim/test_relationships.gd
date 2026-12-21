extends GutTest
## How pairs of villagers feel about each other (decision 0022).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_relationship_saves"

var _world: World
var _tom: Villager
var _mira: Villager  # his family
var _ana: Villager
var _jory: Villager


func before_each() -> void:
	var config := Content.load_object("config", "world")
	config["relationships"] = {
		"start_family": 0.5, "start_other": 0.0, "warm_step": 0.05, "tense_step": 0.08
	}
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_mira = _world.entities["mira"]
	_ana = _world.entities["ana"]
	_jory = _world.entities["jory"]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_families_start_closer() -> void:
	assert_eq(_world.relationships.score(_tom, _mira), 0.5)
	assert_eq(_world.relationships.score(_tom, _ana), 0.0)
	assert_eq(_world.relationships.save_rows(), [], "nothing has happened yet")


func test_talks_move_the_score_for_both() -> void:
	var feelings := _world.relationships
	feelings.nudge(_tom, _ana, "warm")
	assert_almost_eq(feelings.score(_ana, _tom), 0.05, 0.0001)
	feelings.nudge(_ana, _tom, "tense")
	assert_almost_eq(feelings.score(_tom, _ana), -0.03, 0.0001)
	feelings.nudge(_ana, _tom, "neutral")
	assert_almost_eq(feelings.score(_tom, _ana), -0.03, 0.0001)
	feelings.nudge(_mira, _tom, "tense")
	assert_almost_eq(feelings.score(_tom, _mira), 0.42, 0.0001)
	assert_eq(feelings.score(_mira, _ana), 0.0, "nobody else's")


func test_scores_stay_between_rival_and_close_friend() -> void:
	for i in 50:
		_world.relationships.nudge(_tom, _ana, "warm")
		_world.relationships.nudge(_tom, _jory, "tense")
	assert_eq(_world.relationships.score(_tom, _ana), 1.0)
	assert_eq(_world.relationships.score(_tom, _jory), -1.0)


func test_scores_are_saved() -> void:
	for i in 7:
		_world.relationships.nudge(_tom, _ana, "warm")
	_world.relationships.nudge(_jory, _mira, "tense")
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(loaded.relationships.save_rows(), _world.relationships.save_rows())
	assert_eq(loaded.relationships.save_rows().size(), 2)


## Only these want to talk, and Tom is alone in the middle.
func _make_lonely(others: Array) -> void:
	for villager: Villager in _world.entities_of("villager"):
		villager.set_need("hunger", 100.0)
		villager.set_need("social", 20.0 if villager == _tom or villager in others else 100.0)
		villager.activity = "idle"


func test_a_lonely_villager_goes_to_the_one_they_like_most() -> void:
	_make_lonely([_ana, _jory])
	for liked: Villager in [_ana, _jory]:
		_world.relationships.load_rows([])
		_world.relationships.nudge(_tom, liked, "warm")
		assert_eq(_seek(), liked)
	_world.relationships.load_rows([])
	_world.relationships.nudge(_tom, _ana, "tense")
	assert_eq(_seek(), _jory, "a stranger before a rival")
	_make_lonely([_ana])
	assert_eq(_seek(), _ana, "a rival before nobody")


func _seek() -> Villager:
	var villagers := _world.entities_of("villager")
	return _world.routine._find_partner(_tom, villagers, INF, _world)


func test_the_closest_one_if_they_like_them_the_same() -> void:
	_make_lonely([_ana, _jory])
	_ana.position = _tom.position + Vector2(5.0, 0.0)
	_jory.position = _tom.position + Vector2(9.0, 0.0)
	assert_eq(_seek(), _ana)
	_ana.position = _tom.position + Vector2(12.0, 0.0)
	assert_eq(_seek(), _jory)


func test_the_inspector_gets_all_of_them() -> void:
	_world.relationships.nudge(_tom, _ana, "warm")
	var detail := Messages.villager_detail(_world, "client-1", "tom")
	var scores := {}
	for entry: Dictionary in detail["villager"]["relationships"]:
		scores[entry["villager_id"]] = entry["score"]
	assert_eq(scores.size(), 7)
	assert_does_not_have(scores, "tom")
	assert_eq([scores["mira"], scores["jory"]], [0.5, 0.0])
	assert_almost_eq(scores["ana"], 0.05, 0.0001)
