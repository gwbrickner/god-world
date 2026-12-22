extends GutTest
## What the god can do himself (#326).

const BrainLink := preload("res://brain_link.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Powers := preload("res://powers.gd")
const Speed := preload("res://speed.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const WINTER := 4
const BY_THE_WELL := {"x": 6, "z": 5}

var _config: Dictionary
var _world: World
var _powers: Powers


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_powers = _world.powers


func _use(power: String, more := {}) -> Dictionary:
	return _powers.use({"power": power}.merged(more), _world)


func _stock(item: String) -> int:
	return _world.stores.totals(_world).get(item, 0)


func _field(state: String) -> Place:
	var site := Construction.begin("field", Vector2(20, 20), _world)
	site.finish(Construction.kind("field")["place"])
	site.crop["state"] = state
	return site


func test_a_gift_lies_there_until_people_bring_it_to_a_store() -> void:
	var result := _use("gift_stone", {"at": BY_THE_WELL, "count": 9})
	assert_eq_deep(result, {"done": true, "text": "The god left 9 stones by the well."})
	assert_eq(_powers.gifts.size(), 1)
	var before: int = _stock("stone")
	for i in 2 * DAY:
		_world.step()
		if _powers.gifts.is_empty() and _powers._bringing.is_empty():
			break
	assert_eq(_powers.gifts, [])
	assert_gte(_stock("stone") + _world.stores.used.get("stone", 0), before + 9)
	assert_gte(_world.stores.made.get("stone", 0), 9, "the books know about it")


func test_food_from_the_god_is_nothing_to_grow_on() -> void:
	var tom: Villager = _world.entities["tom"]
	tom.position = Vector2(6, 5)
	_use("gift_food", {"at": BY_THE_WELL, "count": 5})
	assert_true(_powers.spend(tom, _world))
	assert_eq(tom.carrying, {"food": 5})
	assert_eq(_world.stores.food_today, {"crops": 0, "wild": 0, "lost": 0})


func test_many_small_gifts_are_thanked_once_a_day() -> void:
	var tom: Villager = _world.entities["tom"]
	tom.position = Vector2(6, 5)
	var before := tom.trust
	for i in 10:
		_use("gift_food", {"at": BY_THE_WELL, "count": 1})
	assert_almost_eq(tom.trust, before + 0.02, 0.001)
	_world._tick += DAY
	_use("gift_food", {"at": BY_THE_WELL, "count": 1})
	assert_almost_eq(tom.trust, before + 0.04, 0.001)


func test_the_usual_number_and_what_cannot_be_done() -> void:
	assert_true(_use("gift_food", {"at": BY_THE_WELL})["done"])
	assert_eq(_powers.gifts[0]["count"], 40)
	for wrong: Dictionary in [
		_use("gift_food"),
		_use("gift_food", {"at": {"x": 900, "z": 0}}),
		_use("gift_food", {"at": {"x": 0, "z": 0}}),  # in the well
		_use("gift_food", {"at": BY_THE_WELL, "count": 201}),
		_use("flood_everything"),
		_use("heal"),
		_use("heal", {"target": "well"}),
		_use("heal", {"target": "tom"}),  # he's fine
		_use("heal", {"target": "tom", "count": 3}),
		_use("bless_field", {"target": "well"}),
		_use("bless_building", {"target": "well"}),
	]:
		assert_false(wrong["done"])
		assert_ne(wrong["text"], "")
	assert_eq(_powers.gifts.size(), 1)


func test_who_is_near_remembers_it_and_trusts_the_god_more() -> void:
	var told := []
	_world.happened.connect(
		func(_w: World, one: Dictionary, memory: String, heard: Dictionary) -> void:
			told.append([one["kind"], memory, heard])
	)
	for villager: Villager in _world.entities_of("villager"):
		villager.position = Vector2(200, 0)
	var tom: Villager = _world.entities["tom"]
	tom.position = Vector2(8, 5)
	var ana: Villager = _world.entities["ana"]
	var trust := [tom.trust, ana.trust]
	_use("gift_wood", {"at": BY_THE_WELL})
	assert_almost_eq(tom.trust, trust[0] + 0.02, 0.0001)
	assert_eq(ana.trust, trust[1])
	assert_eq(told[0][0], "god_gift")
	assert_eq(told[0][1], "god")
	assert_eq(told[0][2].values(), [[tom]])


func test_clients_and_the_brain_know_who_fetches_a_gift() -> void:
	_use("gift_wood", {"at": {"x": 20, "z": 20}, "count": 5})
	var speed := Speed.new(_config["seconds_per_tick"])
	var thoughts := Thoughts.new(BrainLink.new(), _config)
	var said := {}
	for i in DAY:
		_world.step()
		for villager: Dictionary in Messages.snapshot(_world, speed)["villagers"]:
			said[villager["activity"]] = true
		for villager: Villager in _world.entities_of("villager"):
			if villager.is_walking() and villager.destination.is_empty():
				assert_eq(thoughts._describe(villager, _world)["place"], "on the way to a gift")
		if _powers.gifts.is_empty():
			break
	assert_has(said, "fetching a gift")


func test_clients_see_a_blessing_as_long_as_it_lasts() -> void:
	var speed := Speed.new(_config["seconds_per_tick"])
	var field := _field("growing")
	var site := Construction.begin("house", Vector2(-20, 20), _world)
	assert_does_not_have(Messages.snapshot(_world, speed)["fields"][0], "blessed")
	_use("bless_field", {"target": field.id})
	_use("bless_building", {"target": site.id})
	var snapshot := Messages.snapshot(_world, speed)
	assert_true(snapshot["fields"][0]["blessed"])
	assert_true(snapshot["projects"][0]["blessed"])
	_world._tick += DAY
	assert_does_not_have(Messages.snapshot(_world, speed)["projects"][0], "blessed")


func test_healing_sickness_a_wound_and_the_last_illness() -> void:
	var tom: Villager = _world.entities["tom"]
	for kind: String in ["sick_until", "injured_until", "ill_until"]:
		tom.set(kind, _world.tick + 5 * DAY)
		assert_true(_world.ageing.stays_home(tom), kind)
		assert_true(_use("heal", {"target": "tom"})["done"])
		assert_false(_world.ageing.stays_home(tom), kind)


func test_a_blessed_field_gives_half_as_much_again_for_one_year() -> void:
	var field := _field("ripe")
	field.crop["left"] = 100
	assert_true(_use("bless_field", {"target": field.id})["done"])
	assert_eq(field.crop["left"], 150)
	assert_false(_use("bless_field", {"target": field.id})["done"], "once is enough")
	_world.farming._grow(field.crop, WINTER, 1.0)
	assert_does_not_have(field.crop, "blessed")
	while _world.calendar.season(_world.tick) != WINTER:
		_world._tick += DAY
	assert_false(_use("bless_field", {"target": field.id})["done"], "nothing grows in winter")


func test_a_blessed_building_site_goes_up_twice_as_fast_for_a_day() -> void:
	var site := Construction.begin("house", Vector2(20, 20), _world)
	assert_eq(_powers.build_pace(site, _world), 1.0)
	assert_true(_use("bless_building", {"target": site.id})["done"])
	assert_eq(_powers.build_pace(site, _world), 2.0)
	_world._tick += DAY
	assert_eq(_powers.build_pace(site, _world), 1.0)


func test_it_is_saved_and_shown() -> void:
	_use("gift_tools", {"at": {"x": 6.2, "z": 5.1}})
	var copy := Powers.new(_config)
	copy.load_state(JSON.parse_string(JSON.stringify(_powers.save_state(), "", true, true)))
	assert_eq(copy.save_state(), _powers.save_state())
	copy.load_state({})
	assert_eq(copy.gifts, [])
	var speed := Speed.new(_config["seconds_per_tick"])
	assert_eq(Messages.snapshot(_world, speed)["gifts"][0]["item"], "tool")
	var menu: Array = Messages.world_static(_world)["powers"]
	assert_eq(menu.size(), Content.load_all("powers").size())
	var fields_only := menu.filter(func(one: Dictionary) -> bool: return one.get("on") == "field")
	assert_eq(fields_only.size(), 1)
	for power: Dictionary in menu:
		assert_eq("count" in power, power["id"].begins_with("gift_"), power["id"])
		assert_eq("reach" in power, power["needs"] == "spot", power["id"])
