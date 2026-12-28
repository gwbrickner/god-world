extends GutTest
## How lives end, and what the village does then (decisions 0039 and 0040).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Deaths := preload("res://deaths.gd")
const Families := preload("res://families.gd")
const Memories := preload("res://memories.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Speed := preload("res://speed.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")
const BrainLink := preload("res://brain_link.gd")

const DAY := 1440
const DIR := "user://gut_death_saves"


class PretendBrain:
	extends BrainLink
	var got: Array[Dictionary] = []

	func is_open() -> bool:
		return true

	func send(type: String, body: Dictionary, _tick := -1) -> void:
		got.append(body.merged({"type": type}))


var _config: Dictionary
var _world: World
var _brain: PretendBrain
var _memories: Memories
var _hanne: Villager
var _tom: Villager
var _elsie: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world")
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_brain = PretendBrain.new()
	_memories = Memories.new(_world, _brain)
	_hanne = _world.entities["hanne"]
	_tom = _world.entities["tom"]
	_elsie = _world.entities["elsie"]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_days_without_food_make_them_sick_and_then_kill() -> void:
	_no_food()
	_tom.set_need("hunger", 0.0)
	_world.step()
	var since := _tom.starving_since
	assert_eq(since, _world.tick)
	_run_hungry(3 * DAY - 1)
	assert_false(_tom.is_starving)
	_run_hungry(1)
	assert_true(_tom.is_starving)
	var state: Dictionary = Messages.villager_detail(_world, "x", "tom")["villager"]
	assert_eq(state["health"], "starving")
	assert_eq(_world.requests.board.size(), 1)
	var request: Dictionary = _world.requests.describe(_world)[0]
	assert_eq([request["kind"], request["title"]], ["help", "Food for Tom Holt"])
	assert_eq([request["can_grant"], request.has("issue_text")], [false, false])
	_run_hungry(DAY - 1)
	assert_has(_world.entities, "tom")
	_run_hungry(1)
	assert_does_not_have(_world.entities, "tom")
	assert_eq(_world.deaths.dead[0]["cause"], "hunger")
	assert_eq(_world.requests.board, [])


func test_eating_in_time_ends_it() -> void:
	_no_food()
	_tom.set_need("hunger", 0.0)
	_world.step()
	_run_hungry(3 * DAY + 60)
	assert_true(_tom.is_starving)
	_world.stores.make(_hanne, "food", 20)
	_hanne.place = "food_store"
	_world.stores.put(_hanne, "food", 20, _world)
	while _world.is_bedtime():
		_world.step()
	for i in 120:
		_world.step()
	assert_gt(_tom.needs["hunger"], 50.0, "someone brought it to their bed")
	assert_eq([_tom.is_starving, _tom.starving_since], [false, -1])
	assert_eq(_world.requests.board, [])


func test_a_famine_ends_when_food_grows_back() -> void:
	_no_food(false)
	for villager: Villager in _world.entities_of("villager"):
		villager.set_need("hunger", 0.0)
	_run(3 * DAY + 60)
	for villager: Villager in _world.entities_of("villager"):
		assert_true(villager.is_starving, villager.id)
	var home: Vector2 = _world.entities["fishing_spot"].position
	for i in 10:  # the fish come back
		var way := home.angle() + (i - 5) * 0.05
		_world.wilds.add("fish", Vector2.from_angle(way) * (_world.island_radius + 5.0), 0, _world)
	_world.wilds.harvest.recount(_world)
	var has_foraged := false
	for i in 20 * 60:
		_world.step()
		has_foraged = has_foraged or (_tom.is_starving and _tom.activity == "forage")
	assert_true(has_foraged)
	assert_eq(_world.deaths.dead, [])
	for villager: Villager in _world.entities_of("villager"):
		assert_false(villager.is_starving, villager.id)
	assert_eq(_world.requests.board, [], "nobody needs help anymore")


func test_a_hungry_hour_kills_nobody() -> void:
	_tom.set_need("hunger", 0.0)
	_world.step()
	_tom.set_need("hunger", 5.0)
	_world.step()
	assert_eq(_tom.starving_since, -1)


func test_what_is_left_when_someone_dies() -> void:
	var before := _world.stores.totals(_world).duplicate()
	_world.stores.make(_hanne, "wood", 3)
	_tom.goals = [{"id": "talk_to", "target": "hanne", "is_reached": false}]
	_world.entities["mira"].order = {"id": "go_to_villager", "target": "hanne", "until_tick": 0}
	_world.requests._post(_hanne, "idea", "A windmill", "To grind.", _world)
	_world.requests._post(_tom, "idea", "A bridge", "To cross.", _world)
	_world.requests.back(_hanne, "request-2")
	_die(_hanne)
	assert_does_not_have(_world.entities, "hanne")
	assert_eq(_world.stores.totals(_world)["wood"], before.get("wood", 0) + 3)
	assert_eq(_tom.goals, [])
	assert_eq(_world.entities["mira"].order, {})
	assert_eq(_world.requests.board.size(), 1)
	assert_eq(_world.requests.board[0]["askers"].size(), 1)
	var one := _world.deaths.find("hanne")
	assert_eq([one["name"], one["age"], one["cause"]], ["Hanne Fenn", 62, "old_age"])
	var lines: Array = _world.chronicle.lines_since(-1, 5)
	assert_eq(lines[-2], "Hanne Fenn died of old age at 62")
	assert_eq(lines[-1], "Oskar has the cloak that was Hanne's", "her son")
	var orders := Orders.new()
	var order := {"scope": {"villagers": ["hanne"]}, "action": "go_to", "target": "well"}
	assert_eq(orders.hand_out(order, _world), "nobody here is called hanne")


func test_an_answer_about_an_order_to_visit_the_dead_comes_to_nothing() -> void:
	var orders := Orders.new()
	_tom.considering = {"id": "go_to_villager", "target": "hanne", "until_tick": 0}
	_die(_hanne)
	orders.resume(_world)
	assert_eq([_tom.order, _tom.considering], [{}, {}])


func test_an_ill_elder_can_be_saved_by_someone_at_their_side() -> void:
	var saved := 0
	for i in 12:
		before_each()
		_world.world_id = "care %d" % i
		_no_healers()
		_world.routine.work.hand_out_again(_world)
		_run(60)
		_world.ageing._fall_ill(_hanne, _world)
		var request: Dictionary = _world.requests.describe(_world)[0]
		assert_eq([request["title"], request["kind"]], ["Care for Hanne Fenn", "help"])
		assert_eq(request["askers"][0]["villager_id"], "oskar", "their family asks")
		var order := {"scope": {"all": true}, "action": "care_for", "target": "hanne"}
		var orders := Orders.new()
		assert_eq(orders.hand_out(order, _world), "")
		var carer: Villager = _world.entities["oskar"]
		assert_eq(carer.order["id"], "care_for", "one of the family")
		assert_eq(_tom.order, {}, "and only one")
		_run(DAY - 60)
		assert_true(orders.is_valid(carer, _world))
		assert_eq(Messages.activity_text(carer, _world), "looking after Hanne Fenn (ordered)")
		for need: String in ["hunger", "rest"]:
			assert_gt(carer.needs[need], 5.0, need)
		_run(61)
		assert_eq(carer.order, {}, "over either way")
		assert_eq(_world.requests.board, [])
		var is_saved: bool = not _world.farewells.has("hanne")  # or she has until the evening
		saved += int(is_saved)
		if is_saved:
			assert_false(_hanne.is_ill)
			assert_string_contains(_world.chronicle.lines_since(-1, 9)[-1], "Oskar")
	assert_between(saved, 2, 10, "about half the time")


func test_without_care_they_die() -> void:
	_no_healers()
	_world.ageing._fall_ill(_hanne, _world)
	_run(DAY + 1)
	assert_eq(_world.requests.board, [])
	assert_true(_world.farewells.has("hanne"), "she has until the evening")
	_run(DAY)
	assert_does_not_have(_world.entities, "hanne")


func test_only_the_ill_can_be_cared_for() -> void:
	var orders := Orders.new()
	var has_order := func() -> bool:
		return orders.menu(_world).any(func(e: Dictionary) -> bool: return e["id"] == "care_for")
	assert_false(has_order.call())
	var order := {"scope": {"villagers": ["tom"]}, "action": "care_for", "target": "hanne"}
	assert_eq(orders.hand_out(order, _world), "Hanne Fenn isn't ill")
	_world.ageing._fall_ill(_hanne, _world)
	assert_true(has_order.call())
	assert_eq(orders.hand_out(order, _world), "")
	assert_eq(_tom.order["id"], "care_for", "whoever the god names")


func test_family_and_close_friends_mourn_for_some_days() -> void:
	_world.relationships.load_rows([["hanne", "tom", 0.7], ["hanne", "jory", 0.5]])
	_die(_hanne)
	var sad := []
	for villager: Villager in _world.entities_of("villager"):
		if not villager.mourning.is_empty():
			sad.append(villager.id)
	assert_eq(sad, ["oskar", "tom"])
	var deaths := _brain.got.filter(func(m: Dictionary) -> bool: return m.get("kind") == "death")
	var memory: Dictionary = deaths[0]
	assert_eq([memory["villager_ids"], memory["importance"]], [["oskar", "tom"], 0.9])
	var thoughts := Thoughts.new(_brain, _config)
	thoughts.ask(_world, _tom, {"kind": "morning_plan"}, [], func(_w, _b) -> void: pass, [])
	assert_eq(_brain.got[-1]["villager"]["mourning"], ["Hanne Fenn"])
	_run(3 * DAY)
	assert_eq(_tom.mourning, {})
	var kin := Families.kin(_world.entities["oskar"], _world)
	assert_has(
		kin, {"villager_id": "hanne", "name": "Hanne Fenn", "relation": "parent", "dead": true}
	)


func test_a_widow_keeps_the_late_partner_and_can_find_another() -> void:
	_die(_tom)
	var mira := _world.entities["mira"] as Villager
	assert_eq(_world.relationships.partner_of("mira"), "")
	var late: Dictionary = Families.kin(mira, _world)[-1]
	assert_eq([late["villager_id"], late["relation"], late["stage"]], ["tom", "partner", "married"])


func test_everyone_comes_to_the_funeral_the_next_morning() -> void:
	_run(10 * 60)
	_die(_hanne)
	assert_eq(_world.deaths.funeral_of(_world), [])
	assert_eq(Messages.graves(_world), {"graves": []})
	_run_to_clock(7 * 60 + 50)
	assert_eq(_tom.activity, "funeral", "they set off early")
	assert_eq(_world.deaths.funeral_of(_world), [], "and nobody's late")
	assert_eq(_world.deaths.describe_funeral(_world)["villager_id"], "hanne")
	_run_to_clock(8 * 60 + 30)
	var grave: Dictionary = Messages.graves(_world)["graves"][0]
	var at := Vector2(grave["x"], grave["z"])
	for villager: Villager in _world.entities_of("villager"):
		assert_eq(villager.activity, "funeral", villager.id)
		assert_false(villager.is_walking(), villager.id)
		assert_between(villager.position.distance_to(at), 1.4, 4.0, "around the grave")
	assert_eq(_world.deaths.count_buried(), 0)
	var copy := Deaths.new(Content.load_object("config", "world"))
	copy.load_rows(JSON.parse_string(JSON.stringify(_world.deaths.save_rows())))
	assert_eq(copy.funeral_of(_world).size(), 1, "it goes on after a save")
	var text := Messages.activity_text(_tom, _world)
	assert_eq(text, "at the funeral of Hanne Fenn")
	_run_to_clock(9 * 60 + 1)
	assert_ne(_tom.activity, "funeral")
	assert_eq(_world.deaths.count_buried(), 1)
	assert_eq(Messages.graves(_world)["graves"], [grave], "in the same spot")
	assert_eq([grave["name"], grave["cause"]], ["Hanne Fenn", "old_age"])
	assert_between(Vector2(grave["x"], grave["z"]).length(), _world.self_build.square, 16.0)


func test_graves_have_room_and_nothing_gets_built_on_them() -> void:
	for villager: Villager in _world.entities_of("villager"):
		_die(villager)
	_run(DAY + 60)
	var spots := _world.deaths.buried().map(
		func(one: Dictionary) -> Vector2: return Vector2(one["x"], one["z"])
	)
	assert_eq(spots.size(), 8)
	for i in 8:
		assert_true(_world.can_stand_on(spots[i]))
		for j in i:
			assert_gt(spots[i].distance_to(spots[j]), 1.5)
	var site := Construction.find_site("house", _world.entities["well"], _world)
	assert_false(_world.deaths.has_grave(site, 3.0))


func test_an_orphan_goes_to_the_nearest_relative() -> void:
	_die(_tom)
	assert_eq(_elsie.house, "holt_house", "Mira is still there")
	_hanne.parents.assign([])
	_world.entities["mira"].parents.assign(["ana"])
	_die(_world.entities["mira"])
	assert_eq(_elsie.house, "reed_house", "with Ana, their grandparent")


func test_an_orphan_without_relatives_goes_where_there_is_room() -> void:
	_die(_tom)
	_die(_world.entities["mira"])
	assert_eq(_elsie.house, "holt_house", "nobody else lives there, so it has the most beds")
	assert_eq(Families.beds_in(_world.entities["holt_house"]), 4)


func test_the_world_goes_on_when_everyone_is_dead() -> void:
	for villager: Villager in _world.entities_of("villager"):
		_die(villager)
	_run(2 * DAY)
	var snapshot := Messages.snapshot(_world, Speed.new(_config["seconds_per_tick"]))
	assert_eq([snapshot["village_empty"], snapshot["villagers"]], [true, []])
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	NewWorld.upgrade(saved)
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(saved), "")
	assert_eq(NewWorld.add_new_places(loaded), "")
	assert_eq(loaded.deaths.save_rows(), _world.deaths.save_rows())
	assert_eq(loaded.entities_of("villager"), [])
	loaded.step()


func test_mourning_and_hunger_are_saved() -> void:
	_no_food()
	_tom.set_need("hunger", 0.0)
	_world.step()
	_tom.mourning["Hanne Fenn"] = 77
	var copy := NewWorld.create(_config).spawn("villager", "tom") as Villager
	copy.load_state(JSON.parse_string(JSON.stringify(_tom.save_state())))
	assert_eq(copy.save_state(), _tom.save_state())


func _die(villager: Villager) -> void:
	_world.deaths.die(villager, Deaths.OLD_AGE, _world)


func _run(ticks: int) -> void:
	for i in ticks:
		_world.step()


func _run_to_clock(minute: int) -> void:
	_world.step()
	while _world.calendar.minute_of_day(_world.tick) != minute:
		_world.step()


## No food in the stores, and nothing to forage.
func _no_food(for_good := true) -> void:
	for place: Place in _world.entities_of("place"):
		if "food" in place.stock:
			_world.stores.count_worn_out("food")  # so nothing counts as lost
			place.stock.erase("food")
		if place.resource.get("item") != "food":
			continue
		if not place.wild.is_empty():
			_nothing_grows(place)
		if for_good:
			place.resource = {}
		else:
			place.resource["regrow_per_day"] = 0.0
			place.left = 0.0


## No bush of it is left, and none comes up again.
func _nothing_grows(named: Place) -> void:
	for number: int in _world.wilds.things.keys():
		if _world.wilds.kind_of(number)["id"] == named.wild:
			_world.wilds.remove(number, "cleared")
	for i in _world.wilds.kinds.size():
		if _world.wilds.kinds[i]["id"] == named.wild:
			_world.wilds.kinds[i] = _world.wilds.kinds[i].duplicate()
			_world.wilds.kinds[i].erase("again_days")  # and none comes back


## Time passes and nobody finds anything to eat.
func _run_hungry(ticks: int) -> void:
	for i in ticks:
		_world.step()
		for villager: Villager in _world.entities_of("villager"):
			if villager != _tom:
				villager.set_need("hunger", 90.0)


func _no_healers() -> void:
	for villager: Villager in _world.entities_of("villager"):
		villager.trade = "gatherer"
