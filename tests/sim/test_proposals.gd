extends GutTest
## Buildings that villagers ask for in their morning plan (decision 0031).

const BrainLink := preload("res://brain_link.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Memories := preload("res://memories.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Plans := preload("res://plans.gd")
const Speed := preload("res://speed.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const REASON := "We have nowhere to put the logs."


class PretendBrain:
	extends BrainLink
	var got: Array[Dictionary] = []

	func is_open() -> bool:
		return true

	func send(type: String, body: Dictionary, _tick := -1) -> void:
		got.append({"type": type, "body": body})

	func request_of(villager_id: String) -> Dictionary:
		var found := {}  # the latest
		for message in got:
			if message["type"] != "thought_request":
				continue
			if message["body"]["villager"]["id"] == villager_id:
				found = message["body"]
		return found


var _world: World
var _brain: PretendBrain
var _listeners: Array


func before_each() -> void:
	_start(100)  # so everyone's plan can ask


## A new world on its first morning.
func _start(offers_per_day: int) -> void:
	var config := Content.load_object("config", "world")
	config["proposals"]["offers_per_day"] = offers_per_day
	config["proposals"]["max_open"] = 3
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_brain = PretendBrain.new()
	_listeners = [
		Plans.new(_world, Thoughts.new(_brain, config)),
		Memories.new(_world, _brain, config["memory_importance"]),
	]
	_world.step()


func _villager(id: String) -> Villager:
	return _world.entities[id]


## Answers this morning's plan of a villager, with a building in it.
func _ask(id: String, building := "storehouse", near: Variant = "forest_1") -> void:
	var request := _brain.request_of(id)
	var body := {"re": request["request_id"], "villager_id": id, "status": "ok"}
	body.merge({"action": "go_to", "target": "well", "reason": "I feel like it."})
	body["propose"] = {"building": building, "near": near, "reason": REASON}
	_brain.received.emit(_world, "action_response", body)


func _open() -> Array:
	var snapshot := Messages.snapshot(_world, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	return snapshot.get("proposals", [])


func _memories() -> Array:
	return (
		_brain
		. got
		. filter(func(m: Dictionary) -> bool: return m["type"] == "memory_event")
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
		. filter(func(b: Dictionary) -> bool: return b["kind"] == "god")
		. map(func(b: Dictionary) -> Array: return [b["villager_ids"], b["text"]])
	)


func test_a_plan_request_says_what_they_can_ask_for() -> void:
	var offer: Dictionary = _brain.request_of("mira")["proposals"]
	var ids: Array = offer["buildings"].map(func(b: Dictionary) -> String: return b["id"])
	assert_eq(ids, ["drying_rack", "house", "storehouse", "workshop"])
	assert_has(offer["near"], {"id": "forest_1", "label": "The forest"})
	assert_string_contains(offer["buildings"][2]["detail"], "2 builders, 30 wood")


func test_one_from_a_plan_reaches_the_clients() -> void:
	assert_eq(_open(), [])
	_ask("mira")
	var expected := {
		"id": "proposal-mira-0",
		"villager_id": "mira",
		"name": "Mira Holt",
		"building": "storehouse",
		"label": "storehouse",
		"near": "forest_1",
		"near_label": "The forest",
		"reason": REASON,
		"detail": "2 builders, 30 wood, 10 stone, about 1 work day",
	}
	assert_eq_deep(_open(), [expected])
	assert_eq(_villager("mira").goals.size(), 1, "the plan itself still counts")


func test_the_sim_checks_what_they_ask_for() -> void:
	_ask("mira", "bakery")
	_ask("tom", "castle")
	_ask("ana", "house", "moon")
	assert_eq(_open(), [])
	_ask("jory", "house", null)
	assert_does_not_have(_open()[0], "near_label")
	_ask("lise", "house")
	assert_eq(_open().size(), 1, "someone already asks for a house")


func test_only_a_few_can_be_open() -> void:
	_ask("mira", "house")
	_ask("tom", "storehouse")
	_ask("ana", "workshop")
	_ask("jory", "drying_rack")
	assert_eq(_open().size(), 3)
	assert_eq(_world.proposals.offer(_villager("jory"), _world), {})


func test_someone_with_an_open_one_can_not_ask_again() -> void:
	_ask("mira")
	for i in DAY:
		_world.step()
	assert_does_not_have(_brain.request_of("mira"), "proposals")
	assert_has(_brain.request_of("tom"), "proposals")


func test_approving_makes_a_site_with_builders() -> void:
	_ask("mira")
	_world.proposals.answer("proposal-mira-0", true, _world)
	assert_eq(_open(), [])
	assert_eq(Construction.sites(_world).size(), 1)
	assert_eq(_memories(), [[["mira"], "The god approved my storehouse"]])
	_world.step()
	var builders := _world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.job == "builder"
	)
	assert_eq(builders.size(), 2, "the same morning")
	_world.proposals.answer("proposal-mira-0", true, _world)
	assert_eq(Construction.sites(_world).size(), 1, "a second click does nothing")


func test_turning_one_down_is_remembered() -> void:
	_ask("mira")
	_world.proposals.answer("proposal-mira-0", false, _world)
	assert_eq(_open(), [])
	assert_eq(Construction.sites(_world), [])
	assert_eq(_memories(), [[["mira"], "The god turned down my storehouse"]])


func test_an_unanswered_one_closes_after_a_few_days() -> void:
	_ask("mira")
	while _world.calendar.days_elapsed(_world.tick) < 3:
		assert_eq(_open().size(), 1)
		for i in 60:
			_world.step()
	assert_eq(_open(), [])
	assert_eq(_memories(), [])


func test_one_that_makes_no_sense_anymore_closes() -> void:
	_ask("mira")
	var spot := Construction.find_site("storehouse", null, _world)
	Construction.begin("storehouse", spot, _world)  # Graeson ordered one himself
	_world.proposals.answer("proposal-mira-0", true, _world)
	assert_eq(Construction.sites(_world).size(), 1)
	_ask("mira", "house", "well")
	assert_eq(_open().size(), 0, "her plan was answered already")


func test_it_closes_by_itself_within_the_hour() -> void:
	_ask("mira")
	var spot := Construction.find_site("storehouse", null, _world)
	Construction.begin("storehouse", spot, _world)
	for i in 60:
		_world.step()
	assert_eq(_villager("mira").proposal, {})


func test_an_open_one_survives_a_save() -> void:
	_ask("mira")
	var mira := _villager("mira")
	var state: Dictionary = JSON.parse_string(JSON.stringify(mira.save_state(), "", true, true))
	var loaded: Villager = _world.spawn("villager", "loaded")
	loaded.load_state(state)
	assert_eq(loaded.save_state(), mira.save_state())
	state.erase("proposal")
	loaded.load_state(state)
	assert_eq(loaded.proposal, {})


func _needs() -> Array:
	return _world.proposals.offer(_villager("tom"), _world).get("village_needs", [])


func _stock(item: String, count: int) -> void:
	_world.entities["food_store"].stock[item] = count


func _finish(building: String) -> void:
	var spot := Construction.find_site(building, _world.entities["forest_1"], _world)
	Construction.begin(building, spot, _world).finish(Construction.kind(building)["place"])


## Who could ask in the last plan they made.
func _offered() -> Array:
	var ids: Array = _world.entities_of("villager").map(func(v: Villager) -> String: return v.id)
	return ids.filter(func(id: String) -> bool: return "proposals" in _brain.request_of(id))


func test_the_adults_take_turns_one_a_morning() -> void:
	_start(1)
	var had_one := []
	var adults: Array = _world.entities_of("villager").filter(_world.routine.work.is_worker)
	for day in adults.size():
		assert_eq(_offered().size(), 1, "day %d" % day)
		had_one.append_array(_offered())
		for i in DAY:
			_world.step()
	had_one.sort()
	assert_eq(had_one, adults.map(func(v: Villager) -> String: return v.id))
	assert_eq(_offered(), [had_one[0]], "and then from the start")


func test_three_a_morning_are_three_different_ones() -> void:
	_start(3)
	var first := _offered()
	for i in DAY:
		_world.step()
	var second := _offered()
	assert_eq(first.size(), 3)
	assert_eq(second.size(), 3)
	for id: String in second:
		assert_does_not_have(first, id)


func test_children_and_elders_get_no_offer() -> void:
	_villager("tom").age = 8
	assert_eq(_world.proposals.offer(_villager("tom"), _world), {})
	assert_ne(_world.proposals.offer(_villager("ana"), _world), {})


func test_no_offer_when_the_village_lacks_nothing() -> void:
	for building: String in ["drying_rack", "house", "storehouse", "workshop"]:
		_finish(building)
	assert_eq(_world.proposals.offer(_villager("tom"), _world), {})


func test_the_offer_says_what_the_village_lacks() -> void:
	_stock("wood", 156)
	_stock("stone", 74)  # the quarry is close by
	assert_eq(
		_needs(),
		[
			"Food in the stores spoils, and there's no drying rack",
			"Every house has a family in it, and none is free",
			(
				"There are plenty of logs (156), but the nearest store, the food store, "
				+ "is a long walk from the forest"
			),
			"There's no workshop, so nobody can make tools",
		]
	)


func test_a_need_goes_once_the_building_is_there() -> void:
	_stock("wood", 156)
	for building: String in ["drying_rack", "house", "storehouse", "workshop"]:
		_finish(building)
	assert_eq(_needs(), [])


func test_only_what_is_true_and_can_be_asked_for_is_a_need() -> void:
	_stock("wood", 30)  # less than the village wants
	_world.entities["food_store"].stock.erase("food")
	_ask("mira", "workshop", null)
	assert_eq(_needs(), ["Every house has a family in it, and none is free"])
