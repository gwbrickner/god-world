extends GutTest
## What each age can do, from a small child at home to the last birthday (decision 0040).

const Ageing := preload("res://ageing.gd")
const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Families := preload("res://families.gd")
const Meetings := preload("res://meetings.gd")
const Memories := preload("res://memories.gd")
const Menu := preload("res://menu.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Plans := preload("res://plans.gd")
const Speed := preload("res://speed.gd")
const Thoughts := preload("res://thoughts.gd")
const Traits := preload("res://traits.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const SEASON := 10 * DAY


class PretendBrain:
	extends BrainLink
	var got: Array[Dictionary] = []

	func is_open() -> bool:
		return true

	func send(type: String, body: Dictionary, _tick := -1) -> void:
		if type == "thought_request":
			got.append(body)


var _config: Dictionary
var _world: World
var _elsie: Villager
var _hanne: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world")
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_world.world_id = "test"
	_elsie = _world.entities["elsie"]
	_hanne = _world.entities["hanne"]


func test_a_small_child_stays_home_and_gets_fed() -> void:
	_elsie.age = 3.0
	_elsie.set_need("hunger", 40.0)
	var social: float = _elsie.needs["social"]
	var most := 0.0
	for i in 2 * DAY:
		_world.step()
		most = maxf(most, _elsie.needs["hunger"])
		var is_fine := _elsie.carrying.is_empty() or _elsie.activity == "eat"
		if i > 30 and not (is_fine and _elsie.place == "holt_house"):
			fail_test("at %s with %s at tick %d" % [_elsie.place, _elsie.carrying, i])
			return
	assert_gt(most, 95.0, "eats until full")
	assert_gt(_elsie.needs["hunger"], 0.0)
	assert_eq(_elsie.needs["social"], social, "somebody is always with them")


func test_a_small_child_goes_hungry_when_the_stores_are_empty() -> void:
	_elsie.age = 3.0
	for place: RefCounted in _world.entities_of("place"):
		place.stock.erase("food")
	_elsie.set_need("hunger", 20.0)
	for i in 30:
		_world.step()
	assert_lt(_elsie.needs["hunger"], 20.0)
	assert_eq(_elsie.activity, "idle")


func test_nobody_can_choose_or_order_a_small_child() -> void:
	var kind := {"id": "talk_to", "hint": "x", "target": "villager"}
	assert_true(Menu.has_choice(Menu.entries([kind], _world), "talk_to", "elsie"))
	_elsie.age = 5.0
	assert_false(Menu.has_choice(Menu.entries([kind], _world), "talk_to", "elsie"))
	var orders := Orders.new()
	var order := {"scope": {"villagers": ["elsie"]}, "action": "go_to", "target": "well"}
	assert_eq(orders.hand_out(order, _world), "Elsie Holt is too small for that")
	order["scope"] = {"all": true}
	assert_eq(orders.hand_out(order, _world), "")
	assert_eq([_elsie.order, _world.entities["tom"].order["target"]], [{}, "well"])


func test_children_only_plan_every_other_day() -> void:
	var brain := PretendBrain.new()
	var thoughts := Thoughts.new(brain, _config)
	var plans := Plans.new(_world, thoughts)
	assert_not_null(plans)
	var days := {6.0: [], 5.0: [], 16.0: []}
	for age: float in days:
		_elsie.age = age
		for day in 6:
			brain.got.clear()
			plans._on_midnight(_world)  # yesterday is over
			_elsie.planned_day = day
			_world.day_started.emit(_world, _elsie)
			days[age].append(brain.got.size())
	assert_eq(days[5.0], [0, 0, 0, 0, 0, 0])
	assert_eq(days[16.0], [1, 1, 1, 1, 1, 1])
	assert_has([[0, 1, 0, 1, 0, 1], [1, 0, 1, 0, 1, 0]], days[6.0])


func test_the_adult_thinks_about_a_talk_with_a_child() -> void:
	var brain := PretendBrain.new()
	var thoughts := Thoughts.new(brain, _config)
	var memories := Memories.new(_world, brain)
	var meetings := Meetings.new(_world, thoughts, memories, _config)
	assert_not_null(meetings)
	var tom: Villager = _world.entities["tom"]
	tom.traits.merge({"curious": 1.0, "driven": 1.0}, true)  # who thinks about every talk
	_world.talk_started.emit(_world, _elsie, tom)
	assert_eq([brain.got.size(), brain.got[0]["villager"]["id"]], [1, "tom"])
	tom.age = 9.0
	_world.talk_started.emit(_world, _elsie, tom)
	assert_eq(brain.got.size(), 1, "two children cost no thought")


func test_a_child_follows_a_parent_through_the_day() -> void:
	var close := 0
	var minutes := 0
	for i in DAY:
		_world.step()
		var guide := Families.guide_of(_elsie, _world)
		if guide == null or _elsie.activity != "wander" or guide.is_walking():
			continue
		minutes += 1
		close += int(_elsie.position.distance_to(guide.position) < 25.0)
	assert_gt(minutes, 100)
	assert_gt(float(close) / minutes, 0.5, "%d of %d minutes near them" % [close, minutes])


func test_an_older_child_helps_with_a_parents_job_at_half_speed() -> void:
	_elsie.age = 12.0
	_world.routine.work.set_job(_world.entities["tom"], "woodcutter")
	_world.routine.work.set_job(_world.entities["mira"], "builder")
	var has_worked := false
	for i in DAY:
		_world.step()
		has_worked = has_worked or _elsie.activity == "work"
		if _elsie.activity == "work":
			assert_ne(_elsie.task["id"], "build")
	assert_eq(_elsie.job, "woodcutter", "never a builder")
	assert_true(has_worked)
	assert_eq(_world.routine.work_pace(_elsie, _world), 0.5)
	assert_eq(_world.routine.work_pace(_world.entities["tom"], _world), 1.0)
	assert_eq(_elsie.tool_uses, 0.0)


func test_a_child_whose_parents_only_build_just_follows() -> void:
	_elsie.age = 13.0
	for id: String in ["tom", "mira"]:
		_world.routine.work.set_job(_world.entities[id], "builder")
	for i in DAY:
		_world.step()
		assert_ne(_elsie.activity, "work")
	assert_eq(_elsie.job, "")


func test_at_16_they_get_a_job() -> void:
	_elsie.age = 15.0
	while _world.calendar.seasons_elapsed(_world.tick) == 0:
		_world.step()
	assert_eq(_world.ageing.stage_of(_elsie), "adult")
	for i in DAY / 2:
		_world.step()
	assert_true(_world.routine.work.is_worker(_elsie))
	assert_ne(_elsie.job, "")
	assert_eq(_elsie.job_day, _world.calendar.days_elapsed(_world.tick), "handed out to them")


func test_a_child_never_helps_a_scholar_think() -> void:
	_elsie.age = 13.0
	_world.entities["mira"].job = "scholar"
	_world.entities["tom"].job = "gatherer"
	assert_eq(_world.routine.work._job_to_help_with(_elsie, _world), "gatherer")
	_world.entities["tom"].job = "scholar"
	assert_eq(_world.routine.work._job_to_help_with(_elsie, _world), "")


func test_nobody_starts_a_talk_with_a_small_child() -> void:
	_elsie.age = 3.0
	while _world.calendar.minute_of_day(_world.tick) != 1100:
		_world.step()
	for villager: Villager in _world.entities_of("villager"):
		villager.set_need("hunger", 100.0)
		villager.set_need("social", 100.0)
	_elsie.set_need("social", 0.0)
	_hanne.leave_talk(_world)
	_hanne.position = _elsie.position + Vector2(1.0, 0.0)
	_hanne.set_need("social", 0.0)
	assert_false(_world.routine._wants_company(_elsie, _world))
	for i in 30:
		_world.step()
		assert_ne(_hanne.talk_partner, "elsie")
		assert_eq(_elsie.talk_partner, "")


func test_elders_walk_slower_at_both_detail_levels() -> void:
	_world.routine = null
	_world.walk_speed = 0.5  # so that a walk takes long enough to compare
	var arrivals := []
	for is_light: bool in [false, true]:
		for id: String in ["hanne", "tom"]:
			var walker: Villager = _world.entities[id]
			_world.entities["tom"].position = Vector2.ZERO
			_hanne.position = Vector2.ZERO
			walker.position = _world.spots_at("holt_house")[0]
			walker.place = "holt_house"
			_world.set_light(is_light)
			var from := _world.tick
			assert_true(walker.walk_to(_farthest_from(walker), _world))
			while walker.is_walking():
				_world.step()
			arrivals.append(_world.tick - from)
	assert_almost_eq(float(arrivals[1]) / arrivals[0], 0.7, 0.07)
	assert_eq(arrivals.slice(0, 2), arrivals.slice(2), "the same off camera")


func test_the_chance_of_death_grows_with_each_birthday() -> void:
	var ageing := _world.ageing
	assert_eq(ageing.death_chance(69), 0.0)
	assert_almost_eq(ageing.death_chance(70), 0.1, 0.0001)
	assert_almost_eq(ageing.death_chance(74), 0.5, 0.0001)
	assert_eq(ageing.death_chance(79), 1.0)
	assert_eq(ageing.death_chance(95), 1.0)


func test_who_falls_ill_follows_from_the_world() -> void:
	var ages := {}
	for i in 60:
		var fell: Array = [_age_of_illness("w%d" % i), _age_of_illness("w%d" % i)]
		assert_eq(fell[0], fell[1], "the same world, the same end")
		assert_between(fell[0], 70, 79)
		ages[fell[0]] = true
	assert_gt(ages.size(), 4, "and not the same in every world")


func test_the_ill_stay_in_bed_for_a_day_and_are_then_dying() -> void:
	for villager: Villager in _world.entities_of("villager"):
		villager.trade = "gatherer"  # with a healer they might live
	_hanne.age = 78.0
	_hanne.goals = [{"id": "go_to", "target": "well", "is_reached": false}]
	while not _hanne.is_ill:
		_world.step()
	var since := _world.tick
	assert_eq(_hanne.goals, [])
	for i in 60:
		_world.step()
	var state: Dictionary = Messages.villager_detail(_world, "x", "hanne")["villager"]
	assert_eq([state["health"], state["activity"]], ["ill", "ill in bed"])
	var tom: Dictionary = Messages.villager_detail(_world, "x", "tom")["villager"]
	assert_does_not_have(tom, "health")
	var snapshot := Messages.snapshot(_world, Speed.new(_config["seconds_per_tick"]))
	var ill := []
	for villager: Dictionary in snapshot["villagers"]:
		if villager.has("health"):
			ill.append(villager["id"])
	assert_eq(ill, ["hanne"])
	var order := {"scope": {"villagers": ["hanne"]}, "action": "go_to", "target": "well"}
	assert_eq(Orders.new().hand_out(order, _world), "Hanne Fenn is too ill for that")

	var loaded := NewWorld.create(_config)
	var copy: Villager = loaded.spawn("villager", "hanne")
	copy.load_state(JSON.parse_string(JSON.stringify(_hanne.save_state())))
	assert_eq([copy.ill_until, copy.is_ill, copy.is_dying], [since + DAY, true, false])
	while _world.tick < since + DAY - 1:
		_world.step()
		assert_eq(_hanne.place, "fenn_house")
	assert_false(_world.farewells.has("hanne"))
	_world.step()
	assert_true(_world.farewells.has("hanne"), "she has until the evening, see test_farewells.gd")


func test_a_child_gets_a_mix_of_both_parents() -> void:
	var a := {"brave": 0.2, "kind": 0.9}
	var b := {"brave": 0.8, "kind": 0.9, "curious": 1.0}
	var rng := RandomNumberGenerator.new()
	var seen := {}
	for i in 100:
		rng.seed = i
		var child := Traits.inherit(a, b, rng)
		rng.seed = i
		assert_eq(child, Traits.inherit(a, b, rng))
		assert_between(child["brave"], 0.1, 0.9)
		assert_between(child["kind"], 0.8, 1.0)
		assert_between(child["curious"], 0.9, 1.0)
		seen[child["brave"]] = true
	assert_gt(seen.size(), 20, "siblings differ")


func _farthest_from(villager: Villager) -> String:
	var best: RefCounted = null
	for place: RefCounted in _world.entities_of("place"):
		var meters := villager.position.distance_to(place.position)
		if best == null or meters > villager.position.distance_to(best.position):
			best = place
	return best.id


## How old Hanne is when they fall ill, in a world with this id. Only birthdays, to be quick.
func _age_of_illness(world_id: String) -> int:
	var world := World.new(_config)
	world.world_id = world_id
	var hanne: Villager = world.spawn("villager", "hanne")
	hanne.age = 60.0
	while not hanne.is_ill:
		world.ageing._grow_older(hanne, world)
	return floori(hanne.age)
