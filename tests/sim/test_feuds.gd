extends GutTest
## Grudges, feuds between families, and the ties of marriage (#339).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_feud_saves"

var _config: Dictionary
var _world: World
var _tom: Villager
var _oskar: Villager
var _jory: Villager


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
	_jory = _world.entities["jory"]


func _feud() -> void:
	_world.feuds.families["fenn holt"] = 0.8
	_world.feuds._start_and_end(_world)


func _lines() -> Array:
	return _world.chronicle.lines_since(-1, 100)


func test_a_feud_ends_without_a_word_when_one_family_is_gone() -> void:
	_feud()
	_world.feuds.families["holt reed"] = 0.3
	_world.feuds._forget_the_gone(_world)
	assert_eq(_world.feuds.feuding, ["fenn holt"], "both are here")
	var lines := _lines()
	for villager: Villager in _world.entities_of("villager"):
		if villager.family == "fenn":
			villager.family = "reed"
	_world.feuds._forget_the_gone(_world)
	assert_eq(_world.feuds.feuding, [])
	assert_eq(_world.feuds.families, {"holt reed": 0.3})
	assert_eq(_lines(), lines)


func test_only_a_tense_talk_between_two_who_dislike_each_other_leaves_a_grudge() -> void:
	_world.feuds.talked(_tom, _oskar, "tense", _world)
	assert_eq(_world.feuds.people, {}, "they hardly know each other")
	_world.relationships.load_rows([["oskar", "tom", -0.5]])
	_world.feuds.talked(_tom, _oskar, "warm", _world)
	assert_eq(_world.feuds.people, {})
	_world.feuds.talked(_tom, _oskar, "tense", _world)
	assert_almost_eq(_world.feuds.people["oskar tom"], 0.15, 0.0001)
	assert_almost_eq(_world.feuds.families["fenn holt"], 0.075, 0.0001)


func test_families_tied_by_marriage_take_a_side() -> void:
	_world.relationships.set_stage("jory", "", "")
	var ana: Villager = _world.entities["ana"]
	_world.entities["lise"].family = "reed"  # Lise was a Reed before she married Oskar Fenn
	assert_eq(_world.feuds.tied_to("fenn", _world), ["reed"])
	_world.feuds.add(_tom, _oskar, 0.6, _world)
	assert_almost_eq(_world.feuds.families["fenn holt"], 0.3, 0.0001)
	assert_almost_eq(_world.feuds.families["holt reed"], 0.15, 0.0001)
	assert_not_null(ana)


func test_a_feud_starts_goes_in_the_history_and_fades() -> void:
	_feud()
	assert_true(_world.feuds.are_feuding(_tom, _oskar))
	assert_eq(_lines(), ["The Fenns and the Holts are feuding"])
	assert_eq(_world.chronicle.history[-1]["kind"], "feud")
	var days := 0
	while not _world.feuds.feuding.is_empty():
		days += 1
		_world.feuds._fade()
		_world.feuds._start_and_end(_world)
	assert_between(days, 200, 400, "years")
	assert_eq(_lines()[-1], "The Fenns and the Holts made peace")


func test_at_most_two_at_once() -> void:
	for pair: String in ["fenn holt", "fenn reed", "holt reed"]:
		_world.feuds.families[pair] = 0.9
	_world.feuds._start_and_end(_world)
	assert_eq(_world.feuds.feuding, ["fenn holt", "fenn reed"])


func test_they_keep_apart_get_along_worse_and_court_less() -> void:
	_feud()
	var spots: Array = [_world.entities["forest_1"], _world.entities["berry_bushes"]]
	_oskar.place = "forest_1"
	assert_eq(_world.feuds.keep_apart(_tom, spots, _world), [spots[1]])
	assert_eq(_world.feuds.keep_apart(_tom, [spots[0]], _world), [spots[0]], "nowhere else")
	assert_eq(_world.feuds.keep_apart(_jory, spots, _world), spots)
	assert_eq(_world.feuds.warmth(_tom, _oskar), 0.5)
	assert_eq(_world.feuds.extra_for_courting(_tom, _oskar), 0.2)
	for villager: Villager in [_tom, _oskar]:
		villager.activity = "idle"
		villager.set_need("social", 10.0)
	_oskar.position = _tom.position + Vector2(1, 0)
	var found: Villager = _world.routine._find_partner(_tom, [_tom, _oskar], INF, _world)
	assert_null(found)
	_world.feuds.feuding.clear()
	found = _world.routine._find_partner(_tom, [_tom, _oskar], INF, _world)
	assert_eq(found, _oskar)


func test_a_broken_engagement_is_a_grudge() -> void:
	_world.relationships.set_stage("lise", "oskar", "")
	_world.relationships.set_stage("mira", "tom", "")
	_world.relationships.set_stage("oskar", "mira", "courting")
	_world.courting._part(_world.entities["mira"], _oskar, "ended", _world)
	assert_eq(_world.feuds.people, {}, "they were only courting")
	_world.relationships.set_stage("oskar", "mira", "engaged")
	_world.courting._part(_world.entities["mira"], _oskar, "ended", _world)
	assert_almost_eq(_world.feuds.people["mira oskar"], 0.6, 0.0001)


func test_kindness_a_wedding_and_the_god_make_peace() -> void:
	_feud()
	_oskar.order = {"id": "care_for", "target": "tom", "until_tick": 0, "is_own": true}
	for hour in 24:
		_world.feuds._note_care(_oskar, _world)
	assert_almost_eq(_world.feuds.families["fenn holt"], 0.5, 0.001)
	_world.feuds.on_wedding(_tom, _oskar, _world)
	assert_eq([_world.feuds.families, _world.feuds.feuding], [{}, []])
	assert_eq(_lines()[-1], "The Fenns and the Holts made peace with a wedding")


func test_it_can_flare_up_once_at_a_gathering() -> void:
	_config["feuds"]["flare_chance"] = 1.0
	_make_world()
	_feud()
	for villager: Villager in _world.entities_of("villager"):
		villager.activity = "funeral"
	_world.feuds._may_flare_up(_world)
	_world.feuds._may_flare_up(_world)
	assert_eq(_lines().slice(1), ["Hanne and Elsie quarreled at the funeral"])


func test_healers_help_their_own_and_tied_families_first() -> void:
	_world.entities["ana"].trade = "healer"
	var in_need := [_tom, _jory]
	assert_eq(
		_world.routine.work.trades._own_first(in_need, _world.entities_of("villager"), _world),
		[_jory, _tom]
	)
	_tom.ill_until = 99
	assert_eq(
		_world.routine.work.trades._own_first(in_need, _world.entities_of("villager"), _world),
		[_tom, _jory],
		"the gravely ill come first"
	)


func test_clients_see_it_and_turned_off_there_are_none() -> void:
	assert_does_not_have(Messages.villager_detail(_world, "m", "tom")["villager"], "feuds")
	_feud()
	assert_eq(Messages.villager_detail(_world, "m", "tom")["villager"]["feuds"], ["the Fenns"])
	_config["feuds"]["on"] = false
	_make_world()
	_world.feuds.add(_tom, _oskar, 1.0, _world)
	assert_eq(_world.feuds.families, {})


func test_the_dead_are_forgiven_and_it_is_all_saved() -> void:
	_world.feuds.add(_tom, _oskar, 0.6, _world)
	_feud()
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(saved), "")
	assert_eq_deep(loaded.feuds.save_state(), _world.feuds.save_state())
	saved.erase("feuds")
	var old := NewWorld.create(_config)
	assert_eq(old.restore(saved), "")
	assert_eq(old.feuds.feuding, [])
	_world.feuds.forget("tom")
	assert_eq(_world.feuds.people, {})
