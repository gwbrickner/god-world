extends GutTest
## The era changes by itself, with a festival (#312).

const Content := preload("res://content.gd")
const Eras := preload("res://eras.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Relationships := preload("res://relationships.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World
var _told: Array


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["weather"]["on"] = false
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_told = []
	_world.happened.connect(
		func(_w: World, one: Dictionary, _memory: String, heard: Dictionary) -> void:
			if one["kind"] == "era":
				_told.append([one["text"], heard])
	)


func _learn_all_but(missing: Array) -> void:
	for id: String in Eras.all()["medieval"]["key_techs"]:
		if id not in missing:
			_world.techs.known[id] = 0


func _until(hour: int) -> void:
	_world.step()
	while _world.calendar.minute_of_day(_world.tick) != hour * 60:
		_world.step()


func test_it_turns_at_midnight_once_every_key_tech_is_known() -> void:
	_learn_all_but(["writing"])
	_until(0)
	assert_eq(_world.eras.current, "medieval")
	_world.techs.known["writing"] = _world.tick
	_until(0)
	assert_eq(_world.eras.current, "renaissance")
	assert_eq(_told.size(), 1)
	assert_eq(_told[0][0], "The village entered a new age: the Renaissance")
	assert_eq(_told[0][1][0.9].size(), 7, "everyone but little Elsie remembers it")
	assert_eq(_world.chronicle.history[-1]["kind"], "era")
	_until(0)
	assert_eq(_told.size(), 1, "it's the last one there is")


func test_nobody_works_on_that_day_and_everyone_comes_to_the_well() -> void:
	_learn_all_but([])
	_until(0)
	_until(9)
	assert_true(_world.eras.is_festival(_world))
	var came := {}
	for i in 11 * 60:
		_world.step()
		for villager: Villager in _world.entities_of("villager"):
			assert_ne(villager.activity, "work", villager.name)
			if villager.place == "well":
				came[villager.id] = true
	assert_eq(came.size(), 8)
	for i in DAY:
		_world.step()
	assert_false(_world.eras.is_festival(_world))
	assert_true(
		_world.entities_of("villager").all(
			func(villager: Villager) -> bool: return villager.needs["hunger"] > 0.0
		)
	)


func test_a_funeral_goes_first() -> void:
	_learn_all_but([])
	_until(0)
	var now: int = _world.tick
	_world.deaths._waiting.append({"funeral_tick": now + 540, "id": "x", "name": "Old Bram"})
	_world.deaths._rules = _world.deaths._rules.merged({"funeral_minutes": 60}, true)
	for i in 560:
		_world._tick += 1
		_world.eras.step(_world)
	assert_false(_world.eras.is_festival(_world))
	_world.deaths._waiting.clear()
	_world._tick += 1
	_world.eras.step(_world)
	assert_true(_world.eras.is_festival(_world))


func test_a_storm_puts_it_off() -> void:
	_config["weather"]["on"] = true
	_make_world()
	_learn_all_but([])
	_world._tick = 1000
	_world.eras.is_due = true
	_world.weather._spells.assign([{"kind": "storm", "until": 9999, "cause": "nature"}])
	for i in DAY:
		_world._tick += 1
		_world.eras.step(_world)
	assert_true(_world.eras.is_due)
	_world.weather._spells.assign([{"kind": "clear", "until": 99999, "cause": "nature"}])
	for i in DAY:
		_world._tick += 1
		_world.eras.step(_world)
	assert_false(_world.eras.is_due)


func test_a_wedding_waits_a_day() -> void:
	_world.relationships.set_stage("jory", "ana", Relationships.ENGAGED)
	var key: String = _world.courting._key("jory", "ana")
	_world.courting._since = {key: _world.tick + 500} as Dictionary[String, int]
	_world.courting.put_off_weddings(_world.tick + 720, _world)
	assert_eq(_world.courting._since[key], _world.tick + 500 + DAY)
	_world.courting.put_off_weddings(_world.tick + 720, _world)
	assert_eq(_world.courting._since[key], _world.tick + 500 + DAY, "later ones stay")


func test_it_is_saved_and_shown() -> void:
	var speed := Speed.new(_config["seconds_per_tick"])
	var shown := Messages.snapshot(_world, speed)
	assert_eq(shown["era"], {"id": "medieval", "label": "Medieval"})
	assert_does_not_have(shown, "festival")
	_learn_all_but([])
	_until(0)
	_until(10)
	var until: int = _world.eras.festival_until
	assert_eq(Messages.snapshot(_world, speed)["festival"], {"until_tick": until})
	var copy := Eras.new()
	copy.load_state(JSON.parse_string(JSON.stringify(_world.eras.save_state())))
	assert_eq(copy.save_state(), _world.eras.save_state())
	copy.load_state({})
	assert_eq(copy.current, "medieval", "older saves")
