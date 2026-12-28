extends "res://entity.gd"
## One villager: who they are, how they're doing and where they're going.

const Entity := preload("res://entity.gd")
const Trails := preload("res://trails.gd")

## So far from the middle of a tree or a bush they stand, in metres.
const AT_A_THING := 1.3

var name := ""
var family := ""
var house := ""  # id of the place they live in

## In years, with the part of the next one when they age by less than one a season. It and
## birth_tick change through ageing.gd.
var age := 0.0

## When they were born, only to show it. Below 0 if that was before the world began.
var birth_tick := 0

## The tick their illness ends, and them with it (see ageing.gd). 0 while they're well.
var ill_until := 0
var is_ill: bool:
	get:
		return ill_until > 0 or is_starving
var is_dying := false

## The tick someone who got hurt at work is well again, or 0. See accidents.gd.
var injured_until := 0

## The tick someone with an ordinary sickness is well again, or 0, and the one until which they
## can't catch it again. See sickness.gd.
var sick_until := 0
var immune_until := 0

## Who they talked to since this morning, in ids.
var met: Array = []

## What they did in their free time lately, and what became a habit. See habits.gd.
var pastimes: Array = []
var habits: Array = []

## The last evening they made up their mind about, and whether they're out at the well. See
## evenings.gd.
var evening_day := -1
var is_out := false

## What they ate lately: [day, source, baskets], oldest first. See diet.gd.
var diet: Array = []

## In bed with someone's help welcome: the gravely ill, the sick and the hurt.
var needs_care: bool:
	get:
		return ill_until > 0 or injured_until > 0 or sick_until > 0

## Whether they stay in bed for any reason.
var is_unwell: bool:
	get:
		return is_ill or injured_until > 0 or sick_until > 0

## The tick today when they may get hurt at work, or 0.
var accident_at := 0

## How worn out they are, 0 to 1, and the minutes since this morning that will change it. See
## tiredness.gd.
var tiredness := 0.0:
	set(value):
		tiredness = PackedFloat32Array([clampf(value, 0.0, 1.0)])[0]  # the same after a load
var minutes_worked := 0
var minutes_slept := 0
var minutes_hungry := 0

## The tick their hunger got to 0, or -1, and whether that has made them sick (see
## deaths.gd).
var starving_since := -1
var is_starving := false

## The names of the dead they mourn -> the tick that ends.
var mourning: Dictionary[String, int] = {}

var parents: Array[String] = []  # ids; whoever isn't known isn't in it
var traits := {}  # trait id -> 0 to 1

## Need id -> 0 (desperate) to 100 (fully met). Change it with set_need() only.
var needs := {}
var position := Vector2.ZERO  # meters from the island center (x, z)

## Id of the place they're standing at, or "" while walking.
var place := ""

## Id of the place they're walking to, or "" when standing still.
var destination := ""

## What they've decided to do (see routine.gd), including on the way there.
var activity := "idle"

## The order from the god they're carrying out: `id`, `target` ("" for none) and
## `until_tick` (0 to stop on arrival). {} without one. While it lasts, `activity`
## is its id. Handed out by orders.gd.
var order := {}

## What they still plan to do in their free time today, in order: each `id`,
## `target` and `is_reached`, which stays true while they spend time there. See
## goals.gd.
var goals := []

## An order that costs them so much that they're thinking about it (see
## orders.gd), as in `order`. {} otherwise.
var considering := {}

## Item id -> how many they carry. Change it through stores.gd only.
var carrying: Dictionary[String, int] = {}

## The number of the tree, bush or pile they're at or on the way to (wilds.gd), or -1. Then `place`
## is only the name for all of them, like "forest_1".
var thing := -1

## How many of the baskets of food in their hands are of each source. See diet.gd.
var food_from: Dictionary[String, int] = {}

## What a store holds for them: `place`, `item`, `count` and `until_tick`, when it
## lets go of it. {} if nothing. See stores.gd.
var reserved := {}

## What they're gathering during work hours, like `order` (see work.gd). {} otherwise.
var task := {}

## How much hunger the unit of food they're eating can still refill. What's left
## after a meal is the start of the next one. Change it through meals.gd only.
var meal := 0.0

## How much longer the tool they use lasts, or 0.0 without one. Change it through
## tools.gd only.
var tool_uses := 0.0:
	set(value):
		tool_uses = PackedFloat32Array([value])[0]  # the same after a save and load

## The last day on which a talk with the god changed their trust (chats.gd), or -1.
var talked_day := -1

## The last day (see Calendar.days_elapsed()) they went hungry because the stores had
## no food, or -1.
var hungry_day := -1

## Their work, an id from content/jobs/, and the day they got it. "" and -1 if they
## have none. With has_fixed_job the god gave it to them, and it stays. See jobs.gd.
var job := ""
var job_day := -1
var has_fixed_job := false

## The job they keep, or "", the days they've practised it, and the minutes they were at it on
## the last of those days. See trades.gd.
var trade := ""
var practice_days := 0
var practice_day := -1
var practice_minutes := 0

## The day (see Calendar.days_elapsed()) they last made a plan for, or -1.
var planned_day := -1

## The plan they made at night: the `day` it's for, and the brain's `answer`. {} once they're up.
var night_plan: Dictionary = {}

## The last day they had a plan for, or -1.
var last_plan_day := -1

## What the god makes them dream the next time they sleep (omens.gd), or "".
var dream := ""

## What the god punished them for and with (punishments.gd): the steps used on them, until when
## they're remembered, how long their home gets nothing, when they last refused an order, and how
## much they feared him before (-1 when it's the same).
var punished_steps: Array = []
var punished_until := 0
var withheld_until := 0
var refused_tick := -1
var sign_tick := 0  # the last sign: death comes a day later at the earliest
var usual_fear := -1.0:
	set(value):
		usual_fear = PackedFloat32Array([value])[0]  # the same after a save and load

## The planned_day they last looked back on, at bedtime.
var reflected_day := -1

## Who they're talking to, and the tick the talk ends. "" and 0 otherwise.
var talk_partner := ""
var talk_until := 0

## While wandering, the tick they move on from where they stand. 0 until they
## get there.
var linger_until := 0

## At light detail, the tick they arrive on. They aren't moved until then: see
## settle(). 0 when they're standing still or walking step by step.
var arrival_tick := 0

## The colours of their skin and hair, as numbers of the palette (see looks.gd).
var looks := {}

## How they feel about the god, 0 to 1. Change them with set_trust() and
## set_fear() only.
var trust := 0.0
var fear := 0.0

## The share of the usual speed they walk at until they arrive. Change it with
## set_pace() only.
var pace := 1.0

## How fast mud lets them walk on the way they're on, as a share of the usual (ground.gd).
var footing := 1.0

## See cold.gd: whether they're at home to warm up, and the hours they were too cold since the
## last morning.
var is_warming := false
var hours_cold := 0

## Strange things they found and kept, the newest last (tide.gd).
var treasures: Array = []

## The god talks with them (chats.gd). They stand still, and everything they were at waits as it is.
## Not saved: after a restart they just go on.
var is_listening := false

## The tick `position` was right at, while arrival_tick is set.
var _position_tick := 0

## Points still to walk through. The last one is where they'll stand.
var _path := PackedVector2Array()


func setup(content: Dictionary, starting_needs: Dictionary) -> void:
	name = content["name"]
	family = content["family"]
	house = content["house"]
	age = float(content["age"])
	parents.assign(content.get("parents", []))
	traits = content["traits"].duplicate()
	for colour: String in content.get("looks", {}):
		looks[colour] = int(content["looks"][colour])
	needs = {}
	for id: String in starting_needs:
		set_need(id, starting_needs[id])


## "child", "adult" or "elder". `stages` is life_stages from content/config/world.json.
func life_stage(stages: Dictionary) -> String:
	if age < stages["child_below"]:
		return "child"
	return "elder" if age >= stages["elder_from"] else "adult"


func step(world: RefCounted) -> void:
	if is_listening:
		return
	if not reserved.is_empty() and world.tick >= reserved["until_tick"]:
		reserved = {}
	if arrival_tick == 0:
		_walk(_speed(world))
	elif world.tick >= arrival_tick:
		position = _path[-1]
		_path.clear()
		_arrive()


## Puts a walking villager where they'd be by now, then lets them walk on at the
## world's detail level: step by step, or in one hop to the tick they'd arrive.
## Both use _walk(), so the two levels can't drift apart.
func settle(world: RefCounted) -> void:
	if is_listening:
		return
	if arrival_tick != 0:
		arrival_tick = 0
		for i in world.tick - _position_tick:
			_walk(_speed(world))
		_position_tick = 0
	if world.is_light and is_walking():
		# Counting ends in _arrive(), which clears both, so set them after it.
		var ticks := _ticks_to_walk(_speed(world))
		_position_tick = world.tick
		arrival_tick = world.tick + ticks


## Keeps the value between 0 and 100, and as a 32-bit float so that it's exactly
## the same after a save and load (see entity.gd).
func set_need(id: String, value: float) -> void:
	needs[id] = PackedFloat32Array([clampf(value, 0.0, 100.0)])[0]


func set_trust(value: float) -> void:
	trust = PackedFloat32Array([clampf(value, 0.0, 1.0)])[0]


func set_fear(value: float) -> void:
	fear = PackedFloat32Array([clampf(value, 0.0, 1.0)])[0]


## Settles before and after, so that the walk so far and the arrival are right at
## the light detail level too.
func set_pace(value: float, world: RefCounted) -> void:
	settle(world)
	pace = PackedFloat32Array([value])[0]
	settle(world)


## The activity they're busy with right now, or "" while walking to it.
func doing() -> String:
	return "" if is_walking() or is_listening else activity


func start_talking(partner: Entity, until_tick: int) -> void:
	activity = "talk"
	talk_partner = partner.id
	talk_until = until_tick


func stop_talking() -> void:
	activity = "idle"
	talk_partner = ""
	talk_until = 0


## Ends their side of a talk. The first of the two to do so reports it.
func end_talk(world: RefCounted) -> void:
	var partner: Entity = world.entities.get(talk_partner)
	if partner != null and partner.talk_partner == id:
		world.talk_ended.emit(world, self, partner)
	stop_talking()


## Ends their talk, if they're in one, for both of them.
func leave_talk(world: RefCounted) -> void:
	if activity != "talk":
		return
	var partner: Entity = world.entities.get(talk_partner)
	end_talk(world)
	if partner != null:
		partner.stop_talking()


## Sets off for a place. Returns false, and stays put, if there's no way there.
func walk_to(place_id: String, world: RefCounted) -> bool:
	var there := world.entities.get(place_id) as Entity
	var is_wild: bool = there != null and there.kind == "place" and not there.wild.is_empty()
	if place_id == (destination if is_walking() else place):
		var is_bare: bool = is_wild and not there.has_some() and thing in world.wilds.things
		if not is_wild or is_bare or world.wilds.harvest.is_good(thing, there.wild, world):
			return true
	if is_wild:
		return _walk_to_a_thing(there, world)
	return _set_off(place_id, world.free_spot_at(place_id, position, self), world)


## To the nearest tree, bush or whatever a name like "the forest" stands for (#727).
func _walk_to_a_thing(named: Entity, world: RefCounted) -> bool:
	settle(world)
	var number: int = world.wilds.harvest.nearest(named.wild, position, self, world)
	if number < 0:  # a stroll can lead to a bare bush, too
		number = world.wilds.harvest.nearest_bare(named.wild, position, world)
	if number < 0:
		return false
	var at: Vector2 = world.wilds.harvest.spot_for(number, world)
	var spot: Vector2 = world.free_spot_beside(at, AT_A_THING, self)
	if not spot.is_finite() or not _set_off(named.id, spot, world):
		return false
	thing = number
	return true


## Sets off to stand `distance` meters from someone who is standing still, or from a point that
## isn't at any place.
func walk_beside(other: Variant, distance: float, world: RefCounted) -> bool:
	var is_point := other is Vector2
	var at: Vector2 = other if is_point else other.position
	var spot: Vector2 = world.free_spot_beside(at, distance, self)
	return spot.is_finite() and _set_off("" if is_point else other.place, spot, world)


## After new places appeared: gets out from under one if they have to, and walks
## around them on the way to where they were going. NewWorld checked that every
## place's first spot can be reached from all the others.
func make_way(world: RefCounted) -> void:
	settle(world)
	# "The berry bushes" is only a name for things that come and go, so nobody goes by it (#727).
	var places: Array = world.entities_of("place").filter(_is_solid)
	var goal: Vector2 = world.spots_at(places[0].id)[0]
	if not world.can_stand_on(position) or not world.has_path(position, goal):
		var is_at_place: bool = not is_walking() and _is_solid(world.entities.get(place))
		var ids: Array = [place] if is_at_place else places.map(_id_of)
		position = world.free_spot_near(ids, self, goal)
	var from := position
	var is_blocked := false
	for point in _path:
		is_blocked = is_blocked or not world.is_clear(from, point)
		from = point
	if not is_blocked:
		return
	var way: PackedVector2Array = world.find_path(position, _path[-1])
	if way.is_empty():
		var to_it := _is_solid(world.entities.get(destination))
		var ids: Array = [destination] if to_it else places.map(_id_of)
		way = world.find_path(position, world.free_spot_near(ids, self, goal))
	_path = way
	arrival_tick = 0
	_position_tick = 0
	settle(world)


static func _is_solid(there: Entity) -> bool:
	return there != null and there.kind == "place" and there.wild.is_empty()


func is_walking() -> bool:
	return not _path.is_empty()


## Where they stand, or will stand once they arrive.
func standing_spot() -> Vector2:
	return _path[-1] if is_walking() else position


func save_state() -> Dictionary:
	var path := []
	for point in _path:
		path.append([point.x, point.y])
	return {
		"name": name,
		"family": family,
		"house": house,
		"age": age,
		"birth_tick": birth_tick,
		"parents": parents,
		"looks": looks,
		"ill_until": ill_until,
		"is_dying": is_dying,
		"injured_until": injured_until,
		"sick_until": sick_until,
		"immune_until": immune_until,
		"met": met,
		"pastimes": pastimes,
		"habits": habits,
		"evening_day": evening_day,
		"is_out": is_out,
		"diet": diet,
		"food_from": food_from,
		"accident_at": accident_at,
		"tiredness": tiredness,
		"minutes_worked": minutes_worked,
		"minutes_slept": minutes_slept,
		"minutes_hungry": minutes_hungry,
		"starving_since": starving_since,
		"is_starving": is_starving,
		"mourning": mourning,
		"traits": traits,
		"needs": needs,
		"position": [position.x, position.y],
		"place": place,
		"destination": destination,
		"path": path,
		"activity": activity,
		"order": order,
		"considering": considering,
		"trust": trust,
		"fear": fear,
		"pace": pace,
		"footing": footing,
		"is_warming": is_warming,
		"hours_cold": hours_cold,
		"treasures": treasures,
		"goals": goals,
		"carrying": carrying,
		"reserved": reserved,
		"task": task,
		"meal": meal,
		"tool_uses": tool_uses,
		"job": job,
		"job_day": job_day,
		"has_fixed_job": has_fixed_job,
		"trade": trade,
		"practice_days": practice_days,
		"practice_day": practice_day,
		"practice_minutes": practice_minutes,
		"hungry_day": hungry_day,
		"talked_day": talked_day,
		"planned_day": planned_day,
		"night_plan": night_plan,
		"last_plan_day": last_plan_day,
		"dream": dream,
		"punished_steps": punished_steps.duplicate(),
		"punished_until": punished_until,
		"withheld_until": withheld_until,
		"refused_tick": refused_tick,
		"sign_tick": sign_tick,
		"usual_fear": usual_fear,
		"reflected_day": reflected_day,
		"talk_partner": talk_partner,
		"talk_until": talk_until,
		"linger_until": linger_until,
		"arrival_tick": arrival_tick,
		"position_tick": _position_tick,
		"thing": thing,
	}


func load_state(state: Dictionary) -> void:
	setup(state, state["needs"])
	birth_tick = int(state.get("birth_tick", 0))  # new in #286: see world.gd
	ill_until = int(state.get("ill_until", 0))  # these two: new in #287
	is_dying = state.get("is_dying", false)
	injured_until = int(state.get("injured_until", 0))  # these six: new in #316
	accident_at = int(state.get("accident_at", 0))
	sick_until = int(state.get("sick_until", 0))  # these five: new in #317
	immune_until = int(state.get("immune_until", 0))
	met = state.get("met", []).duplicate()
	# These four are new in #320.
	pastimes = state.get("pastimes", []).map(
		func(row: Array) -> Array: return [row[0], row[1], int(row[2]), int(row[3])]
	)
	habits = state.get("habits", []).map(_with_whole_numbers)
	evening_day = int(state.get("evening_day", -1))
	is_out = state.get("is_out", false)
	diet = state.get("diet", []).map(
		func(row: Array) -> Array: return [int(row[0]), row[1], int(row[2])]
	)
	food_from.clear()
	for source: String in state.get("food_from", {}):
		food_from[source] = int(state["food_from"][source])
	tiredness = state.get("tiredness", 0.0)
	minutes_worked = int(state.get("minutes_worked", 0))
	minutes_slept = int(state.get("minutes_slept", 0))
	minutes_hungry = int(state.get("minutes_hungry", 0))
	starving_since = int(state.get("starving_since", -1))  # these three: new in #288
	is_starving = state.get("is_starving", false)
	mourning.clear()
	for name_of_dead: String in state.get("mourning", {}):
		mourning[name_of_dead] = int(state["mourning"][name_of_dead])
	position = Vector2(state["position"][0], state["position"][1])
	place = state["place"]
	destination = state["destination"]
	# Saves from before #17 don't have these.
	activity = state.get("activity", "idle")
	talk_partner = state.get("talk_partner", "")
	talk_until = int(state.get("talk_until", 0))
	linger_until = int(state.get("linger_until", 0))  # new in #68
	arrival_tick = int(state.get("arrival_tick", 0))  # new in #46
	_position_tick = int(state.get("position_tick", 0))
	thing = int(state.get("thing", -1))  # new in #727
	order = state.get("order", {}).duplicate()  # new in #75
	if not order.is_empty():
		order["until_tick"] = int(order["until_tick"])
		if "work_until" in order:  # new in #190
			order["work_until"] = int(order["work_until"])
	considering = state.get("considering", {}).duplicate()  # these four: new in #115
	if not considering.is_empty():
		considering["until_tick"] = int(considering["until_tick"])
	set_trust(state.get("trust", trust))
	set_fear(state.get("fear", fear))
	pace = state.get("pace", 1.0)
	footing = state.get("footing", 1.0)  # these three: new in #345
	is_warming = state.get("is_warming", false)
	hours_cold = int(state.get("hours_cold", 0))
	treasures = state.get("treasures", []).duplicate()  # new in #343
	goals = state.get("goals", []).duplicate(true)  # new in #110
	for goal: Dictionary in goals:
		for field: String in ["wait_until", "until_tick", "work_until", "last_tick"]:
			if field in goal:
				goal[field] = int(goal[field])
	carrying.clear()  # these two: new in #186
	for item: String in state.get("carrying", {}):
		carrying[item] = int(state["carrying"][item])
	reserved = state.get("reserved", {}).duplicate()
	if not reserved.is_empty():
		reserved["count"] = int(reserved["count"])
		reserved["until_tick"] = int(reserved["until_tick"])
	meal = PackedFloat32Array([state.get("meal", 0.0)])[0]  # these two: new in #196
	hungry_day = int(state.get("hungry_day", -1))
	talked_day = int(state.get("talked_day", -1))  # new in #332
	tool_uses = state.get("tool_uses", 0.0)  # new in #203
	job = state.get("job", "")  # these three: new in #198
	job_day = int(state.get("job_day", -1))
	has_fixed_job = state.get("has_fixed_job", false)
	trade = state.get("trade", "")  # these four: new in #303
	practice_days = int(state.get("practice_days", 0))
	practice_day = int(state.get("practice_day", -1))
	practice_minutes = int(state.get("practice_minutes", 0))
	task = state.get("task", {}).duplicate()  # new in #197
	for field: String in ["until_tick", "work_until"]:
		if field in task:
			task[field] = int(task[field])
	looks = {}
	for colour: String in state.get("looks", {}):  # new in #382
		looks[colour] = int(state["looks"][colour])
	planned_day = int(state.get("planned_day", -1))
	night_plan = state.get("night_plan", {}).duplicate(true)  # these two: new in #391
	if not night_plan.is_empty():
		night_plan["day"] = int(night_plan["day"])
	last_plan_day = int(state.get("last_plan_day", -1))
	dream = state.get("dream", "")  # new in #329
	punished_steps = state.get("punished_steps", []).map(
		func(number: float) -> int: return int(number)  # these five: new in #330
	)
	punished_until = int(state.get("punished_until", 0))
	withheld_until = int(state.get("withheld_until", 0))
	refused_tick = int(state.get("refused_tick", -1))
	sign_tick = int(state.get("sign_tick", 0))
	usual_fear = state.get("usual_fear", -1.0)
	reflected_day = int(state.get("reflected_day", -1))  # new in #114
	_path.clear()
	for point: Array in state["path"]:
		_path.append(Vector2(point[0], point[1]))


static func _id_of(entity: Entity) -> String:
	return entity.id


func _set_off(place_id: String, spot: Vector2, world: RefCounted) -> bool:
	var path: PackedVector2Array = world.find_path(position, spot)
	if path.is_empty():
		return false
	path = Trails.bend(position, path, world)
	footing = world.ground.footing(position, path)
	world.ground.tread(position, path)
	place = ""
	thing = -1
	destination = place_id
	_path = path
	arrival_tick = 0
	_position_tick = 0
	settle(world)
	return true


## Walks the whole way to count the ticks, then puts everything back.
func _ticks_to_walk(distance_per_tick: float) -> int:
	assert(distance_per_tick > 0.0)
	var before := [position, _path.duplicate(), place, destination, pace, footing]
	var ticks := 0
	while is_walking():
		_walk(distance_per_tick)
		ticks += 1
	position = before[0]
	_path = before[1]
	place = before[2]
	destination = before[3]
	pace = before[4]
	footing = before[5]
	return ticks


func _walk(distance: float) -> void:
	while is_walking() and distance > 0.0:
		var leg := position.distance_to(_path[0])
		if leg > distance:
			position = position.move_toward(_path[0], distance)
			return
		position = _path[0]
		_path.remove_at(0)
		distance -= leg
		if not is_walking():
			_arrive()


func _arrive() -> void:
	arrival_tick = 0
	_position_tick = 0
	place = destination
	destination = ""
	pace = 1.0
	footing = 1.0


## In meters a tick.
func _speed(world: RefCounted) -> float:
	return world.walk_speed * pace * footing * world.ageing.walk_factor(self)


## A save has every number as a float.
static func _with_whole_numbers(saved: Dictionary) -> Dictionary:
	var loaded := {}
	for field: String in saved:
		loaded[field] = int(saved[field]) if saved[field] is float else saved[field]
	return loaded
