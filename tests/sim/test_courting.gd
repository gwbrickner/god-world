extends GutTest
## Courting, proposals and weddings (decision 0040).

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const Courting := preload("res://courting.gd")
const Families := preload("res://families.gd")
const Memories := preload("res://memories.gd")
const Messages := preload("res://client_messages.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Orders := preload("res://orders.gd")
const Plans := preload("res://plans.gd")
const SaveStore := preload("res://save_store.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DIR := "user://gut_courting_saves"


class PretendBrain:
	extends BrainLink
	var got: Array[Dictionary] = []  # whole messages

	func is_open() -> bool:
		return true

	func send(type: String, body: Dictionary, tick := -1) -> void:
		var id := "sim-%d" % got.size()
		got.append({"v": 1, "type": type, "id": id, "tick": tick, "body": body})


var _config: Dictionary
var _world: World
var _brain: PretendBrain
var _listeners: Array
var _tom: Villager
var _mira: Villager
var _ana: Villager


## Tom and Mira aren't married here and Ana is younger, so that any two of the three can court.
func before_each() -> void:
	_config = Content.load_object("config", "world")
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_world.relationships.set_stage("mira", "tom", "")
	_brain = PretendBrain.new()
	_listeners = [Memories.new(_world, _brain)]
	_tom = _world.entities["tom"]
	_mira = _world.entities["mira"]
	_ana = _world.entities["ana"]
	_ana.age = 35.0  # close enough to both
	_like("mira", "tom", 0.7)


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func test_from_close_friends_to_married() -> void:
	assert_eq(_offer(_tom), {"ask": [{"id": "mira", "name": "Mira Holt", "step": "court"}]})
	assert_true(_choose(_tom, "court", "mira"))
	assert_eq(_offer(_tom), {}, "one question at a time")
	assert_eq(_offer(_mira), {"answer": {"id": "tom", "name": "Tom Holt", "step": "court"}})
	assert_true(_choose(_mira, "accept", "tom"))
	assert_eq(_stage(), "courting")
	assert_eq(_offer(_mira), {"can_end": {"id": "tom", "name": "Tom Holt"}})
	_run(3 * DAY)
	assert_eq(_offer(_mira)["ask"], [{"id": "tom", "name": "Tom Holt", "step": "propose"}])
	assert_true(_choose(_mira, "propose", "tom"))
	assert_true(_choose(_tom, "accept", "mira"))
	assert_eq(_stage(), "engaged")
	assert_false("ask" in _offer(_tom))
	assert_eq(_world.courting.weddings(_world), [])
	_run_to_wedding()
	assert_eq(_world.tick / DAY, 5, "two days later")
	for villager: Villager in [_tom, _mira, _ana]:
		assert_eq([villager.activity, villager.is_walking()], ["wedding", false], "there in time")
	_run(30)
	for villager: Villager in _world.entities_of("villager"):
		if not _world.ageing.stays_home(villager):
			assert_eq(villager.activity, "wedding", villager.id)
	assert_eq(Messages.activity_text(_ana, _world), "at the wedding of Mira Holt and Tom Holt")
	assert_eq(Messages.activity_text(_tom, _world), "about to marry Mira Holt")
	_run(30)
	assert_eq(_stage(), "married")
	assert_eq(_offer(_tom), {})
	assert_ne(_tom.activity, "wedding")
	assert_has(_world.chronicle.lines_since(-1, 20), "Mira and Tom got married")
	var weddings := _memories_of("wedding")
	assert_eq(weddings[0]["villager_ids"], ["mira", "tom"])
	assert_has(weddings[1]["villager_ids"], "ana")
	assert_eq([weddings[0]["importance"], weddings[1]["importance"]], [0.9, 0.4])
	var schemas := MessageSchemas.new()
	for message in _brain.got:
		assert_eq(schemas.check(JSON.parse_string(JSON.stringify(message))), "", str(message))


func test_who_can_be_asked() -> void:
	_like("ana", "tom", 0.59)
	assert_eq(_asks(_tom), ["mira"], "close friends only")
	_like("ana", "tom", 0.9)
	_like("lise", "tom", 0.9)
	_like("elsie", "ana", 0.9)
	_like("ana", "jory", 0.9)
	assert_eq(_asks(_tom), ["ana", "mira"], "not Lise, who is married")
	assert_eq(_asks(_ana), ["tom"], "no children, and not their own")
	_mira.age = 17.0
	assert_eq(_asks(_tom), ["ana"], "nobody under 18")
	assert_eq(_offer(_mira), {})
	_mira.age = 27.0
	_ana.age = _tom.age + 15.0
	assert_eq(_asks(_tom), ["ana", "mira"])
	_ana.age += 1.0
	assert_eq(_asks(_tom), ["mira"], "nobody more than 15 years older or younger")
	assert_eq(_asks(_ana), [])
	_ana.age = 35.0
	_world.relationships.set_stage("ana", "mira", "engaged")
	assert_eq(_asks(_tom), [], "nobody who is engaged")
	_world.relationships.set_stage("ana", "mira", "courting")
	assert_eq(_asks(_tom), ["ana", "mira"], "but someone courting can be won over")


func test_relatives_cant_court() -> void:
	var family := {"b": ["a"], "c": ["a"], "d": ["b"], "e": ["c"], "f": ["d"], "g": ["e"]}
	for id: String in ["a", "b", "c", "d", "e", "f", "g"]:
		var one := _world.spawn("villager", id) as Villager
		one.parents.assign(family.get(id, []))
	var related := func(a: String, b: String) -> bool:
		return Families.are_related(_world.entities[a], _world.entities[b], _world)
	assert_true(related.call("a", "b"), "parent")
	assert_true(related.call("b", "c"), "sibling")
	assert_true(related.call("a", "f"), "great-grandparent")
	assert_true(related.call("c", "d"), "aunt or uncle")
	assert_true(related.call("d", "e"), "cousin")
	assert_false(related.call("f", "g"), "second cousin")
	assert_false(related.call("tom", "mira"))
	_world.deaths.die(_world.entities["a"], "old_age", _world)
	assert_true(related.call("d", "e"), "also when what they share is a dead grandparent")


func test_a_no_is_remembered_and_blocks_asking_for_some_days() -> void:
	_choose(_tom, "court", "mira")
	assert_true(_choose(_mira, "decline", "tom"))
	assert_eq(_stage(), "")
	assert_eq(_asks(_tom), [])
	assert_eq(_asks(_mira), ["tom"], "they can still change their mind")
	var memory: Dictionary = _memories_of("courtship")[0]
	assert_eq(memory["villager_ids"], ["mira", "tom"])
	assert_eq(memory["text"], "Tom asked Mira to court and was turned down")
	assert_eq(memory["importance"], 0.6)
	_run(5 * DAY - 1)
	assert_eq(_asks(_tom), [])
	_run(1)
	_like("mira", "tom", 0.7)
	assert_eq(_asks(_tom), ["mira"])


func test_a_declined_proposal_keeps_them_courting() -> void:
	_court()
	_run(3 * DAY)
	_choose(_tom, "propose", "mira")
	assert_true(_choose(_mira, "decline", "tom"))
	assert_eq(_stage(), "courting")
	assert_false("ask" in _offer(_tom))


func test_a_question_nobody_answers_is_forgotten() -> void:
	_run(30)
	_choose(_tom, "court", "mira")
	_run(2 * DAY)
	assert_has(_offer(_mira), "answer")
	_run(DAY)
	assert_does_not_have(_offer(_mira), "answer")
	assert_eq(_asks(_tom), ["mira"], "without a wait")


func test_it_ends_when_one_of_them_wants_it_to_or_they_stop_getting_along() -> void:
	_court()
	assert_true(_choose(_mira, "end", "tom"))
	assert_eq(_stage(), "")
	assert_eq(_memories_of("courtship")[-1]["text"], "Mira broke up with Tom")
	_court()
	_like("mira", "tom", 0.2)
	_world.step()
	assert_eq(_stage(), "courting")
	_like("mira", "tom", 0.19)
	_world.step()
	assert_eq(_stage(), "")
	assert_string_contains(_memories_of("courtship")[-1]["text"], "didn't get along")


func test_someone_courting_can_be_won_over() -> void:
	_court()
	_like("ana", "mira", 0.8)
	assert_true(_choose(_ana, "court", "mira"))
	assert_eq(_offer(_mira)["answer"]["id"], "ana")
	assert_true(_choose(_mira, "accept", "ana"))
	assert_eq(_world.relationships.partner_of("mira"), "ana")
	assert_eq(_world.relationships.partner_of("tom"), "")


func test_only_what_was_offered_can_be_chosen() -> void:
	for choice: String in ["propose", "accept", "decline", "end", "marry"]:
		assert_false(_choose(_tom, choice, "mira"), choice)
	assert_false(_choose(_tom, "court", "lise"))
	assert_false(_choose(_tom, "court", "nobody"))
	assert_eq(_world.courting.save_rows(), [])


func test_a_couple_spends_its_free_time_and_meals_together() -> void:
	_court()
	var together := 0
	var free := 0
	var side_by_side := 0
	for i in 3 * DAY:
		_world.step()
		_like("mira", "tom", 0.7)
		if _tom.is_walking() or _mira.is_walking():
			continue
		var distance := _tom.position.distance_to(_mira.position)
		if _tom.activity == "wander" and _mira.activity == "wander":
			free += 1
			together += int(distance <= 4.0)
		if _tom.activity == "eat" and _mira.activity == "eat":
			side_by_side += int(distance <= 1.5)
	assert_gt(free, 60)
	assert_gt(together, free * 3 / 4, "of %d free minutes" % free)
	assert_gt(side_by_side, 0)


func test_a_wedding_waits_for_both() -> void:
	_court()
	_run(3 * DAY)
	_choose(_tom, "propose", "mira")
	_choose(_mira, "accept", "tom")
	_run_to_wedding()
	_world.ageing._fall_ill(_mira, _world)
	_mira.ill_until = _world.tick + 90
	_run(60)
	assert_eq(_stage(), "engaged")
	assert_eq(_world.courting.weddings(_world), [], "put off")
	assert_ne(_ana.activity, "wedding")
	_mira.ill_until = 0
	_run_to_wedding()
	_run(60)
	assert_eq(_stage(), "married")


func test_when_one_dies_the_other_can_court_again() -> void:
	_court()
	_like("ana", "tom", 0.8)
	_world.deaths.die(_mira, "old_age", _world)
	assert_eq(_world.courting.save_rows(), [])
	assert_eq(_asks(_tom), ["ana"])
	_run(2)


func test_the_god_can_forbid_a_match_and_take_it_back() -> void:
	var orders := Orders.new()
	var menu := func() -> Array:
		return orders.menu(_world).map(func(e: Dictionary) -> String: return e["id"])
	assert_has(menu.call(), "forbid_match")
	assert_does_not_have(menu.call(), "allow_match", "nothing to take back")
	_court()
	assert_eq(orders.hand_out(_match("forbid_match"), _world), "")
	assert_eq(_stage(), "", "it ends what there was")
	assert_eq([_offer(_tom), _offer(_mira)], [{}, {}])
	assert_eq([_tom.order, _mira.order], [{}, {}], "nothing to carry out")
	var memory: Dictionary = _memories_of("god")[-1]
	assert_eq(memory["text"], "The god forbade Mira and Tom to court")
	assert_eq(memory["villager_ids"], ["mira", "tom"])
	assert_has(menu.call(), "allow_match")
	assert_eq(orders.hand_out(_match("allow_match"), _world), "")
	assert_eq(_asks(_tom), ["mira"])


func test_orders_about_a_match_that_make_no_sense() -> void:
	var orders := Orders.new()
	_world.relationships.set_stage("mira", "tom", "married")
	assert_eq(
		orders.hand_out(_match("forbid_match"), _world),
		"Mira Holt and Tom Holt are already married"
	)
	assert_string_contains(orders.hand_out(_match("allow_match"), _world), "nobody forbade")
	var everyone := _match("forbid_match").merged({"scope": {"all": true}}, true)
	assert_string_contains(orders.hand_out(everyone, _world), "which one villager")
	var alone := _match("forbid_match").merged({"target": "mira"}, true)
	assert_string_contains(orders.hand_out(alone, _world), "two different")


func test_morning_plans_carry_it() -> void:
	var thoughts := Thoughts.new(_brain, _config)
	_listeners.append_array([thoughts, Plans.new(_world, thoughts)])
	_world.step()
	var request := _request_of("tom")
	assert_eq(request["courtship"], _offer(_tom))
	assert_does_not_have(_request_of("lise"), "courtship")
	assert_eq(MessageSchemas.new().check(JSON.parse_string(JSON.stringify(_brain.got[0]))), "")
	var body := {
		"re": request["request_id"],
		"villager_id": "tom",
		"status": "ok",
		"action": "go_to",
		"target": "well",
		"reason": "I'll ask.",
		"courtship": {"choice": "court", "villager_id": "mira"},
	}
	_brain.received.emit(_world, "action_response", body)
	assert_has(_offer(_mira), "answer")
	assert_eq(_tom.goals.size(), 1, "it takes no free time")


func test_everything_about_it_is_saved() -> void:
	_court()
	_like("ana", "mira", 0.8)
	_choose(_ana, "court", "mira")
	_world.courting.forbid(_ana, _tom, _world)
	_world.courting._blocked["tom ana"] = 9999
	_world.step()
	var store := SaveStore.new(DIR)
	assert_true(store.write(_world), store.error)
	var loaded := NewWorld.create(_config)
	assert_eq(loaded.restore(store.read(store.path_for(_world.world_id))), "")
	assert_eq(loaded.courting.save_rows().size(), 4)
	assert_eq(loaded.courting.save_rows(), _world.courting.save_rows())
	assert_eq(loaded.courting.offer(loaded.entities["mira"], loaded), _offer(_mira))


func _match(id: String) -> Dictionary:
	return {"scope": {"villagers": ["mira"]}, "action": id, "target": "tom"}


func _court() -> void:
	assert_true(_choose(_tom, "court", "mira"))
	assert_true(_choose(_mira, "accept", "tom"))


func _like(a: String, b: String, score: float) -> void:
	var rows := _world.relationships.save_rows().filter(
		func(row: Array) -> bool: return row.slice(0, 2) != [a, b]
	)
	_world.relationships.load_rows(rows + [[a, b, score]])


func _offer(villager: Villager) -> Dictionary:
	return _world.courting.offer(villager, _world)


func _asks(villager: Villager) -> Array:
	return _offer(villager).get("ask", []).map(func(one: Dictionary) -> String: return one["id"])


func _choose(villager: Villager, choice: String, other: String) -> bool:
	return _world.courting.choose(villager, choice, other, _world)


func _stage() -> String:
	return _world.relationships.stage_of("tom")


func _memories_of(kind: String) -> Array:
	return (
		_brain
		. got
		. map(func(m: Dictionary) -> Dictionary: return m["body"])
		. filter(func(b: Dictionary) -> bool: return b.get("kind") == kind)
	)


func _request_of(id: String) -> Dictionary:
	for message in _brain.got:
		if message["type"] == "thought_request" and message["body"]["villager"]["id"] == id:
			return message["body"]
	return {}


func _run(ticks: int) -> void:
	for i in ticks:
		_world.step()


func _run_to_wedding() -> void:
	for i in 3 * DAY:
		_world.step()
		if not _world.courting.weddings(_world).is_empty():
			return
	fail_test("no wedding")
