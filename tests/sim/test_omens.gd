extends GutTest
## Lights in the sky, and dreams (#329).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Omens := preload("res://omens.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World
var _told: Array = []  # [kind, who, text]


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["weather"]["on"] = false
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_told.clear()
	_world.happened.connect(
		func(_w: World, one: Dictionary, _memory: String, heard: Dictionary) -> void:
			if one["kind"] in ["omen", "omen_seen", "dream"]:
				var who: Array = [] if heard.is_empty() else heard.values()[0]
				_told.append(
					[one["kind"], who.map(func(v: Villager) -> String: return v.id), one["text"]]
				)
	)


func _use(power: String, more := {}) -> Dictionary:
	return _world.powers.use({"power": power}.merged(more), _world)


func _person(fear: float, trust: float, curious: float, brave: float) -> Villager:
	var villager := Villager.new()
	villager.fear = fear
	villager.trust = trust
	villager.traits = {"curious": curious, "brave": brave}
	return villager


func test_what_someone_makes_of_it_follows_who_they_are() -> void:
	assert_eq(Omens.reading_of(_person(0.7, 0.9, 0.9, 0.9)), "warning", "fear is the loudest")
	assert_eq(Omens.reading_of(_person(0.1, 0.7, 0.9, 0.9)), "sign")
	assert_eq(Omens.reading_of(_person(0.1, 0.3, 0.8, 0.1)), "wonder")
	assert_eq(Omens.reading_of(_person(0.1, 0.3, 0.2, 0.1)), "fright")
	assert_eq(Omens.reading_of(_person(0.1, 0.3, 0.2, 0.5)), "puzzle")


func test_whoever_is_awake_and_outside_sees_it_once() -> void:
	var tom: Villager = _world.entities["tom"]
	var mira: Villager = _world.entities["mira"]
	tom.trust = 0.8
	tom.activity = ""
	tom.place = "well"
	mira.activity = "sleep"
	mira.place = "well"
	assert_true(_use("omen")["done"])
	assert_false(_use("omen")["done"], "one at a time")
	_world.omens.step(_world)
	_world.omens.step(_world)
	var toms := _told.filter(func(one: Array) -> bool: return one[1] == ["tom"])
	assert_eq(toms.size(), 1)
	assert_string_contains(toms[0][2], "good sign")
	assert_almost_eq(tom.trust, 0.82, 0.001)
	assert_false(_told.any(func(one: Array) -> bool: return "mira" in one[1]))
	assert_eq(_told.filter(func(one: Array) -> bool: return one[0] == "omen").size(), 1)
	var speed := Speed.new(_config["seconds_per_tick"])
	assert_eq(Messages.snapshot(_world, speed)["omen"], {"until_tick": _world.tick + 120})
	_world._tick += 120
	_world.omens.step(_world)
	assert_does_not_have(Messages.snapshot(_world, speed), "omen")
	assert_true(_use("omen")["done"], "and another time")


func test_at_an_hour_he_picks() -> void:
	var now: int = _world.calendar.minute_of_day(_world.tick)
	assert_eq(_use("omen", {"hour": 21})["text"], "Lights will move across the sky at 21:00.")
	assert_false(_world.omens.is_there(_world))
	_world.omens.step(_world)
	assert_eq(_told, [])
	_world._tick += posmod(21 * 60 - now, DAY)
	assert_eq(_world.calendar.minute_of_day(_world.tick), 21 * 60)
	assert_true(_world.omens.is_there(_world))
	assert_false(_use("dream", {"target": "tom", "text": "hi", "hour": 3})["done"])
	assert_false(_use("omen", {"text": "hi"})["done"])


func test_a_dream_waits_for_the_night_and_is_a_memory_in_the_morning() -> void:
	var tom: Villager = _world.entities["tom"]
	assert_false(_use("dream", {"target": "tom"})["done"])
	assert_false(_use("dream", {"target": "tom", "text": " \n "})["done"])
	assert_false(_use("dream", {"target": "tom", "text": "a".repeat(121)})["done"])
	var text := "A bridge of light\nled over the sea"
	assert_true(_use("dream", {"target": "tom", "text": text})["done"])
	assert_false(_use("dream", {"target": "tom", "text": "More"})["done"], "one at a time")
	assert_eq(tom.dream, "A bridge of light led over the sea")
	var trust := tom.trust
	_world.day_started.emit(_world, tom)
	assert_eq(_told, [["dream", ["tom"], "Tom dreamed: A bridge of light led over the sea"]])
	assert_eq(tom.dream, "")
	assert_eq(tom.trust, trust, "it's only a dream")
	_world.day_started.emit(_world, tom)
	assert_eq(_told.size(), 1)


func test_clients_see_who_is_dreaming() -> void:
	var speed := Speed.new(_config["seconds_per_tick"])
	var tom: Villager = _world.entities["tom"]
	_use("dream", {"target": "tom", "text": "The sea"})
	tom.activity = ""
	assert_does_not_have(Messages.snapshot(_world, speed), "dreaming", "still awake")
	tom.activity = "sleep"
	assert_eq(Messages.snapshot(_world, speed)["dreaming"], ["tom"])
	_world.day_started.emit(_world, tom)
	assert_does_not_have(Messages.snapshot(_world, speed), "dreaming")


func test_both_are_saved() -> void:
	_use("omen", {"hour": 22})
	_use("dream", {"target": "tom", "text": "The sea"})
	var copy := Omens.new()
	copy.load_state(JSON.parse_string(JSON.stringify(_world.omens.save_state())))
	assert_eq(copy.save_state(), _world.omens.save_state())
	var tom: Villager = _world.entities["tom"]
	assert_eq(tom.save_state()["dream"], "The sea")
	copy.load_state({})
	assert_false(copy.is_planned(), "older saves have none")
