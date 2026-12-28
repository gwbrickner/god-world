extends GutTest
## How somebody old dies (#533, decision 0064).

const Content := preload("res://content.gd")
const Farewells := preload("res://farewells.gd")
const Looks := preload("res://looks.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _hanne: Villager


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	config["weather"]["on"] = false
	config["cold"]["on"] = false
	config["ageing"]["recover_chance"] = 0.0
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_hanne = _world.entities["hanne"]


func _run_to(clock: int) -> void:
	_world.step()
	while _world.calendar.minute_of_day(_world.tick) != clock:
		_world.step()


func _snapshot() -> Dictionary:
	return Messages.snapshot(_world, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))


func _said() -> Dictionary:
	return _snapshot().get("farewell", {})


## Her illness is over at 9 in the morning, and she won't recover.
func _give_up_hope() -> int:
	_run_to(9 * 60 - 1)
	_world.ageing._fall_ill(_hanne, _world)
	_hanne.ill_until = _world.tick + 1
	_world.step()
	assert_true(_world.farewells.has("hanne"))
	return _world.farewells._all[0]["at_tick"]


## She lies on the side away from the well, so that her last way takes some minutes.
func _lie_on_the_far_side() -> void:
	var well: Vector2 = _world.entities["well"].position
	for spot in _world.spots_at("fenn_house"):
		if spot.distance_to(well) > _hanne.position.distance_to(well):
			_hanne.position = spot


func test_they_die_in_the_evening_by_the_well() -> void:
	var at := _give_up_hope()
	assert_between(_world.calendar.minute_of_day(at), Farewells.FROM, Farewells.UNTIL)
	assert_lt(at - _world.tick, DAY)
	_run_to(9 * 60 + 30)  # so long she may take to get home
	while _world.tick < at - Farewells.COMES_EARLY - 1:
		_world.step()
		assert_eq(_hanne.place, "fenn_house", "still ill in bed")
	assert_eq(_said(), {})
	_lie_on_the_far_side()
	for i in 3:
		_world.step()
	var expected := {"villager_id": "hanne", "at_tick": at, "is_inside": false, "place": "well"}
	assert_eq(_said(), expected)
	assert_true(_hanne.is_walking())
	assert_eq(Messages.activity_text(_hanne, _world), "going out once more")
	while _world.tick < at - 1:
		_world.step()
	assert_eq([_hanne.place, Looks.doing(_hanne, _world)], ["well", "sit"])
	_world.step()
	assert_does_not_have(_world.entities, "hanne")
	assert_eq(_world.deaths.find("hanne")["tick"], at)
	assert_eq(_said(), {})


func test_the_god_can_save_them_until_they_sit_down() -> void:
	var at := _give_up_hope()
	while _world.tick < at - Farewells.COMES_EARLY - 1:
		_world.step()
	_lie_on_the_far_side()
	for i in 3:
		_world.step()
	assert_true(_hanne.is_walking())
	assert_true(_world.powers._heal(_hanne, _world)["done"])
	while _world.tick < at + 5:
		_world.step()
	assert_has(_world.entities, "hanne", "she lives")
	assert_eq(_said(), {})


## On the wide island the fishing spot is 112 m from the middle (#728).
func test_nobody_spends_their_last_evening_alone_at_the_shore() -> void:
	_run_to(Farewells.FROM - Farewells.COMES_EARLY - 2)
	_hanne.leave_talk(_world)
	_hanne.position = _world.spots_at("fishing_spot")[0]
	_hanne.place = "fishing_spot"
	_world.ageing._fall_ill(_hanne, _world)
	_hanne.ill_until = _world.tick + 1
	_world.step()
	var at: int = _world.farewells._all[0]["at_tick"]
	assert_lt(at - _world.tick, DAY / 2, "it's still this evening")
	while _world.tick < at - 1:
		_world.step()
	var home: Vector2 = _world.entities["fenn_house"].position
	var well: Vector2 = _world.entities["well"].position
	var far := minf(_hanne.position.distance_to(home), _hanne.position.distance_to(well))
	assert_lt(far, 10.0, "at home or by the well")


func test_once_they_sit_it_is_final() -> void:
	var at := _give_up_hope()
	while _world.tick < at - 1:
		_world.step()
	var answer: Dictionary = _world.powers._heal(_hanne, _world)
	assert_false(answer["done"])
	assert_gt(_hanne.ill_until, 0)


func test_far_from_the_well_they_sit_in_front_of_their_door() -> void:
	var at := _give_up_hope()
	_world.entities["well"].position += Vector2(200.0, 0.0)
	while _world.tick < at - 1:
		_world.step()
	assert_eq(_said()["place"], "fenn_house")
	assert_false(Looks.is_inside(_hanne, _world), "outside")
	assert_eq(Looks.doing(_hanne, _world), "sit")
	var house: RefCounted = _world.entities["fenn_house"]
	assert_lt(_hanne.position.distance_to(house.position), house.radius + 2.0)


func test_at_a_festival_they_stay_in_bed() -> void:
	var at := _give_up_hope()
	_world.eras.festival_until = at + 60
	while _world.tick < at - 1:
		_world.step()
	assert_eq(_said(), {"villager_id": "hanne", "at_tick": at, "is_inside": true})
	assert_eq(_hanne.place, "fenn_house")
	_world.step()
	assert_does_not_have(_world.entities, "hanne")


## Between 0 and 8 degrees it's cold, but not too cold for a last evening outside.
func test_only_frost_keeps_them_in_bed() -> void:
	_give_up_hope()
	_world.weather.is_on = true
	for degrees: int in [1, -1]:
		_make_it(degrees)
		assert_eq(_world.weather.temperature(_world), degrees)
		var is_in_bed := Farewells._where(_hanne, _world).is_empty()
		assert_eq(is_in_bed, degrees < 0, "%d degrees" % degrees)


func _make_it(degrees: int) -> void:
	var rules: Dictionary = _world.weather._rules
	rules["kind_degrees"] = {}
	var more := degrees - _world.weather.temperature(_world)
	for kind: String in ["clear", "cloudy", "rain", "storm", "snow", "drought"]:
		rules["kind_degrees"][kind] = more


func test_they_put_down_what_they_carry_first() -> void:
	var at := _give_up_hope()
	while _world.tick < at - Farewells.COMES_EARLY - 1:
		_world.step()
	var before: int = _world.stores.totals(_world).get("wood", 0)
	_world.stores.make(_hanne, "wood", 3)
	_world.step()
	assert_eq(_hanne.activity, Farewells.FAREWELL)
	assert_eq(_hanne.carrying, {} as Dictionary[String, int])
	assert_gte(_world.stores.totals(_world).get("wood", 0), before + 3 - 1, "in a store, not gone")


func test_nobody_has_to_stay_at_their_bedside() -> void:
	_run_to(9 * 60 - 1)
	_world.ageing._fall_ill(_hanne, _world)
	var oskar: Villager = _world.entities["oskar"]
	oskar.order = {"id": "care_for", "target": "hanne", "until_tick": 0}
	_hanne.ill_until = _world.tick + 1
	_world.step()
	assert_true(_world.farewells.has("hanne"))
	assert_eq(oskar.order, {})
	var order := {"scope": {"villagers": ["oskar"]}, "action": "care_for", "target": "hanne"}
	assert_eq(Orders.new().hand_out(order, _world), "nobody can help Hanne Fenn any more")


func test_two_never_go_at_the_same_time() -> void:
	var people: Array = _world.entities_of("villager")
	for villager: Villager in people:
		villager.ill_until = _world.tick + 9999
		_world.farewells.begin(villager, _world)
	var times: Array = _world.farewells._all.map(
		func(one: Dictionary) -> int: return one["at_tick"]
	)
	assert_eq(times.size(), people.size())
	for i in range(1, times.size()):
		assert_gte(times[i] - times[i - 1], Farewells.APART)
		assert_between(_world.calendar.minute_of_day(times[i]), Farewells.FROM, Farewells.UNTIL)


func test_it_goes_on_after_a_save() -> void:
	_give_up_hope()
	var other := Farewells.new()
	other.load_state(JSON.parse_string(JSON.stringify(_world.farewells.save_state())))
	assert_eq(other.save_state(), _world.farewells.save_state())
