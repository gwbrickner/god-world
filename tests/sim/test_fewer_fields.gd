extends "board_test.gd"
## "They built like 100 fields" (#729): fewer, together at the edge, none that would lie bare for
## most of a year, and those that are too many go back to meadow.

const Farming := preload("res://farming.gd")
const Place := preload("res://place.gd")
const VillageNeeds := preload("res://village_needs.gd")

const DIR := "user://test_bare"
const LINE := "They let a field that nobody needed go back to meadow"


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _field(at: Vector2) -> Place:
	var field := Construction.begin("field", at, _world)
	field.finish(Construction.kind("field")["place"])
	_world.stores._change(_world.stores.used, "wood", 10)  # as if they had built it
	return field


func _go_to(season: int, day: int) -> void:
	_world._tick = ((season - 1) * 10 + day - 1) * DAY


func _wants_a_field() -> bool:
	return not VillageNeeds.find(["field"], _world).is_empty()


func test_none_is_started_that_cannot_be_planted_soon() -> void:
	_world.stores._change(_world.entities["food_store"].stock, "food", -40)
	for when: Array in [[1, 1, true], [1, 7, true], [1, 8, false], [2, 1, false], [3, 5, false]]:
		_go_to(when[0], when[1])
		assert_eq(_wants_a_field(), when[2], "season %d, day %d" % [when[0], when[1]])
	for when: Array in [[4, 5, false], [4, 6, true]]:
		_go_to(when[0], when[1])
		assert_eq(_wants_a_field(), when[2], "winter day %d" % when[1])


func test_one_for_every_three_in_the_first_year() -> void:
	_world.stores._change(_world.entities["food_store"].stock, "food", -40)
	var people: int = _world.entities_of("villager").size()
	assert_eq(VillageNeeds.fields_wanted(_world), ceili(people / 3.0))
	for i in ceili(people / 3.0):
		assert_true(_wants_a_field())
		_field(Vector2(-40 + 12 * i, 40))
	assert_false(_wants_a_field())


func test_they_lie_together_and_not_around_the_well() -> void:
	_stock("wood", 200)
	var well: Vector2 = _world.entities["well"].position
	var fields: Array[Place] = []
	for i in 4:
		assert_true(_world.self_build._start("field", _world.entities["food_store"], _world))
		var field := _world.entities["field_%d" % (i + 1)] as Place
		field.finish(Construction.kind("field")["place"])
		assert_gt(field.position.distance_to(well) - field.radius, 19.0)
		if i > 0:
			var beside := fields.map(
				func(other: Place) -> float: return other.position.distance_to(field.position)
			)
			assert_lt(beside.min(), 2.0 * field.radius + 6.0, "beside another one")
		fields.append(field)


func test_those_that_are_too_many_go_back_to_meadow() -> void:
	var near := _field(Vector2(16, 16))
	for i in 4:
		_field(Vector2(-40 + 12 * i, 40))
	var planted: Place = _world.entities["field_2"]
	planted.crop["state"] = Farming.PLANTED
	for field: Place in Farming.fields(_world):
		if field != planted:
			field.crop["bare"] = 38
	var wanted := VillageNeeds.fields_wanted(_world)
	assert_lt(wanted, 5)
	var wood: int = _world.stores.totals(_world).get("wood", 0)
	_go_to(2, 3)  # in spring they'd plant them
	for i in 3 * DAY:
		if Farming.fields(_world).size() < 5:
			break
		_world.step()
	assert_eq(Farming.fields(_world).size(), wanted)
	assert_does_not_have(_world.entities, near.id, "the one closest to the well goes first")
	assert_has(_world.entities, planted.id)
	assert_has(_world.chronicle.lines_since(-1, 200), LINE)
	assert_gt(_world.stores.totals(_world).get("wood", 0), wood, "its fence is good for something")


func test_after_the_harvest_the_ones_too_many_go_one_every_other_day() -> void:
	for i in 6:
		_field(Vector2(-40 + 12 * i, 40)).crop.merge({"state": Farming.RIPE, "left": 0}, true)
	var last: Place = _world.entities["field_4"]
	last.crop["left"] = 5000  # not brought in yet
	var wanted := VillageNeeds.fields_wanted(_world)
	assert_eq(wanted, 3)
	_go_to(3, 1)
	var counts := []
	for day in 8:
		for i in DAY:
			_world.step()
		counts.append(Farming.fields(_world).size())
	assert_eq(counts[0] - counts[1] + counts[1] - counts[2], 1, "never two on two days")
	assert_eq(counts[-1], wanted, "and then it's enough")
	assert_has(_world.entities, last.id, "nobody gives up what's still standing there")


func test_what_lies_bare_is_kept_in_a_save() -> void:
	_field(Vector2(-40, 40)).crop["bare"] = 12
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(loaded.entities["field_1"].crop, _world.entities["field_1"].crop)
