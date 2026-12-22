extends GutTest
## One way to say that something happened (#380).

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _world: World
var _told: Array


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_told = []
	_world.happened.connect(
		func(_w: World, one: Dictionary, memory: String, heard: Dictionary) -> void:
			var ids := {}
			for importance: float in heard:
				ids[importance] = heard[importance].map(func(v: Villager) -> String: return v.id)
				ids[importance].sort()
			_told.append([one["kind"], one["text"], memory, ids])
	)


func test_a_birth_is_kept_and_everyone_but_the_smallest_remembers_it() -> void:
	(
		_world
		. births
		. on_the_way
		. append(
			{
				"parents": ["mira", "tom"],
				"due_tick": 5,
				"name": "Pip",
				"house": "holt_house",
				"traits": {"brave": 0.5, "curious": 0.5, "driven": 0.5, "kind": 0.5},
				"family": "holt",
				"surname": "Holt",
			}
		)
	)
	for i in 6:
		_world.step()
	var heard := {0.9: ["elsie", "mira", "tom"], 0.4: ["ana", "hanne", "jory", "lise", "oskar"]}
	assert_eq(_told, [["birth", "Pip Holt was born to Mira and Tom", "birth", heard]])
	assert_eq(_world.chronicle.history.size(), 1)
	assert_eq(_world.chronicle.history[0]["kind"], "birth")
	assert_eq(_world.chronicle.lines_since(-1, 9), ["Pip Holt was born to Mira and Tom"])


func test_a_death_is_remembered_by_who_was_close() -> void:
	_world.deaths.die(_world.entities["hanne"], "old_age", _world)
	assert_eq(_told[0][0], "death")
	assert_eq(_told[0][1], "Hanne Fenn died of old age at 62")
	assert_eq(_told[0][3], {0.9: ["oskar"]}, "her son")
	assert_eq(_world.chronicle.history[0]["villager_ids"], ["hanne"])


func test_a_wedding_means_more_to_the_couple_than_to_the_guests() -> void:
	_world.relationships.set_stage("mira", "tom", "")
	var guests := [_world.entities["ana"], _world.entities["hanne"]]
	_world.happenings.tell("wedding", "They married", ["mira", "tom"], _world, {"near": guests})
	assert_eq(_told[0][3], {0.9: ["mira", "tom"], 0.4: ["ana", "hanne"]})


func test_near_is_who_stands_there() -> void:
	for villager: Villager in _world.entities_of("villager"):
		villager.position = Vector2(55, 55)
	var well: Vector2 = _world.entities["well"].position
	_world.entities["jory"].position = well + Vector2(14, 0)
	_world.entities["ana"].position = well + Vector2(16, 0)
	_world.happenings.tell("wedding", "They married", ["mira", "tom"], _world, {"where": "well"})
	assert_eq(_told[0][3], {0.9: ["mira", "tom"], 0.4: ["jory"]})


func test_clients_get_what_is_new_and_nothing_old() -> void:
	var happenings: RefCounted = _world.happenings
	happenings.tell("land", "The forest recovered", [], _world, {"where": "forest_1"})
	assert_eq(happenings.count, 1)
	happenings.tell("birthday", "Tom turned 32", ["tom"], _world)
	assert_eq(happenings.count, 1, "that one is only a memory")
	happenings.tell("came_of_age", "Elsie came of age", ["elsie"], _world)
	var new: Array = Messages.happenings(happenings.since(1), _world)["happenings"]
	assert_eq(new.size(), 1)
	assert_eq([new[0]["kind"], new[0]["cause"]], ["came_of_age", "unknown"])
	assert_eq(new[0]["x"], _world.entities["elsie"].position.x)
	assert_does_not_have(new[0], "where")
	var all: Array = Messages.happenings(happenings.since(0), _world)["happenings"]
	assert_eq([all.size(), all[0]["where"]], [2, "forest_1"])
	assert_eq(happenings.since(2), [])
	for i in 80:
		happenings.tell("rats", "Rats", [], _world)
	assert_eq(happenings.since(0).size(), 50)
