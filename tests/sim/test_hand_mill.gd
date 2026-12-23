extends "board_test.gd"
## The hand mill that Mira asked for (#708): ground grain goes further, and who works with one
## every day learns milling sooner.

const BuildingEffects := preload("res://building_effects.gd")
const IdeaWords := preload("res://idea_words.gd")
const Looks := preload("res://looks.gd")
const Place := preload("res://place.gd")
const Techs := preload("res://techs.gd")
const VillageNeeds := preload("res://village_needs.gd")

const MORE := 1.1


func _finished(building: String, near := Vector2(25, 25)) -> Place:
	var place := Construction.begin(building, near, _world)
	place.finish(Construction.kind(building)["place"])
	return place


func test_a_harvest_is_more_while_one_stands() -> void:
	var before: float = _world.farming.harvest_share(_world)
	var site := Construction.begin("hand_mill", Vector2(25, 25), _world)
	assert_eq(_world.farming.harvest_share(_world), before, "not while it's being built")
	site.finish(Construction.kind("hand_mill")["place"])
	assert_almost_eq(_world.farming.harvest_share(_world), before * MORE, 0.0001)
	_finished("hand_mill", Vector2(-25, 25))
	assert_almost_eq(
		_world.farming.harvest_share(_world), before * MORE, 0.0001, "a second adds none"
	)


func test_it_teaches_milling_also_before_they_could_learn_it() -> void:
	assert_does_not_have(_world.techs.learnable(), "milling")
	_finished("hand_mill")
	for i in 3 * DAY:
		_world.step()
	assert_almost_eq(_world.techs.progress.get("milling", 0.0), 3.0, 0.01, "an hour's worth a day")
	_world.techs.progress["milling"] = Techs.tech("milling")["cost"] * 2.0
	BuildingEffects.teach(_at_midnight())
	assert_false(_world.techs.knows("milling"), "not without what comes before it")
	for id: String in Techs.tech("milling")["requires"]:
		_world.techs.known[id] = 1
	BuildingEffects.teach(_at_midnight())
	assert_true(_world.techs.knows("milling"), "and then all of it counts")


func _at_midnight() -> World:
	while _world.calendar.minute_of_day(_world.tick) != 0:
		_world.tick += 1
	return _world


func test_a_village_with_fields_lacks_one() -> void:
	_use_up_food()
	var lines := func() -> Array: return VillageNeeds.lines(["hand_mill"], _world)
	assert_eq(lines.call(), [], "nothing to grind")
	_finished("field")
	assert_eq(
		lines.call(), ["Grain is ground by hand between two stones, and there's no hand mill"]
	)
	_finished("hand_mill", Vector2(-25, 25))
	assert_eq(lines.call(), [])


func test_keeping_food_comes_before_it() -> void:
	_use_up_food()
	_finished("field")
	var wants := VillageNeeds.find(["hand_mill", "drying_rack"], _world).map(
		func(need: Dictionary) -> String: return need["building"]
	)
	assert_eq(wants, ["drying_rack", "hand_mill"])


func test_who_stops_by_turns_the_stone() -> void:
	var tom := _villager("tom")
	var mill := _finished("hand_mill")
	tom.activity = "wander"
	tom.place = mill.id
	assert_eq(Looks._busy_with(tom, _world), "craft")


func test_an_idea_for_one_leads_to_it() -> void:
	var why := "It would ease the toil of grinding the harvested grain into flour for the bakery."
	assert_eq(IdeaWords.building_for("Stone grinder for grain", why), "hand_mill")


func test_a_save_has_it() -> void:
	_finished("hand_mill")
	for i in DAY:
		_world.step()
	var store := SaveStore.new("user://test_hand_mill")
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(loaded.techs.progress, _world.techs.progress)
	assert_eq(loaded.farming.harvest_share(loaded), _world.farming.harvest_share(_world))
