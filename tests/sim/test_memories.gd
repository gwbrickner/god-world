extends GutTest
## What the sim tells the brain that villagers will remember.

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Memories := preload("res://memories.gd")
const Meetings := preload("res://meetings.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440


class PretendBrain:
	extends BrainLink
	var is_there := true
	var got: Array[Dictionary] = []  # whole messages

	func is_open() -> bool:
		return is_there

	func send(type: String, body: Dictionary, tick := -1) -> void:
		var id := "sim-%d" % got.size()
		got.append({"v": 1, "type": type, "id": id, "tick": tick, "body": body})

	func lines() -> Array:
		return got.map(func(m: Dictionary) -> String: return m["body"]["text"])


var _world: World
var _brain: PretendBrain
var _memories: Memories
var _meetings: Array[Meetings] = []
var _orders := Orders.new()
var _tom: Villager
var _mira: Villager


func before_each() -> void:
	_world = _new_world()
	_brain = PretendBrain.new()
	_memories = _watch(_world, _brain)
	_tom = _world.entities["tom"]
	_mira = _world.entities["mira"]


func _new_world() -> World:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	return world


## What talks were about is tested in test_meetings.gd. Here nobody asks.
func _watch(world: World, brain: BrainLink) -> Memories:
	var config := Content.load_object("config", "world")
	var memories := Memories.new(world, brain, config["memory_importance"])
	var nobody := PretendBrain.new()
	nobody.is_there = false
	_meetings.append(Meetings.new(world, Thoughts.new(nobody, config), memories))
	return memories


func _order(action: String, target: Variant, until := 0) -> void:
	var order := {"scope": {"villagers": ["tom"]}, "action": action, "target": target}
	if until > 0:
		order["until_tick"] = until
	assert_eq(_orders.hand_out(order, _world), "")


func _start_talk(until: int) -> void:
	_tom.start_talking(_mira, until)
	_mira.start_talking(_tom, until)


func _body() -> Dictionary:
	assert_eq(_brain.got.size(), 1)
	return _brain.got[0]["body"] if _brain.got.size() == 1 else {}


func test_a_talk_is_remembered_by_both_when_it_ends() -> void:
	_start_talk(3)
	_world.step()
	_world.step()
	assert_eq(_brain.got, [] as Array[Dictionary])
	_world.step()
	var body := _body()
	assert_eq(body["text"], "Mira and Tom talked at the Holt house")
	assert_eq(body["villager_ids"], ["mira", "tom"])
	assert_eq([body["kind"], body["importance"]], ["talk", 0.4])
	assert_eq(body["related_ids"], ["holt_house"])
	assert_eq(_brain.got[0]["tick"], 3, "when it happened")


func test_a_talk_cut_short_by_an_order_is_remembered_too() -> void:
	_start_talk(100)
	_order("go_to", "well")
	assert_eq(
		_brain.lines(),
		[
			"Tom and Mira talked at the Holt house",
			"The god told Tom to walk to the well, and Tom obeyed",
		]
	)
	_world.step()
	assert_eq(_brain.got.size(), 2, "only once")


func test_orders() -> void:
	_order("go_to", "well", 360)
	_order("go_home", null)
	_order("carry_on", null)
	_order("carry_on", null)  # no order left to cancel, so nothing happened
	_order("go_to", "food_store", 2 * DAY)
	assert_eq(
		_brain.lines(),
		[
			"The god told Tom to wait at the well until 12:00, and Tom obeyed",
			"The god told Tom to go home, and Tom obeyed",
			"The god told Tom to go back to their own routine, and Tom obeyed",
			(
				"The god told Tom to wait at the food store until spring day 3, year 1, 06:00,"
				+ " and Tom obeyed"
			),
		]
	)
	var body: Dictionary = _brain.got[0]["body"]
	assert_eq(
		[body["villager_ids"], body["related_ids"], body["kind"]], [["tom"], ["well"], "order"]
	)
	assert_false("related_ids" in _brain.got[1]["body"])


func test_a_need_is_remembered_once_when_it_gets_urgent() -> void:
	_order("go_to", "well", 600)  # so that he doesn't go and eat first
	_brain.got.clear()
	_tom.set_need("hunger", 15.05)
	_world.step()
	assert_eq(_body()["text"], "Tom was very hungry")
	assert_eq([_body()["kind"], _body()["villager_ids"]], ["need", ["tom"]])
	_world.step()
	_world.step()
	assert_eq(_brain.got.size(), 1)


func test_a_need_without_its_own_wording() -> void:
	_world.need_got_urgent.emit(_world, _tom, {"id": "hope"})
	assert_eq(_body()["text"], "Tom's hope got urgent")


func test_villagers_who_share_a_first_name_are_told_apart() -> void:
	_mira.name = "Tom Reed"
	_start_talk(1)
	_world.step()
	assert_string_starts_with(_body()["text"], "Tom Reed and Tom Holt talked")


func test_without_a_brain_nothing_waits() -> void:
	_brain.is_there = false
	_start_talk(1)
	_world.step()
	_brain.is_there = true
	_world.step()
	assert_eq(_brain.got, [] as Array[Dictionary])


## With orders on the way, so there's a bit of everything.
func test_days_send_the_same_events_at_both_detail_levels() -> void:
	var worlds := [_world, _new_world()]
	var brains := [_brain, PretendBrain.new()]
	var other := _watch(worlds[1], brains[1])
	worlds[1].world_id = worlds[0].world_id  # chance goes by it
	worlds[1].set_light(true)
	var everyone := {"scope": {"all": true}, "action": "go_to", "target": "well"}
	for i in 2 * DAY:
		for world: World in worlds:
			if i == 200:
				_orders.hand_out(everyone, world)
			if i == 700:
				_orders.hand_out(everyone.merged({"until_tick": 5000}), world)
			world.step()
	var seen := []
	for brain: PretendBrain in brains:
		var events := []
		for message in brain.got:
			var body: Dictionary = message["body"].duplicate()
			body.erase("event_id")
			events.append([message["tick"], body])
		seen.append(events)
	assert_eq(seen[0], seen[1])
	assert_not_null(other)
	var kinds := _brain.got.map(func(m: Dictionary) -> String: return m["body"]["kind"])
	for kind: String in ["talk", "order", "need"]:
		assert_has(kinds, kind)
	_check_messages()


func _check_messages() -> void:
	var schemas := MessageSchemas.new()
	var ids := {}
	for message in _brain.got:
		assert_eq(schemas.check(JSON.parse_string(JSON.stringify(message))), "")
		ids[message["body"]["event_id"]] = true
	assert_eq(ids.size(), _brain.got.size(), "every event has its own id")
	gut.p("%d events, such as: %s" % [_brain.got.size(), _brain.lines().slice(0, 4)])
