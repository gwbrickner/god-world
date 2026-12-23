extends GutTest
## Needs and the daily routine. The rules here are fixed test values, so tuning
## content/ can't break them. test_village_days.gd uses the real content.

const Content := preload("res://content.gd")
const Place := preload("res://place.gd")
const Routine := preload("res://routine.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const NOON := 12 * 60
const NIGHT := 23 * 60


func _need(id: String, satisfied_by: String, decay: float, refill: float) -> Dictionary:
	return {
		"id": id,
		"active": satisfied_by != "none",
		"start": 80,
		"decay_per_hour": decay,
		"decays_while_asleep": id == "hunger",
		"satisfied_by": satisfied_by,
		"refill_per_hour": refill,
		"act_below": 50,
	}


## Two houses 40 m apart with a food store between them. Sleep is 22:00 to 06:00.
func _world(start_minute: int) -> World:
	var config := Content.load_object("config", "world")
	config["start_minute_of_day"] = start_minute
	config["walk_speed"] = 60
	config["talk_radius"] = 3
	config["talk_minutes"] = 20
	config["light"]["on"] = false  # early nights are in test_light.gd
	config["thinking"]["villagers_per_scholar"] = 1000  # nobody here is off to work
	var world := World.new(config)
	var needs: Array[Dictionary] = [
		_need("hunger", "eat", 6.0, 120.0),
		_need("rest", "sleep", 6.0, 12.0),
		_need("social", "talk", 3.0, 60.0),
		_need("safety", "none", 6.0, 6.0),
	]
	world.routine = Routine.new(needs, {"sleep_from": 1320, "sleep_to": 360}, config)
	_add_place(world, "home_a", -20.0, ["sleep"])
	_add_place(world, "home_b", 20.0, ["sleep"])
	_add_place(world, "store", 0.0, ["eat"])
	return world


func _add_place(world: World, id: String, x: float, provides: Array) -> void:
	var data := {"label": id, "x": x, "z": 0, "radius": 3, "provides": provides}
	data["stores"] = "eat" in provides
	var place := world.spawn("place", id) as Place
	place.setup(data)
	if place.is_store:
		place.stock["food"] = 1000


func _add_villager(world: World, id: String, house: String, needs := {}) -> Villager:
	var all_needs := {"hunger": 80, "rest": 80, "social": 80, "safety": 80}
	all_needs.merge(needs, true)
	var data := {"name": id, "family": "test", "house": house, "age": 30, "traits": {}}
	var villager: Villager = world.spawn("villager", id)
	villager.setup(data, all_needs)
	villager.position = world.free_spot_at(house, Vector2.ZERO, villager)
	villager.place = house
	return villager


func _run(world: World, ticks: int) -> void:
	for i in ticks:
		world.step()


func test_needs_go_down_by_their_hourly_rate() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a")
	_run(world, 60)
	assert_almost_eq(villager.needs["hunger"], 74.0, 0.001)
	assert_almost_eq(villager.needs["rest"], 74.0, 0.001)
	assert_almost_eq(villager.needs["social"], 77.0, 0.001)
	assert_eq(villager.needs["safety"], 80.0, "inactive needs never change")
	assert_eq(villager.activity, "wander")


func test_needs_stay_between_0_and_100() -> void:
	var villager := Villager.new()
	villager.set_need("hunger", -0.5)
	assert_eq(villager.needs["hunger"], 0.0)
	villager.set_need("hunger", 100.5)
	assert_eq(villager.needs["hunger"], 100.0)


func test_hungry_villager_walks_to_the_store_and_eats_until_full() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a", {"hunger": 49})
	world.step()
	assert_eq(villager.activity, "eat")
	assert_eq(villager.doing(), "", "still on the way")
	world.step()
	assert_eq(villager.doing(), "eat")
	assert_eq(villager.place, "store")
	var before: float = villager.needs["hunger"]
	_run(world, 10)
	assert_almost_eq(villager.needs["hunger"], before + 20.0, 0.01, "2 per minute, no decay")
	_run(world, 20)
	assert_eq(villager.activity, "wander")
	assert_gt(villager.needs["hunger"], 98.0)


func test_not_hungry_enough_does_not_eat() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a", {"hunger": 51})
	world.step()
	assert_eq(villager.activity, "wander")


func test_each_need_has_its_own_threshold() -> void:
	var world := _world(NOON)
	world.routine._needs[0]["act_below"] = 30
	var villager := _add_villager(world, "a", "home_a", {"hunger": 30.15})
	world.step()
	assert_eq(villager.activity, "wander", "30.05 isn't below 30")
	world.step()
	assert_eq(villager.activity, "eat", "29.95 is")


func test_the_need_furthest_below_its_threshold_wins() -> void:
	var world := _world(NOON)
	world.routine._needs[0]["act_below"] = 90  # hunger
	var a := _add_villager(world, "a", "home_a", {"hunger": 60, "social": 40})
	_add_villager(world, "b", "home_a", {"hunger": 100, "social": 40})
	world.step()
	assert_eq(a.activity, "eat", "30 below for hunger, 10 below for social")


func test_bedtime_beats_hunger_and_a_talk() -> void:
	var world := _world(NIGHT - 65)  # 5 minutes before bedtime
	var a := _add_villager(world, "a", "home_a", {"social": 20})
	var b := _add_villager(world, "b", "home_a", {"social": 20, "hunger": 30})
	b.activity = "idle"
	a.start_talking(b, 1000)
	b.start_talking(a, 1000)
	world.step()
	assert_eq(a.doing(), "talk")
	_run(world, 4)
	for villager: Villager in [a, b]:
		assert_eq(villager.activity, "sleep")
		assert_eq(villager.talk_partner, "")


func test_sleep_refills_rest_and_only_hunger_goes_down() -> void:
	var world := _world(NIGHT)
	var villager := _add_villager(world, "a", "home_a", {"rest": 40})
	world.step()
	assert_eq(villager.doing(), "sleep")
	var before := villager.needs.duplicate()
	_run(world, 60)
	assert_almost_eq(villager.needs["rest"], before["rest"] + 12.0, 0.001)
	assert_almost_eq(villager.needs["hunger"], before["hunger"] - 6.0, 0.001)
	assert_eq(villager.needs["social"], before["social"])


func test_sleep_hours_wrap_past_midnight() -> void:
	var routine := _world(NOON).routine
	assert_false(routine.is_bedtime(1319))
	assert_true(routine.is_bedtime(1320))
	assert_true(routine.is_bedtime(0))
	assert_true(routine.is_bedtime(359))
	assert_false(routine.is_bedtime(360))


func test_two_lonely_villagers_nearby_talk() -> void:
	var world := _world(NOON)
	var a := _add_villager(world, "a", "home_a", {"social": 40})
	var b := _add_villager(world, "b", "home_a", {"social": 45})
	world.step()
	assert_eq([a.activity, a.talk_partner], ["talk", "b"])
	assert_eq([b.activity, b.talk_partner], ["talk", "a"])
	_run(world, 20)
	assert_eq([a.activity, b.activity], ["wander", "wander"])
	assert_eq([a.talk_partner, a.talk_until], ["", 0])
	assert_almost_eq(a.needs["social"], 39.95 + 20.0, 0.001)
	assert_almost_eq(b.needs["social"], 44.95 + 20.0, 0.001)


func test_no_talk_with_someone_busy_or_content() -> void:
	var world := _world(NOON)
	var lonely := _add_villager(world, "a", "home_a", {"social": 40})
	_add_villager(world, "content", "home_a", {"social": 90})
	_add_villager(world, "hungry", "home_a", {"social": 40, "hunger": 10})
	_run(world, 2)
	assert_eq([lonely.activity, lonely.talk_partner], ["wander", ""], "nobody to walk to either")


func test_a_lonely_villager_walks_over_to_another_one() -> void:
	var world := _world(NOON)
	world.walk_speed = 5.0
	var a := _add_villager(world, "a", "home_a", {"social": 40})
	var b := _add_villager(world, "b", "home_b", {"social": 45})
	var b_position := b.position
	world.step()
	assert_eq(a.destination, "home_b")
	assert_eq(b.position, b_position, "the one being visited waits")
	_run(world, 15)
	assert_eq([a.activity, a.talk_partner, a.place], ["talk", "b", "home_b"])
	assert_eq([b.activity, b.talk_partner, b.position], ["talk", "a", b_position])
	assert_lt(a.position.distance_to(b.position), 3.0)


func test_company_across_a_crowded_place_is_reached() -> void:
	var world := _world(NOON)
	var spots := world.spots_at("store")
	var a := _add_villager(world, "a", "home_a", {"social": 40})
	var b := _add_villager(world, "b", "home_a", {"social": 40})
	a.position = spots[0]
	b.position = spots[8]
	for i in spots.size():
		if i != 0 and i != 8:
			_add_villager(world, "crowd_%d" % i, "home_a").position = spots[i]
	for id in world.entities:
		if world.entities[id] is Villager:
			world.entities[id].place = "store"
	_run(world, 3)
	assert_eq([a.talk_partner, b.talk_partner], ["b", "a"])


func test_a_third_villager_does_not_join_a_talk() -> void:
	var world := _world(NOON)
	for id: String in ["a", "b", "c"]:
		_add_villager(world, id, "home_a", {"social": 40})
	world.step()
	var talking := world.entities_of("villager").filter(
		func(v: Villager) -> bool: return v.activity == "talk"
	)
	assert_eq(talking.size(), 2)
	for villager: Villager in talking:
		assert_eq(world.entities[villager.talk_partner].talk_partner, villager.id)


func test_a_villager_saved_before_routines_existed_still_loads() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a", {"hunger": 20})
	var old_state := villager.save_state()
	for key: String in ["activity", "talk_partner", "talk_until", "linger_until"]:
		old_state.erase(key)
	var loaded: Villager = world.spawn("villager", "old")
	loaded.load_state(JSON.parse_string(JSON.stringify(old_state)))
	assert_eq(loaded.save_state(), villager.save_state())
	world.step()
	assert_eq(loaded.activity, "eat")


## What _wants_company() said before it was made quicker.
func _wanted_before(world: World, villager: Villager) -> bool:
	var routine: Routine = world.routine
	if villager.activity not in [Routine.IDLE, Routine.WANDER] or world.ageing.stays_home(villager):
		return false
	var talk: float = routine._score(villager, Routine.TALK, world)
	return talk > maxf(Routine.FREE_TIME_SCORE, routine._score(villager, Routine.EAT, world))


func test_wanting_company_is_decided_as_before_for_every_mix_of_needs_and_doings() -> void:
	var world := _world(NOON)
	var villager := _add_villager(world, "a", "home_a")
	var other := _add_villager(world, "b", "home_b")
	var is_asked := {}
	for activity: String in ["idle", "wander", "talk", "eat", "sleep", "work", "forage"]:
		for hunger: int in [0, 20, 49, 50, 51, 80, 100]:
			for social: int in [0, 25, 49, 50, 51, 99, 100]:
				villager.activity = activity
				villager.set_need("hunger", hunger)
				villager.set_need("social", social)
				var wants: bool = world.routine._wants_company(villager, world)
				assert_eq(
					wants, _wanted_before(world, villager), "%s %d %d" % [activity, hunger, social]
				)
				is_asked[wants] = true
				# and for the one who asks about someone else
				other.activity = "wander"
				assert_eq(
					world.routine._has_company(other, [other, villager], world),
					wants,
					"%s" % activity
				)
	assert_eq(is_asked.size(), 2, "both answers came up")


## What _free_spots() said before it was made quicker.
func _free_before(
	world: World, spots: PackedVector2Array, villager: Villager
) -> PackedVector2Array:
	var free := PackedVector2Array()
	var others: Array = world.entities_of("villager")
	others.erase(villager)
	for spot in spots:
		var is_free := func(other: Villager) -> bool:
			return other.standing_spot().distance_to(spot) >= World.PERSONAL_SPACE
		if others.all(is_free):
			free.append(spot)
	return free


func test_the_free_spots_are_the_same_as_before() -> void:
	var world := _world(NOON)
	var rng := RandomNumberGenerator.new()
	rng.seed = 389
	var people: Array[Villager] = []
	for i in 12:
		var one := _add_villager(world, "v%d" % i, "home_a" if i % 2 == 0 else "home_b")
		one.position = Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
		people.append(one)
	var spots := PackedVector2Array()
	for i in 80:
		spots.append(Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-7.0, 7.0)))
	spots.append(people[3].position)  # right on someone
	spots.append(people[4].position + Vector2(World.PERSONAL_SPACE, 0.0))  # at the very edge
	var sizes := {}
	for one: Villager in people:
		var free: PackedVector2Array = world._free_spots(spots, one)
		assert_eq(free, _free_before(world, spots, one), one.id)
		sizes[free.size()] = true
	assert_gt(sizes.size(), 1, "sometimes more is free, sometimes less")
