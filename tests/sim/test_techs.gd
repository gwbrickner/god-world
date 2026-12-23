extends GutTest
## The tech tree (#310): learning by doing, need pressure, scholars, unlocks and effects.

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Eras := preload("res://eras.gd")
const Gathering := preload("res://gathering.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Techs := preload("res://techs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _world: World
var _oskar: Villager


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_oskar = _world.entities["oskar"]


## Someone works at this job for this many minutes, through the end of an hour.
func _work(job: String, minutes: int) -> void:
	_oskar.job = job
	_oskar.activity = "work"
	_oskar.task = {"id": Gathering.GATHER}
	_world._tick = 60 - minutes
	for i in minutes:
		_world._tick += 1
		_world.techs.step(_world)


func _chop(minutes: int) -> void:
	_work("woodcutter", minutes)


func _progress(id: String) -> float:
	return _world.techs.progress.get(id, 0.0)


func test_clients_hear_what_a_tech_makes_possible_and_which_are_key() -> void:
	assert_eq(Techs.unlocks("carpentry").slice(0, 1), ["A builder works faster"])
	assert_has(Techs.unlocks("plough"), "Bigger harvests")
	var baking: String = ""
	for building: Dictionary in Construction.all_kinds():
		if not building.get("requires_tech", []).is_empty():
			baking = building["requires_tech"][0]
			assert_has(Techs.unlocks(baking), "Building: %s" % building["label"])
	assert_ne(baking, "")
	for id: String in Techs.all_techs():
		assert_lt(Techs.unlocks(id).size(), 11, id)
	_world.techs.known["masonry"] = 5
	var message := Messages.techs(_world)
	assert_eq(message["key"], {"known": 1, "all": 8})
	assert_true(message["known"][0]["key"])
	for tech: Dictionary in message["learnable"]:
		assert_ne(tech["line"], "")
		assert_eq("key" in tech, tech["id"] in Eras.all()["medieval"]["key_techs"])


func test_an_hour_of_work_is_a_point_for_what_the_job_can_learn_now() -> void:
	_work("gatherer", 60)
	# Weaving and tanning list gatherers and no need; markets need the wheel and counting first.
	assert_eq([_progress("weaving"), _progress("tanning")], [1.0, 1.0])
	assert_eq(_progress("markets"), 0.0)
	assert_eq(_progress("pottery"), 0.0, "no stonecutter worked")


func test_part_of_an_hour_counts_its_part_and_nothing_is_added_before_the_hour() -> void:
	_oskar.job = "gatherer"
	_oskar.activity = "work"
	_oskar.task = {"id": Gathering.GATHER}
	_world._tick = 0
	for i in 59:
		_world._tick += 1
		_world.techs.step(_world)
	assert_eq(_world.techs.progress, {}, "worked out hourly")
	_oskar.activity = "idle"
	_world._tick += 1
	_world.techs.step(_world)
	assert_eq(_progress("weaving"), snappedf(59.0 / 60.0, Techs.STEP))


func test_a_need_the_village_has_counts_more() -> void:
	# A new village lacks a home for its married couples once Tom lives apart, among other things.
	_world.entities["tom"].house = "fenn_house"
	assert_has(Techs.pressing_needs(_world), "houses")
	_work("gatherer", 60)
	assert_eq(_progress("thatching"), 1.5, "thatching is for houses")
	assert_eq(_progress("weaving"), 1.0, "weaving is for no need")


func test_at_its_cost_it_is_known_with_a_line_and_a_history_entry() -> void:
	_world.techs.progress["charcoal"] = Techs.tech("charcoal")["cost"] - 0.5
	_chop(60)
	assert_eq(_world.techs.known, {"charcoal": 60})
	assert_false("charcoal" in _world.techs.progress)
	assert_has(_world.chronicle.lines_since(-1, 10), "The Fenns worked out charcoal")
	var entry: Dictionary = _world.chronicle.history[-1]
	assert_eq([entry["tick"], entry["kind"], entry["villager_ids"]], [60, "tech", []])
	assert_eq(entry["text"], "The Fenns worked out charcoal")
	_chop(60)
	assert_eq(_world.techs.known, {"charcoal": 60}, "learned once")


func test_what_needs_a_tech_waits_for_it() -> void:
	assert_does_not_have(Techs.all_techs().keys(), "nothing")
	assert_true(_world.techs.learnable().has("charcoal"))
	assert_false(_world.techs.learnable().has("smelting"), "needs charcoal and a kiln")
	assert_does_not_have(Construction.known(_world), "bakery")
	assert_eq(Construction.problem_with("bakery", null, _world), "nobody knows how to build that")
	var menu := Construction.menu_entry({"id": Construction.BUILD, "hint": ""}, _world)
	assert_false(menu["targets"].any(func(t: Dictionary) -> bool: return t["id"] == "bakery"))
	for id: String in ["crop_rotation", "carpentry", "the_wheel", "milling"]:
		_world.techs.known[id] = 1
	assert_has(Construction.known(_world), "bakery")
	assert_eq(Construction.problem_with("bakery", null, _world), "")


func test_effects_multiply_and_stack() -> void:
	assert_eq(
		[
			_world.techs.farming_harvest(),
			_world.techs.spoil_factor(),
			_world.techs.work_speed("builder")
		],
		[1.0, 1.0, 1.0]
	)
	for id: String in ["crop_rotation", "irrigation", "smoking", "salting", "carpentry"]:
		_world.techs.known[id] = 1
	assert_almost_eq(_world.techs.farming_harvest(), 1.2 * 1.2, 0.000001)
	assert_almost_eq(_world.techs.spoil_factor(), 0.7 * 0.8, 0.000001)
	assert_eq(_world.techs.work_speed("builder"), 1.1)
	assert_eq(_world.techs.work_speed("woodcutter"), 1.0)
	_world.techs.known["iron_tools"] = 1
	assert_eq(_world.techs.work_speed("woodcutter"), 1.2)


func test_known_techs_change_the_work_pace() -> void:
	var tom: Villager = _world.entities["tom"]
	tom.job = "builder"
	var before: float = _world.routine.work_pace(tom, _world)
	_world.techs.known["carpentry"] = 1
	var pace: float = _world.routine.work_pace(tom, _world)
	assert_almost_eq(pace, before * 1.1, 0.0005)
	assert_eq(pace * 1024.0, roundf(pace * 1024.0), "so that minutes of it add up exactly")


func test_a_scholar_adds_to_the_tech_closest_to_done_or_to_what_the_idea_leads_to() -> void:
	var half: float = Techs.tech("pottery")["cost"] / 2.0
	_world.techs.progress["pottery"] = half
	_world.techs.progress["masonry"] = 120.0  # a small part of it
	_world.techs.add_scholar_points(_world)
	assert_eq(_progress("pottery"), half + 40.0)
	assert_true(_world.techs.takes_idea("masonry", _world))
	_world.techs.add_idea("masonry", _world)
	assert_eq(_progress("masonry"), 240.0)
	assert_false(_world.techs.takes_idea("masonry", _world), "one a season")
	_world._tick += 10 * 1440
	assert_true(_world.techs.takes_idea("masonry", _world))
	assert_eq(_world.techs.first_missing("windmill"), "carpentry", "for the wheel, for milling")
	_world.techs.add_idea("windmill", _world)
	assert_eq(_progress("carpentry"), 120.0)
	assert_eq(_progress("windmill"), 0.0)
	_world.techs.known["masonry"] = 1
	assert_false(_world.techs.takes_idea("masonry", _world), "they know it")
	assert_false(_world.techs.takes_idea("", _world))


func test_clients_get_what_is_known_and_what_can_be_learned() -> void:
	_world.techs.known["pottery"] = 30
	_world.techs.known["charcoal"] = 20
	_world.techs.progress["kiln"] = 12.5
	var body := Messages.techs(_world)
	assert_eq(
		body["known"].map(func(t: Dictionary) -> String: return t["id"]), ["charcoal", "pottery"]
	)
	assert_eq(body["known"][1]["tick"], 30)
	var is_kiln := func(t: Dictionary) -> bool: return t["id"] == "kiln"
	var kiln: Dictionary = body["learnable"].filter(is_kiln)[0]
	assert_eq([kiln["label"], kiln["progress"]], ["Kiln", 12.5])
	assert_eq(kiln["cost"], Techs.tech("kiln")["cost"])
	assert_false(body["learnable"].any(func(t: Dictionary) -> bool: return t["id"] == "pottery"))


func test_a_save_in_the_middle_of_an_hour_keeps_its_work() -> void:
	_world.techs.progress["kiln"] = 12.5
	_work("gatherer", 60)
	for i in 30:
		_world._tick += 1
		_world.techs.step(_world)
	var rows: Array = JSON.parse_string(JSON.stringify(_world.techs.save_rows(), "", true, true))
	var loaded := Techs.new(Content.load_object("config", "world"))
	loaded.load_rows(rows)
	assert_eq(loaded.save_rows(), _world.techs.save_rows())
	_oskar.activity = "idle"
	_world._tick += 30
	loaded.step(_world)
	assert_eq(loaded.progress["weaving"], 1.5)
