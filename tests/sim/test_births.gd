extends GutTest
## Moving in together, and children (decision 0040).

const BrainLink := preload("res://brain_link.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Families := preload("res://families.gd")
const Households := preload("res://households.gd")
const Memories := preload("res://memories.gd")
const Messages := preload("res://client_messages.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Plans := preload("res://plans.gd")
const SaveStore := preload("res://save_store.gd")
const Speed := preload("res://speed.gd")
const Thoughts := preload("res://thoughts.gd")
const Traits := preload("res://traits.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_birth_saves"


class PretendBrain:
	extends BrainLink
	var got: Array[Dictionary] = []  # whole messages

	func is_open() -> bool:
		return true

	func send(type: String, body: Dictionary, tick := -1) -> void:
		var id := "sim-%d" % got.size()
		got.append({"v": 1, "type": type, "id": id, "tick": tick, "body": body})


var _config: Dictionary
var _world: World
var _brain: PretendBrain
var _listeners: Array
var _tom: Villager
var _mira: Villager
var _ana: Villager


## A child starts at the first midnight when it can.
func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["births"]["chance_per_day"] = 1.0
	_config["births"]["min_food_days"] = 0.0
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_brain = PretendBrain.new()
	_listeners = [Memories.new(_world, _brain)]
	_tom = _world.entities["tom"]
	_mira = _world.entities["mira"]
	_ana = _world.entities["ana"]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_a_child_is_expected_and_born_three_days_later() -> void:
	_run_to_midnight()
	assert_eq(_world.births.on_the_way.size(), 2, "the Holts and the Fenns have a free bed each")
	var due: int = _world.births.expected_by(_tom)["due_tick"]
	assert_eq(due, _world.tick + 3 * DAY)
	var state: Dictionary = Messages.villager_detail(_world, "x", "tom")["villager"]
	assert_eq(state["expecting"], {"partner": "mira", "due_tick": due})
	var texts := _births().map(func(b: Dictionary) -> String: return b["text"])
	assert_has(texts, "Mira and Tom are expecting a child")
	assert_eq(_births()[0]["importance"], 0.4)
	assert_true(_world.births.choose_name(_mira, _world.births.names_for(_mira, _world)[2], _world))
	var first: String = _world.births.expected_by(_tom)["name"]
	_run(3 * DAY - 1)
	assert_eq(_world.entities_of("villager").size(), 8)
	_run(1)
	assert_eq(_world.entities_of("villager").size(), 10)
	var child: Villager = _world.entities[first.to_lower()]
	assert_eq(child.name, "%s Holt" % first)
	assert_eq([child.family, child.house, child.place], ["holt", "holt_house", "holt_house"])
	assert_eq([child.age, child.birth_tick], [0.0, _world.tick])
	assert_eq(child.parents, ["mira", "tom"] as Array[String])
	assert_eq(child.traits.keys().size(), _tom.traits.size())
	assert_eq(_world.relationships.score(child, _tom), 0.5)
	assert_eq(_world.births.expected_by(_tom), {})
	var line := "%s Holt was born to Mira and Tom" % first
	assert_has(_world.chronicle.lines_since(-1, 20), line)
	var told := _births().filter(func(b: Dictionary) -> bool: return b["text"] == line)
	assert_eq([told[0]["villager_ids"], told[0]["importance"]], [["elsie", "mira", "tom"], 0.9])
	assert_eq([told[1]["villager_ids"].size(), told[1]["importance"]], [5, 0.4])
	var schemas := MessageSchemas.new()
	for message in _brain.got:
		assert_eq(schemas.check(JSON.parse_string(JSON.stringify(message))), "")
	_run(2 * DAY)
	assert_gt(child.needs["hunger"], 0.0, "someone feeds them")
	assert_eq(child.place, "holt_house")


func test_when_there_can_be_no_child() -> void:
	var births: Object = _world.births
	assert_true(births._can_start(_mira, _tom, _world))
	_mira.age = 50.0
	assert_false(births._can_start(_mira, _tom, _world), "too old")
	_mira.age = 27.0
	_mira.ill_until = 99
	assert_false(births._can_start(_mira, _tom, _world), "ill")
	_mira.ill_until = 0
	_ana.house = "holt_house"
	assert_false(births._can_start(_mira, _tom, _world), "no bed")
	_ana.house = "reed_house"
	_mira.house = "reed_house"
	assert_false(births._can_start(_mira, _tom, _world), "not living together")
	_mira.house = "holt_house"
	births._rules = _config["births"].merged({"max_villagers": 8}, true)
	assert_false(births._can_start(_mira, _tom, _world), "the village is full")
	births._rules = _config["births"].merged({"min_food_days": 3.0}, true)
	assert_true(births._can_start(_mira, _tom, _world), "90 food is enough for 8 for 3 days")
	_world.stores._change(_world.entities["food_store"].stock, "food", -5)
	assert_false(births._can_start(_mira, _tom, _world), "85 isn't")


func test_the_last_place_in_the_village_goes_to_one_child() -> void:
	_config["births"]["max_villagers"] = 9
	_run_to_midnight()
	assert_eq(_world.births.on_the_way.size(), 1)


func test_names() -> void:
	_run_to_midnight()
	var births: Object = _world.births
	var offered: Array = births.names_for(_tom, _world)
	assert_eq(offered.size(), 10)
	assert_eq(births.names_for(_mira, _world), offered, "the same for both")
	assert_eq(births.names_for(_ana, _world), [])
	assert_false(births.choose_name(_tom, "Zog", _world))
	assert_true(births.choose_name(_tom, offered[0], _world))
	assert_eq(births.names_for(_mira, _world), [], "it has one now")
	assert_does_not_have(births._free_names(births.on_the_way[0], _world), offered[0])
	births.on_the_way[1]["name"] = ""
	var other: String = births._free_names(births.on_the_way[1], _world)[0]
	_run(3 * DAY)
	assert_has(_world.entities, other.to_lower(), "without an answer it gets the first one")


func test_a_child_comes_also_if_the_parents_die() -> void:
	_run_to_midnight()
	var child: Dictionary = _world.births.expected_by(_tom)
	child["name"] = "Wren"
	for one: Villager in [_tom, _mira]:
		_world.deaths.die(one, "old_age", _world)
	_run(3 * DAY)
	var wren: Villager = _world.entities["wren"]
	assert_eq(wren.name, "Wren Holt")
	assert_has(_world.entities, wren.house)
	assert_eq(
		Families.kin(wren, _world).filter(func(k: Dictionary) -> bool: return "dead" in k).size(), 2
	)


func test_morning_plans_ask_for_the_name() -> void:
	var thoughts := Thoughts.new(_brain, _config)
	_listeners.append_array([thoughts, Plans.new(_world, thoughts)])
	_run_to_midnight()
	_brain.got.clear()
	_run(7 * 60)
	var asked := {}
	for message in _brain.got:
		if message["type"] == "thought_request":
			asked[message["body"]["villager"]["id"]] = message
	var body: Dictionary = asked["tom"]["body"]
	assert_eq(MessageSchemas.new().check(JSON.parse_string(JSON.stringify(asked["tom"]))), "")
	assert_does_not_have(asked["ana"]["body"], "name_child")
	var name: String = body["name_child"]["names"][3]
	var answer := {"re": body["request_id"], "villager_id": "tom", "status": "ok"}
	answer.merge({"action": "go_to", "target": "well", "reason": "A day off.", "child_name": name})
	_brain.received.emit(_world, "action_response", answer)
	assert_eq(_world.births.expected_by(_mira)["name"], name)


func test_a_couple_moves_in_together_with_the_child() -> void:
	_no_births()
	_world.relationships.set_stage("mira", "tom", "")
	_world.relationships.set_stage("ana", "tom", "married")
	Households.move_in(_ana, _tom, true, _world)
	# Ana, Tom and Elsie, with Jory in the one house and Mira in the other.
	assert_eq(_ana.house, _tom.house)
	assert_eq(_world.entities["elsie"].house, _tom.house, "along with her parent")
	assert_eq(_world.entities["jory"].house, "reed_house", "grown up, so they stay")
	assert_eq(_mira.house, "holt_house")
	assert_eq(_world.requests.board, [])


func test_without_room_they_ask_for_a_house_and_move_in_when_its_there() -> void:
	_no_births()
	_fill_houses()
	_world.self_build.is_on = false
	Households.move_in(_ana, _tom, true, _world)
	assert_eq([_ana.house, _tom.house], ["reed_house", "holt_house"])
	var request: Dictionary = _world.requests.describe(_world)[0]
	assert_eq([request["building"], request["askers"].size()], ["house", 2])
	assert_true(request["can_grant"])
	Households.move_in(_ana, _tom, true, _world)
	assert_eq(_world.requests.board.size(), 1, "once")
	_world.requests.answer(request["id"], "yes", _world)
	Households.move_in(_ana, _tom, true, _world)
	assert_eq(_world.requests.board.size(), 0, "one is going up")
	var site: Place = Construction.sites(_world)[0]
	site.project = {}
	site.provides.assign(["sleep"])
	_run(60)
	assert_eq([_ana.house, _tom.house, _world.entities["elsie"].house], [site.id, site.id, site.id])


func test_a_child_born_in_a_new_house_gets_the_older_parents_name() -> void:
	_world.relationships.set_stage("mira", "tom", "")
	_world.relationships.set_stage("ana", "tom", "married")
	var house := Construction.begin("house", Vector2(-5, -20), _world)
	house.project = {}
	for one: Villager in [_ana, _tom]:
		one.house = house.id
	assert_eq(_world.births._whose_name(_ana, _tom, _world), _ana)
	_ana.house = "holt_house"
	_tom.house = "holt_house"
	assert_eq(_world.births._whose_name(_ana, _tom, _world), _tom, "a Holt in the Holt house")


func test_snapshots_list_the_houses() -> void:
	var snapshot := Messages.snapshot(_world, Speed.new(_config["seconds_per_tick"]))
	var reed := {}
	for house: Dictionary in snapshot["houses"]:
		if house["place"] == "reed_house":
			reed = house
	assert_eq([reed["beds"], reed["residents"]], [4, ["ana", "jory"]])
	assert_eq(snapshot["houses"].size(), 3)


func test_inherited_traits_are_the_same_after_a_save() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	for i in 200:
		var traits: Dictionary = Traits.inherit(_mira.traits, _tom.traits, dice)
		assert_eq(JSON.parse_string(JSON.stringify(traits, "", true, true)), traits)


func test_a_child_on_the_way_is_saved() -> void:
	_run_to_midnight()
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(loaded.births.save_rows(), _world.births.save_rows())
	for i in 3 * DAY:
		loaded.step()
		_world.step()
	assert_eq(loaded.entities.keys(), _world.entities.keys(), "the same children")


func _no_births() -> void:
	_config["births"]["chance_per_day"] = 0.0


## Ana and Tom are married, and every bed is taken.
func _fill_houses() -> void:
	_world.relationships.set_stage("mira", "tom", "")
	_world.relationships.set_stage("ana", "tom", "married")
	for house: String in ["fenn_house", "holt_house", "reed_house"]:
		for i in 3:
			var one: Villager = _world.spawn("villager", "%s_%d" % [house, i])
			one.name = "Guest %d" % i
			one.family = house
			one.house = house
			one.place = house
			one.position = _world.free_spot_at(house, Vector2.ZERO, one)
			one.age = 30.0


func _births() -> Array:
	return (
		_brain
		. got
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
		. filter(func(b: Dictionary) -> bool: return b.get("kind") == "birth")
	)


func _run(ticks: int) -> void:
	for i in ticks:
		_world.step()


func _run_to_midnight() -> void:
	_world.step()
	while _world.calendar.minute_of_day(_world.tick) != 0:
		_world.step()


func test_a_couple_in_a_full_house_moves_where_there_is_room_for_a_child() -> void:
	var tom: Villager = _world.entities["tom"]
	var mira: Villager = _world.entities["mira"]
	var elsie: Villager = _world.entities["elsie"]
	for id: String in ["ana", "hanne"]:
		_world.entities[id].house = "holt_house"
	assert_lt(_world.births.free_beds(_world.entities["holt_house"], _world), 1)
	Households._make_room(tom, mira, _world)
	assert_eq(tom.house, "holt_house", "no other house has room for four")
	for id: String in ["jory", "lise", "oskar"]:
		_world.entities[id].house = "fenn_house"
	Households._make_room(tom, mira, _world)
	assert_eq([tom.house, mira.house, elsie.house], ["reed_house", "reed_house", "reed_house"])
	assert_eq(_world.entities["ana"].house, "holt_house", "whoever is grown up stays")
	Households._make_room(tom, mira, _world)
	assert_eq(tom.house, "reed_house", "and there they stay")
