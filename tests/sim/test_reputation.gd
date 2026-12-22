extends GutTest
## What families are known for (#338).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Reputation := preload("res://reputation.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_reputation_saves"

var _config: Dictionary
var _world: World
var _tom: Villager
var _oskar: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_make_world()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_oskar = _world.entities["oskar"]


func _score(family: String, what: String) -> float:
	return _world.reputation.scores.get(family, {}).get(what, 0.0)


func test_every_day_moves_a_score_a_little_toward_how_it_went() -> void:
	for villager: Villager in _world.entities_of("villager"):
		villager.minutes_worked = 600 if villager.family == "holt" else 360
	_world.reputation.talked(_tom, _oskar, "warm", _world)
	_world.reputation.brought_food(_oskar, 9, _world)
	_world.reputation.ate(_oskar, _world)
	_world.reputation._end_day(_world)
	assert_almost_eq(_score("holt", "hard-working"), 0.01, 0.0001)
	assert_lt(_score("fenn", "hard-working"), 0.0)
	assert_almost_eq(_score("holt", "peaceful"), 0.01, 0.0001)
	assert_almost_eq(_score("fenn", "generous"), 0.01 * 0.5 * 0.8, 0.0001)
	assert_eq(_score("holt", "generous"), 0.0)


func test_only_healthy_workers_eat_at_the_familys_cost_and_only_in_hard_times() -> void:
	for id: String in ["elsie", "hanne", "tom"]:
		_world.reputation.ate(_world.entities[id], _world)
	assert_eq(_world.reputation._today, {"holt": Reputation.NOTHING_YET.merged({"ate": 1}, true)})
	var store: RefCounted = _world.entities["food_store"]
	store.stock["food"] = 400
	_world.reputation._end_day(_world)
	assert_eq(_score("holt", "generous"), 0.0, "there's plenty")
	store.stock["food"] = 10
	_world.reputation.ate(_tom, _world)
	_world.reputation._end_day(_world)
	assert_lt(_score("holt", "generous"), 0.0)


func test_a_tense_talk_weighs_more_and_family_talks_do_not_count() -> void:
	for tone: String in ["warm", "tense"]:
		_world.reputation.talked(_tom, _oskar, tone, _world)
	_world.reputation.talked(_tom, _world.entities["mira"], "tense", _world)
	assert_eq(_world.reputation._today["holt"]["talks"], 2)
	_world.reputation._end_day(_world)
	assert_almost_eq(_score("holt", "peaceful"), -0.005, 0.0001)


func test_it_takes_long_to_be_known_and_a_generation_to_fade() -> void:
	var days := 0
	while _world.reputation.text(_tom, _world).is_empty():
		days += 1
		_world.reputation.talked(_tom, _oskar, "tense", _world)
		_world.reputation._end_day(_world)
	assert_between(days, 60, 80)
	assert_eq(_world.reputation.text(_tom, _world), "the quarrelsome Holts")
	var before := _score("holt", "peaceful")
	for i in 250:
		_world.reputation._end_day(_world)
	assert_between(_score("holt", "peaceful") / before, 0.05, 0.12)


func test_looking_after_a_neighbor_is_generous() -> void:
	_oskar.order = {"id": "care_for", "target": "tom", "until_tick": 0, "is_own": true}
	_world.reputation._note_care(_oskar, _world)
	assert_eq(_world.reputation._today["fenn"]["cared"], 1)
	_oskar.order["target"] = "lise"
	_world.reputation._note_care(_oskar, _world)
	assert_eq(_world.reputation._today["fenn"]["cared"], 1, "family is family")


func test_a_spouse_counts_for_the_house_they_moved_into() -> void:
	var mira: Villager = _world.entities["mira"]
	mira.family = "reed"
	assert_eq(Reputation.counts_for(mira, _world), "holt")
	mira.house = "reed_house"
	assert_eq(Reputation.counts_for(mira, _world), "reed")
	assert_eq(Reputation.counts_for(_tom, _world), "holt")


func test_strangers_start_out_a_little_better_or_worse() -> void:
	assert_eq(_world.relationships.score(_tom, _oskar), 0.0)
	_world.reputation.scores = {"fenn": {"generous": -0.9, "hard-working": -0.9, "peaceful": -0.9}}
	_world.relationships.first_impressions = _world.reputation._impressions()
	assert_almost_eq(_world.relationships.score(_tom, _oskar), -0.045, 0.0001)
	_world.relationships.nudge(_tom, _oskar, "warm")
	var known := _world.relationships.score(_tom, _oskar)
	_world.relationships.first_impressions = {}
	assert_eq(_world.relationships.score(_tom, _oskar), known, "now it's what they know")


func test_clients_and_the_brain_get_it_in_words() -> void:
	assert_does_not_have(Messages.villager_detail(_world, "m", "tom")["villager"], "reputation")
	_world.reputation.scores = {"holt": {"generous": 0.6, "hard-working": 0.7, "peaceful": 0.1}}
	var about: Dictionary = Messages.villager_detail(_world, "m", "tom")["villager"]
	assert_eq(about["reputation"], "the generous, hard-working Holts")


func test_turned_off_nothing_is_counted() -> void:
	_config["reputation"]["on"] = false
	_make_world()
	for i in 2 * DAY:
		_world.step()
	assert_eq(_world.reputation.save_state(), {"scores": {}, "today": {}})


func test_it_is_saved_and_older_saves_have_none() -> void:
	for i in 2 * DAY + 700:
		_world.step()
	_world.reputation.talked(_tom, _oskar, "warm", _world)
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(saved), "")
	assert_eq_deep(loaded.reputation.save_state(), _world.reputation.save_state())
	assert_eq(loaded.relationships.first_impressions, _world.relationships.first_impressions)
	saved.erase("reputation")
	var old := NewWorld.create(_config)
	assert_eq(old.restore(saved), "")
	assert_eq(old.reputation.scores, {})
