extends "people_case.gd"
## The evening around the campfire (#646).

const AroundAFire := preload("res://client/around_a_fire.gd")
const Company := preload("res://client/company.gd")
const Fireside := preload("res://client/fireside.gd")

const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")

const EVENING := "spring day 1, year 1, 19:30"
const FIRE := {
	"id": "well",
	"looks_like": "campfire",
	"label": "",
	"x": 0.0,
	"z": 0.0,
	"radius": 1.5,
	"provides": []
}
## Two parents with two children, a couple, and two friends, and then more of them.
const FAMILIES := {
	"tom": "holt",
	"mira": "holt",
	"elsie": "holt",
	"finn": "holt",
	"ana": "reed",
	"otto": "reed",
	"ben": "fenn",
	"ida": "ash"
}
const CHILDREN := ["elsie", "finn"]
const TOGETHER := {"ana": "otto", "otto": "ana", "tom": "mira", "mira": "tom"}
const FRIENDS := {"ben": "ida", "ida": "ben"}


func _meet(extra := 0) -> Array:
	var who := []
	var everybody := FAMILIES.keys()
	for i in extra:
		everybody.append("more_%d" % i)
	for id: String in everybody:
		var body := "child" if id in CHILDREN else "adult"
		var family: String = FAMILIES.get(id, id)
		var one := {"id": id, "name": id.capitalize(), "family": family}
		who.append(one.merged({"looks": {"skin": 1, "hair": 1, "body": body}}))
		var about := {
			"id": id, "name": id, "family": family, "age": 30, "partner": null, "parents": []
		}
		if id in TOGETHER:
			about["partner"] = {"villager_id": TOGETHER[id], "stage": "married"}
		if id in CHILDREN:
			about["parents"] = ["tom", "mira"]
		_model.people[id] = about
	_model.apply("world_static", {"island_radius": 60.0, "places": [FIRE], "villagers": who}, 0)
	_model.people_version += 1
	return everybody


## All of these stand on one side of the fire, as the sim has them.
func _come(ids: Array, more := {}, changes := {}) -> void:
	_tick += 1
	var villagers := []
	for i in ids.size():
		var turn := -0.8 + i * 0.25
		var one := {"id": ids[i], "x": sin(turn) * 2.04, "z": cos(turn) * 2.04, "activity": ""}
		one.merge({"needs": {}, "place": "well", "doing": "talk"})
		if ids[i] in FRIENDS:
			one["beside"] = {"id": FRIENDS[ids[i]], "how": "friend"}
		villagers.append(one.merged(changes.get(ids[i], {}), true))
	var body := {"time_text": EVENING, "speed": SPEED, "villagers": villagers}
	_model.apply("snapshot", body.merged(more, true), _tick)
	_view._process(0.02)


func _sitting(ids: Array) -> Array:
	return ids.filter(func(id: String) -> bool: return _person(id).word() == "sit")


func _seat(id: String) -> int:
	return _view._fireside._who[id]


func _apart(one: int, other: int) -> int:
	return mini(absi(one - other), 8 - absi(one - other))


func test_everybody_sits_down_around_the_whole_ring() -> void:
	var ids := _meet()
	_come(ids)
	for i in 8:
		_come(ids)
		_wait(4.0)
	assert_eq(_sitting(ids).size(), 8)
	var turns := []
	for id: String in ids:
		var at := _flat(id)
		assert_between(at.length(), 1.9, 2.2)
		var way := -at
		var off := angle_difference(_view.bodies[id].rotation.y, atan2(way.x, way.y))
		assert_lt(absf(off), 0.3, "%s looks at the fire" % id)
		var ground := _model.hills.height_at(at.x, at.y)
		assert_almost_eq(_view.bodies[id].position.y - ground, 0.35, 0.03)
		turns.append(at.angle())
		for other: String in ids:
			if other != id:
				assert_gt(_flat(other).distance_to(at), 0.6)
	turns.sort()
	for i in 8:
		assert_lt(fposmod(turns[(i + 1) % 8] - turns[i], TAU), 1.5, "nowhere is it empty")


func test_families_and_friends_sit_together() -> void:
	var ids := _meet()
	_come(ids)
	_come(ids)
	assert_eq(_apart(_seat("ana"), _seat("otto")), 1)
	assert_eq(_apart(_seat("ben"), _seat("ida")), 1)
	assert_eq(_apart(_seat("elsie"), _seat("finn")), 1)
	assert_eq(_apart(_seat("tom"), _seat("mira")), 3, "the children are between them")
	for child: String in CHILDREN:
		var parent := mini(_apart(_seat(child), _seat("tom")), _apart(_seat(child), _seat("mira")))
		assert_eq(parent, 1)


func test_a_few_spread_out() -> void:
	_meet(4)
	var ids := ["more_0", "more_1", "more_2", "more_3"]
	_come(ids)
	_come(ids)
	for one: String in ids:
		for other: String in ids:
			if one != other:
				assert_gt(_apart(_seat(one), _seat(other)), 1)


func test_the_others_stand_in_the_gaps() -> void:
	var ids := _meet(8)
	_come(ids)
	for i in 8:
		_come(ids)
		_wait(4.0)
	assert_eq(_sitting(ids).size(), 8)
	assert_eq(_view._fireside._who.size(), 14, "two find no room, and stay where the sim has them")
	for one: String in _view._fireside._who:
		for other: String in _view._fireside._who:
			if one != other and _seat(one) >= 8:
				assert_gt(_flat(one).distance_to(_flat(other)), 0.79, "%s and %s" % [one, other])


func test_nobody_walks_through_the_fire() -> void:
	var ids := _meet(4)
	var closest := [INF]
	_come(ids)
	for i in 14:
		if i < 7:
			_come(ids)
		else:
			_come(ids, {}, _all(ids, {"x": 0.0, "z": -12.0, "place": null, "doing": "walk"}))
		for k in 100:
			_wait(1.0 / 30.0)
			for id: String in ids:
				closest[0] = minf(closest[0], _flat(id).length())
	assert_gt(closest[0], 1.3)


## The sim's way from one snapshot to the next may lead right through the fire then.
func test_nor_after_fast_speed_from_across_the_ring() -> void:
	var ids := _meet()
	var fast := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
	var closest := [INF]
	for side: float in [1.0, -1.0, 1.0]:
		var there := {}
		for i in ids.size():
			var turn := -0.8 + i * 0.25
			there[ids[i]] = {"x": sin(turn) * 2.04 * side, "z": cos(turn) * 2.04 * side}
		var away := {}
		for id: String in ids:
			away[id] = {"x": there[id]["x"] * -1.9, "z": there[id]["z"] * -1.9, "doing": "walk"}
			away[id]["place"] = null
		_come(ids, fast, away)
		_wait(2.0)
		_come(ids, {}, there)  # it stops, and they've just come from the other side
		for i in 7:
			for k in 100:
				_wait(1.0 / 30.0)
				for id: String in ids:
					closest[0] = minf(closest[0], _flat(id).length())
			_come(ids, {}, there)
		assert_eq(_sitting(ids).size(), 8)
	assert_gt(closest[0], 1.8)


func _all(ids: Array, change: Dictionary) -> Dictionary:
	var found := {}
	for id: String in ids:
		found[id] = change
	return found


func test_whoever_came_keeps_their_seat() -> void:
	var ids := _meet()
	_come(ids.slice(0, 5))
	_come(ids.slice(0, 5))
	var before: Dictionary = _view._fireside._who.duplicate()
	_come(ids)
	for id: String in before:
		assert_eq(_seat(id), before[id])
	_come(ids.slice(1))
	assert_does_not_have(_view._fireside._who, "tom")
	assert_does_not_have(_view._crowd._on_bench, "tom")
	assert_eq(_seat("mira"), before["mira"])


func test_not_by_day_not_in_a_storm_and_not_with_full_hands() -> void:
	var ids := _meet()
	for more: Dictionary in [
		{"time_text": "spring day 1, year 1, 15:00"},
		{"weather": {"kind": "storm"}},
		{"festival": {"until_tick": 99}},
		{"speed": {"mode": "fast", "until_tick": null, "until_text": null}},
	]:
		_come(ids)
		assert_eq(_view._fireside._who.size(), 8)
		_come(ids, more)
		assert_eq(_view._fireside._who.size(), 0, str(more))
	_come(ids, {}, {"tom": {"carrying": "wood"}, "ana": {"doing": "eat"}})
	assert_eq(_view._fireside._who.size(), 6)


func test_a_well_has_no_fireside() -> void:
	_meet()
	var well := FIRE.duplicate()
	well.erase("looks_like")
	var body := {"island_radius": 60.0, "places": [well], "villagers": []}
	_model.apply("world_static", body, _tick)
	_come(["ana", "otto"])
	assert_eq(_view._fireside._who.size(), 0)


## With the real sim and its first evening after a shipwreck, watched and unwatched.
func test_the_first_evening_of_a_real_world() -> void:
	for is_light: bool in [false, true]:
		var world := NewWorld.create(Content.load_object("config", "world"))
		assert_eq(NewWorld.populate(world, Content.default_dir(), "shipwreck"), "")
		world.set_light(is_light)
		while world.calendar.minute_of_day(world.tick) < 19 * 60:
			world.step()
		_model.apply("welcome", {"world_id": str(is_light), "time_text": "", "speed": SPEED}, 0)
		_model.apply("world_static", Messages.world_static(world), world.tick)
		var speed := Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
		for i in 40:
			world.step()
			_model.apply("snapshot", Messages.snapshot(world, speed), world.tick)
			_wait(1.0)
		var there := _model.villagers.keys().filter(
			func(id: String) -> bool: return _model.villagers[id].place == "well"
		)
		assert_gt(there.size(), 1, "some have come")
		assert_eq(_view._fireside._who.size(), there.size())
		assert_eq(_sitting(there).size(), there.size(), "and all of them sit")


func test_the_way_around() -> void:
	var way := AroundAFire.new(Vector2.ZERO, Vector2(0.0, -2.0))
	var last := Vector2(0.0, 2.0)
	for step: Vector2 in way.around(last, way.outside) + [way.outside, way.inside]:
		var closest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, last, step)
		assert_gt(closest.length(), 1.9)
		last = step
	assert_eq(way.around(Vector2(5.0, 9.0), Vector2(9.0, 5.0)), [] as Array[Vector2])
