extends GutTest
## Fields and farmers (decision 0042).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Farming := preload("res://farming.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Speed := preload("res://speed.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const SEASON := 10 * DAY
const DIR := "user://gut_farming_saves"

var _config: Dictionary
var _world: World
var _field: Place


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["births"]["max_villagers"] = 0
	_config["self_build"]["on"] = false  # only the fields a test puts there
	_world = _new_world()
	_field = _add_field()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_a_year_in_the_life_of_a_field() -> void:
	assert_eq(_field.crop["state"], "empty")
	_work(480)
	assert_eq(_field.crop["state"], "planted")
	assert_false(_world.farming.has_work(_field, _world), "nothing more to do in spring")
	_midnights(1, 1)
	assert_eq(_field.crop["state"], "planted")
	_midnights(2, 1)
	assert_eq(_field.crop["state"], "growing")
	for i in 10:
		_work(60)
		assert_false(_world.farming.has_work(_field, _world), "enough for today")
		_midnights(3 if i == 9 else 2, 1)
	assert_eq([_field.crop["state"], _field.crop["left"]], ["ripe", 240])
	_work(40)
	assert_eq(_field.crop["left"], 230)
	_midnights(4, 1)
	assert_eq([_field.crop["state"], _field.crop["left"]], ["empty", 0], "the rest is lost")


func test_a_crop_that_nobody_tends_gives_less() -> void:
	for days: int in [0, 5]:
		_field.crop = {"state": "growing", "minutes": 0.0, "tended": days, "left": 0}
		_midnights(3, 1)
		assert_eq(_field.crop["left"], 120 + 12 * days)


func test_a_field_not_planted_by_summer_stays_empty() -> void:
	_field.crop["minutes"] = 479.0
	_midnights(2, 1)
	assert_eq([_field.crop["state"], _field.crop["minutes"]], ["empty", 0.0])


func test_farmers_are_for_when_crops_are_needed_or_in_the_ground() -> void:
	assert_true(_world.farming.is_food_short(_world))
	assert_eq(_world.farming.farmers_needed(_world), 1)
	_stock(1000)
	assert_false(_world.farming.is_food_short(_world))
	assert_eq(_world.farming.farmers_needed(_world), 1, "for next year")
	_stock(1000)
	assert_eq(_world.farming.farmers_needed(_world), 1, "they plant every spring")
	_field.crop["state"] = "growing"
	_go_to_season(2)
	assert_eq(_world.farming.farmers_needed(_world), 1)
	for i in 3:
		_add_field().crop["state"] = "growing"
	assert_eq(_world.farming.farmers_needed(_world), 2, "one for every three")


func test_someone_gets_the_job_plants_and_brings_in_the_harvest() -> void:
	_run(DAY)
	assert_eq(_farmers().size(), 1)
	_run(DAY)
	assert_eq(_field.crop["state"], "planted")
	_run(3 * DAY)
	assert_eq(_farmers().size(), 0, "nothing to do until summer")
	_field.crop.merge({"state": "ripe", "left": 30}, true)
	_go_to_season(3)
	var made: int = _world.stores.made.get("food", 0)
	var texts := {}
	for i in 2 * DAY:
		_world.step()
		for villager: Villager in _farmers():
			if villager.task.get("id") == Farming.FARM:
				texts[Messages._farming_text(villager, _world)] = true
	assert_eq(_field.crop["left"], 0)
	assert_gte(_world.stores.made["food"] - made, 30)
	for text: String in [
		"going to the field",
		"harvesting at the field",
		"carrying 5 baskets of food to the food store"
	]:
		assert_has(texts, text)


func test_two_farmers_never_share_a_field() -> void:
	var tom: Villager = _world.entities["tom"]
	var mira: Villager = _world.entities["mira"]
	tom.task = _world.farming.task_for(tom, _world)
	assert_eq(tom.task["target"], _field.id)
	assert_eq(_world.farming.task_for(mira, _world), {})
	var other := _add_field()
	assert_eq(_world.farming.task_for(mira, _world)["target"], other.id)


func test_snapshots_list_the_fields() -> void:
	assert_eq(_snapshot()["fields"], [{"place": _field.id, "state": "empty"}])
	_field.crop.merge({"state": "ripe", "left": 12}, true)
	assert_eq(_snapshot()["fields"], [{"place": _field.id, "state": "ripe", "left": 12}])
	_world = _new_world()
	assert_does_not_have(_snapshot(), "fields")


func test_a_world_saved_in_the_middle_of_the_work_goes_on_the_same() -> void:
	_run(300)
	assert_gt(_field.crop["minutes"], 0.0)
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world))
	var copy := NewWorld.create(_config)
	assert_eq(copy.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(copy.entities[_field.id].crop, _field.crop)
	for i in DAY:
		_world.step()
		copy.step()
	assert_eq(copy.entities.keys(), _world.entities.keys())
	for id: String in _world.entities:
		assert_eq(copy.entities[id].save_state(), _world.entities[id].save_state(), id)


func test_stubble_stands_until_they_plant_again() -> void:
	var says := func() -> bool: return _snapshot()["fields"][0].get("harvested", false)
	assert_false(says.call(), "a new field has none")
	_field.crop.merge({"state": Farming.RIPE, "left": 0}, true)
	for season: int in [Farming.WINTER, Farming.WINTER, Farming.SPRING]:
		_world.farming._grow(_field.crop, season, 1.0)
		assert_true(says.call())
	_field.crop["state"] = Farming.PLANTED
	_world.farming._grow(_field.crop, Farming.SUMMER, 1.0)
	assert_false(says.call())


func test_villagers_notice_when_food_is_short_and_there_are_few_fields() -> void:
	var line := "The stores hold food for %d days, and there's only 1 field to grow more"
	line = line % floori(_world.farming.days_of_food(_world))
	assert_eq(VillageNeeds.lines(["field"], _world), [line])
	_add_field()
	assert_eq(VillageNeeds.lines(["field"], _world).size(), 1, "2 for 8 people aren't enough")
	_add_field()
	assert_eq(VillageNeeds.lines(["field"], _world), [], "one for every three")
	_world = _new_world()
	assert_string_ends_with(
		VillageNeeds.lines(["field"], _world)[0], "there's no field to grow more"
	)
	_stock(1000)  # a month's worth, but a field that isn't planted now feeds nobody next autumn
	assert_eq(VillageNeeds.lines(["field"], _world).size(), 1)
	_stock(1000)
	assert_eq(VillageNeeds.lines(["field"], _world), [])


func test_a_bigger_village_wants_more_food_in_the_stores() -> void:
	assert_eq(_world.stores.target("food", _world), 60.0)
	for i in 8:
		_world.spawn("villager", "extra_%d" % i)
	assert_eq(_world.stores.target("food", _world), 120.0)
	assert_eq(_world.stores.target("wood", _world), 40.0)
	assert_eq(_world.stores.target("feathers", _world), 0.0)


func _new_world() -> World:
	var world := NewWorld.create(_config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _add_field() -> Place:
	var site := Construction.find_site("field", null, _world)
	var field := Construction.begin("field", site, _world)
	field.finish(Construction.kind("field")["place"])
	return field


func _stock(food: int) -> void:
	_world.stores._change(_world.entities["food_store"].stock, "food", food)


func _farmers() -> Array:
	return _world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.job == "farmer"
	)


func _snapshot() -> Dictionary:
	return Messages.snapshot(_world, Speed.new(_config["seconds_per_tick"]))


## Minutes of work by Tom, standing at the field without a tool.
func _work(minutes: int) -> void:
	var tom: Villager = _world.entities["tom"]
	var task := {}
	for i in minutes:
		_world.farming._work_a_minute(tom, task, _field, _world)


func _midnights(season: int, count: int) -> void:
	for i in count:
		_world.farming._grow(_field.crop, season, _world.techs.farming_harvest())


func _go_to_season(season: int) -> void:
	while _world.calendar.season(_world.tick) != season:
		_world._tick += DAY


func _run(minutes: int) -> void:
	for i in minutes:
		_world.step()


func test_known_techs_make_a_bigger_harvest() -> void:
	_world.techs.known["crop_rotation"] = 1
	_field.crop = {"state": "growing", "minutes": 0.0, "tended": 10, "left": 0}
	_midnights(3, 1)
	assert_eq(_field.crop["left"], 288, "240 and a fifth")


## An autumn in which this share of a normal harvest came in, from this many fields.
func _autumn(share: float, fields: int) -> void:
	_world.farming.load_seed(
		_world.farming.save_seed().merged(
			{"ripe": fields, "normal": 240 * fields, "harvested": roundi(240 * fields * share)},
			true
		)
	)
	_world._tick = 30 * 1440 - _world.calendar.minute_of_day(0)  # winter begins
	_world.farming.step(_world)


func test_a_poor_harvest_leaves_seed_for_fewer_fields() -> void:
	_autumn(0.6, 4)
	assert_eq(_world.farming.fields_with_seed, -1, "enough")
	_autumn(0.25, 4)
	assert_eq(_world.farming.fields_with_seed, 2)
	_autumn(0.0, 4)
	assert_eq(_world.farming.fields_with_seed, 1, "never none")
	assert_has(
		_world.chronicle.lines_since(-1, 100),
		"The harvest was poor, and left seed for only 1 field"
	)
	_autumn(0.0, 1)
	assert_eq(_world.farming.fields_with_seed, -1, "wild seed after two bad years")
	_autumn(0.1, 4)
	assert_eq(_world.farming.fields_with_seed, 1, "and it can start again")
	_autumn(0.9, 1)
	assert_eq(_world.farming.fields_with_seed, -1)


func test_only_fields_with_seed_are_planted() -> void:
	_world.farming.fields_with_seed = 1
	var other := _add_field()
	_world._tick = 0
	assert_true(_world.farming.has_work(_field, _world))
	_field.crop["minutes"] = 5.0
	assert_true(_world.farming.has_work(_field, _world), "begun")
	assert_false(_world.farming.has_work(other, _world), "no seed for this one")
	_field.crop["minutes"] = 0.0
	_field.crop["state"] = "planted"
	assert_false(_world.farming.has_work(other, _world))


func test_without_the_seed_rule_a_poor_harvest_changes_nothing() -> void:
	_world.farming._seed_rules = _world.farming._seed_rules.merged({"on": false}, true)
	_autumn(0.0, 4)
	assert_eq(_world.farming.fields_with_seed, -1)


func test_what_is_harvested_is_counted_until_winter() -> void:
	_field.crop = {"state": "growing", "minutes": 0.0, "tended": 10, "left": 0}
	_world._tick = 20 * 1440 - _world.calendar.minute_of_day(0)
	_world.farming.step(_world)
	var seed_state: Dictionary = _world.farming.save_seed()
	assert_eq([seed_state["ripe"], seed_state["normal"], seed_state["harvested"]], [1, 240, 0])
	_work(40)
	assert_eq(_world.farming.save_seed()["harvested"], 10)
	_world._tick = 30 * 1440 - _world.calendar.minute_of_day(0)
	_world.farming.step(_world)
	assert_eq(_world.farming.save_seed()["ripe"], 0)
	assert_eq(_world.farming.fields_with_seed, 1)
