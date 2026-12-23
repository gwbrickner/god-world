extends GutTest
## Who near a villager matters most to them, in a snapshot (#532).

const Closeness := preload("res://closeness.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _world: World


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	var x := 0.0
	for villager: Villager in _world.entities_of("villager"):
		villager.activity = "idle"
		villager.position = Vector2(x, 30.0)  # each on their own
		x += 10.0


func _by(id: String, others: Array) -> void:
	for i in others.size():
		_world.entities[others[i]].position = _world.entities[id].position + Vector2(i + 1.0, 0.0)


## Until they feel like this about each other.
func _feel(a: String, b: String, tone: String, times := 12) -> void:
	for i in times:
		_world.relationships.nudge(_world.entities[a], _world.entities[b], tone)


func test_a_mourner_comes_first_then_a_partner_a_rival_and_a_friend() -> void:
	_by("mira", ["jory", "oskar"])
	_feel("mira", "jory", "warm")
	assert_eq(Closeness.all(_world)["mira"], {"id": "jory", "how": "friend"})
	_feel("mira", "oskar", "tense")
	assert_eq(Closeness.all(_world)["mira"], {"id": "oskar", "how": "rival"})
	assert_eq(_world.relationships.partner_of("mira"), "tom")
	_by("mira", ["jory", "oskar", "tom"])
	assert_eq(Closeness.all(_world)["mira"], {"id": "tom", "how": "couple"})
	_world.entities["jory"].mourning["Wren Reed"] = 5000
	assert_eq(Closeness.all(_world)["mira"], {"id": "jory", "how": "comforts"})
	assert_ne(Closeness.all(_world)["jory"]["how"], "comforts", "nobody comforts back")


func test_nobody_for_whoever_walks_sleeps_or_is_far_away() -> void:
	_feel("mira", "jory", "warm")
	assert_eq(Closeness.all(_world), {})
	_by("mira", ["jory"])
	assert_eq(Closeness.all(_world).keys().size(), 2)
	_world.entities["jory"].activity = "sleep"
	assert_eq(Closeness.all(_world), {})


func test_the_snapshot_has_it() -> void:
	_by("mira", ["jory"])
	_feel("mira", "jory", "warm")
	_world.entities["mira"].mourning["Wren Reed"] = 5000
	_world.entities["mira"].set_trust(0.9)
	_world.entities["jory"].set_trust(0.5)
	_world.entities["tom"].set_trust(0.9)
	_world.entities["tom"].fear = 0.8
	var speed := Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
	var found := {}
	for one: Dictionary in Messages.snapshot(_world, speed)["villagers"]:
		found[one["id"]] = one
	assert_eq(found["jory"]["beside"], {"id": "mira", "how": "comforts"})
	assert_eq([found["mira"]["mourns"], found["mira"]["feels"]], [true, "trust"])
	assert_eq(found["tom"]["feels"], "fear", "fear shows more")
	for key: String in ["mourns", "feels"]:
		assert_does_not_have(found["jory"], key)
	assert_does_not_have(found["tom"], "beside")
