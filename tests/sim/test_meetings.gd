extends GutTest
## Asking the brain how a talk went, and what that does to the two (decision 0022).

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Meetings := preload("res://meetings.gd")
const Memories := preload("res://memories.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Plans := preload("res://plans.gd")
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

	func meetings() -> Array:
		return got.filter(
			func(m: Dictionary) -> bool:
				return m["type"] == "thought_request" and m["body"]["trigger"]["kind"] == "meeting"
		)

	## What the talks are remembered as, each with its tick.
	func talks() -> Array:
		var found := []
		for message in got:
			if message["type"] == "memory_event" and message["body"]["kind"] == "talk":
				found.append([message["tick"], message["body"]["text"]])
		return found

	## With a `tone`, or "" for a failure.
	func answer(world: World, request: Dictionary, tone: String) -> void:
		var body := {
			"re": request["request_id"],
			"villager_id": request["villager"]["id"],
			"status": "failed"
		}
		if not tone.is_empty():
			var partner: String = request["others"][0]["id"]
			body.merge({"action": "talk_to", "target": partner, "reason": "It's nice to talk."})
			body.merge({"summary": "They talked about the rain", "tone": tone})
			body["status"] = "ok"
		received.emit(world, "action_response", body)


var _world: World
var _brain: PretendBrain
var _listeners: Array


func before_each() -> void:
	_listeners = []
	_world = _new_world()
	_brain = _add_brain(_world)


func _new_world(walk_speed := 0.0, has_rule := false) -> World:
	var config := Content.load_object("config", "world").duplicate(true)
	config["talks"]["on"] = has_rule
	if walk_speed > 0.0:
		config["walk_speed"] = walk_speed
	var world := NewWorld.create(config)
	assert_eq(NewWorld.populate(world), "")
	return world


func _add_brain(world: World) -> PretendBrain:
	var brain := PretendBrain.new()
	var config := Content.load_object("config", "world")
	var thoughts := Thoughts.new(brain, config)
	var memories := Memories.new(world, brain)
	_listeners.append(Meetings.new(world, thoughts, memories, config))
	_listeners.append(Plans.new(world, thoughts))
	return brain


## Runs until two villagers talk, and returns the request about it.
func _meeting() -> Dictionary:
	for i in DAY:
		_world.step()
		if not _brain.meetings().is_empty():
			return _brain.meetings()[0]["body"]
	fail_test("nobody talked all day")
	return {}


func test_a_talk_asks_once_about_the_two_of_them() -> void:
	var request := _meeting()
	assert_eq(_brain.meetings().size(), 1)
	var a: Villager = _world.entities[request["villager"]["id"]]
	var b: Villager = _world.entities[a.talk_partner]
	assert_does_not_have(request, "mood")
	assert_eq(request["others"].size(), 1)
	var other: Dictionary = request["others"][0]
	assert_eq([other["id"], other["name"], other["traits"]], [b.id, b.name, b.traits])
	assert_eq(other["relationship"], _world.relationships.score(a, b))
	assert_eq(other["needs"], b.needs)
	assert_string_starts_with(request["trigger"]["detail"], "talking with %s at the " % b.name)
	assert_eq(request["menu"].size(), 1)
	assert_eq(request["menu"][0]["targets"], [{"id": b.id, "label": b.name}])


func test_the_lazy_and_set_in_their_ways_are_asked_about_fewer_talks() -> void:
	var asked := []
	for level: float in [1.0, 0.0]:
		before_each()
		for villager: Villager in _world.entities_of("villager"):
			villager.traits.merge({"curious": level, "driven": level}, true)
		var talks := []
		var on_talk := func(world: World, a: Villager, b: Villager) -> void:
			if world.ageing.thinks_freely(a) or world.ageing.thinks_freely(b):
				talks.append(a.id)
		_world.talk_started.connect(on_talk)
		for i in 2 * DAY:
			_world.step()
		asked.append(_brain.meetings().size() / float(talks.size()))
	assert_eq(asked[0], 1.0, "about every talk")
	assert_gt(_brain.talks().size(), 0, "small talk is remembered, without waiting for an answer")
	assert_between(asked[1], 0.1, 0.6)


func test_by_rule_the_model_gets_the_mood_and_its_answer_changes_nothing() -> void:
	_listeners = []
	_world = _new_world(0.0, true)
	_brain = _add_brain(_world)
	var request := _meeting()
	assert_eq(request["mood"], _world.talks.mood)
	var a: Villager = _world.entities[request["villager"]["id"]]
	var b: Villager = _world.entities[request["others"][0]["id"]]
	var after := _world.relationships.score(a, b)
	assert_eq(request["others"][0]["relationship"], after, "it counted when they started")
	_brain.answer(_world, request, "tense")
	assert_eq(_world.relationships.score(a, b), after)


func test_without_the_rule_how_it_went_changes_how_they_feel() -> void:
	for tone: String in ["warm", "tense", "neutral", ""]:
		before_each()
		var request := _meeting()
		var a: Villager = _world.entities[request["villager"]["id"]]
		var b: Villager = _world.entities[request["others"][0]["id"]]
		var before := _world.relationships.score(a, b)
		_brain.answer(_world, request, tone)
		_brain.answer(_world, request, tone)  # only the first counts
		var rules: Dictionary = Content.load_object("config", "world")["relationships"]
		var steps := {"warm": rules["warm_step"], "tense": -rules["tense_step"]}
		var step: float = steps.get(tone, 0.0)
		assert_almost_eq(_world.relationships.score(b, a), before + step, 0.0001, tone)


func test_without_a_brain_they_still_talk() -> void:
	_brain.is_there = false
	var talks := []
	_world.talk_started.connect(
		func(_w: World, a: Villager, b: Villager) -> void: talks.append([a.id, b.id])
	)
	for i in DAY:
		_world.step()
	assert_gt(talks.size(), 0)
	assert_eq(_brain.got.size(), 0)
	assert_eq(_world.relationships.save_rows(), [])


## Runs until the talk is over, and returns its last tick.
func _finish_talk(request: Dictionary) -> int:
	var villager: Villager = _world.entities[request["villager"]["id"]]
	while villager.activity == "talk":
		_world.step()
	return _world.tick


func test_a_talk_is_remembered_once_with_what_it_was_about() -> void:
	var request := _meeting()
	_brain.answer(_world, request, "warm")
	assert_eq(_brain.talks(), [], "they're still talking")
	var ended := _finish_talk(request)
	_world.step()
	assert_eq(_brain.talks().size(), 1)
	assert_eq(_brain.talks()[0][0], ended)
	assert_string_ends_with(_brain.talks()[0][1], ": They talked about the rain")
	assert_string_contains(_brain.talks()[0][1], " talked at the ")


func test_a_slow_answer_is_waited_for() -> void:
	for tone: String in ["warm", ""]:
		before_each()
		var request := _meeting()
		var ended := _finish_talk(request)
		for i in 5:
			_world.step()
		assert_eq(_brain.talks(), [], "no answer yet")
		_brain.answer(_world, request, tone)
		assert_eq(_brain.talks().size(), 1)
		assert_eq(_brain.talks()[0][0], ended, "when they talked, not when it was answered")
		assert_eq(": They talked" in _brain.talks()[0][1], tone == "warm")


func test_a_talk_is_remembered_even_if_the_brain_restarts_during_it() -> void:
	var request := _meeting()
	_brain.lost.emit()
	_brain.answer(_world, request, "warm")  # nobody is waiting for it any more
	_finish_talk(request)
	assert_eq(_brain.talks().size(), 1)
	assert_false(": " in _brain.talks()[0][1])


func test_a_morning_plan_lists_everyone_else() -> void:
	_world.step()
	var others: Array = _brain.got[0]["body"]["others"]
	assert_eq(others.size(), 7)
	assert_does_not_have(others[0], "needs")
	assert_does_not_have(
		others.map(func(o: Dictionary) -> String: return o["id"]),
		_brain.got[0]["body"]["villager"]["id"]
	)


func test_with_many_others_only_the_strongest_feelings_are_listed() -> void:
	var tom: Villager = _world.entities["tom"]
	for i in 10:
		var extra: Villager = _world.spawn("villager", "extra_%d" % i)
		extra.load_state(_world.entities["ana"].save_state())
	_world.relationships.load_rows([["extra_9", "tom", -0.9], ["extra_8", "tom", 0.1]])
	_listeners.append(Thoughts.new(_brain, Content.load_object("config", "world")))
	var others := _world.entities_of("villager")
	others.erase(tom)
	assert_eq(others.size(), 17)
	_listeners[-1].ask(_world, tom, {"kind": "morning_plan"}, [], _ignore, others)
	var ids: Array = _brain.got[-1]["body"]["others"].map(
		func(o: Dictionary) -> String: return o["id"]
	)
	assert_eq(ids.size(), 12)
	assert_eq(ids[0], "extra_9", "a rival matters most here")
	assert_has(ids, "mira", "family")
	assert_has(ids, "extra_8")


func _ignore(_answered_world: World, _body: Dictionary) -> void:
	pass


func test_days_of_talks_are_the_same_at_both_detail_levels() -> void:
	var worlds := [_new_world(2.3), _new_world(2.3)]
	worlds[1].world_id = worlds[0].world_id  # chance goes by it
	var brains := [_add_brain(worlds[0]), _add_brain(worlds[1])]
	worlds[1].set_light(true)
	var answered := [0, 0]
	for i in 3 * DAY:
		for w in 2:
			worlds[w].step()
			var asked: Array = brains[w].meetings() if i % 7 == 0 else []
			while answered[w] < asked.size():
				var tone: String = ["warm", "tense", "warm", ""][answered[w] % 4]
				brains[w].answer(worlds[w], asked[answered[w]]["body"], tone)
				answered[w] += 1
		for villager: Villager in worlds[0].entities_of("villager"):
			var other: Villager = worlds[1].entities[villager.id]
			if villager.activity != other.activity or villager.needs != other.needs:
				fail_test("%s differs at tick %d" % [villager.id, i])
				return
	assert_eq(brains[0].got, _with_ids_of(brains[1].got, brains[0].got))
	var scores: Array = worlds[0].relationships.save_rows()
	assert_eq(scores, worlds[1].relationships.save_rows())
	assert_gt(scores.size(), 0)
	gut.p("%d talks in 3 days, scores now: %s" % [answered[0], scores])
	var schemas := MessageSchemas.new()
	for message: Dictionary in brains[0].got:
		assert_eq(schemas.check(JSON.parse_string(JSON.stringify(message))), "")


## Request and event ids don't have to match, only the rest.
func _with_ids_of(messages: Array, others: Array) -> Array:
	for i in mini(messages.size(), others.size()):
		for key: String in ["request_id", "event_id"]:
			if key in messages[i]["body"] and key in others[i]["body"]:
				messages[i]["body"][key] = others[i]["body"][key]
	return messages
