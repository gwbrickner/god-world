extends SceneTree
## Fast-forwards the real world for 10 game days and checks the invariants after
## every game hour, then carries on with the world it just saved and loaded.
## That's 240 restarts in a row, so anything a save leaves out shows up. In the
## second half, villagers get an order just before every second save, and a plan
## every morning, some of their talks go well or badly, and they carry goods around. All the time,
## the god changes the land at random (#331).
##
## Time comes from the server's own clock, fed made-up real seconds, so other
## speeds can be soaked the same way.
##
##   godot --headless --path sim -s <this file> -- <save folder>

const Content := preload("res://content.gd")
const Gathering := preload("res://gathering.gd")
const Goals := preload("res://goals.gd")
const Orders := preload("res://orders.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const TickClock := preload("res://tick_clock.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAYS := 10
const TICKS := DAYS * 1440
const TICKS_PER_CHECK := 60
const DAYS_COUNTED := 3

## Changes of the land: ten a day, and a forest now and then.
const TICKS_PER_CHANGE := 144
const LAND := [
	"raise_land", "lower_land", "raise_land", "lower_land", "plant_forest", "carve_stream"
]

## In turn, some with an end time (in ticks from when they're given).
const ORDERS := [
	{"scope": {"all": true}, "action": "go_to", "target": "well"},
	{"scope": {"villagers": ["ana", "tom"]}, "action": "go_to", "target": "food_store", "for": 300},
	{"scope": {"villagers": ["mira"]}, "action": "carry_on", "target": null},
	{"scope": {"all": true}, "action": "go_home", "target": null, "for": 1000},
	{"scope": {"all": true}, "action": "gather", "target": "forest_1", "for": 300},
	{"scope": {"villagers": ["ana", "elsie"]}, "action": "go_to", "target": "holt_house"},
	{"scope": {"villagers": ["tom", "ana"]}, "action": "gather", "target": "quarry_1"},
]

## The server's frame time.
const FRAME_SECONDS := 0.1

## On the first day, before work starts.
const BUILD_AT := 60
const BUILD_ORDER := {
	"scope": {"all": true}, "action": "build", "target": "storehouse", "near": "well"
}
const WORKSHOP_AT := 3 * 1440 + 60
const MATERIALS := {"wood": 60, "stone": 30, "clay": 10}
const WORKSHOP_ORDER := {
	"scope": {"all": true}, "action": "build", "target": "workshop", "near": "well"
}

var _orders := Orders.new()
var _orders_given := 0

## Over the first DAYS_COUNTED days, before anyone gets orders: villager id -> game
## minutes spent working and wandering, who was in bed, and how many talks there were.
var _worked: Dictionary[String, int] = {}
var _wandered: Dictionary[String, int] = {}
var _in_bed: Dictionary[String, bool] = {}
var _talks := 0

## Food that spoiled, and all that was used up a tick ago.
var _spoiled := 0

## Loads brought in as part of a plan.
var _loads := 0
var _used_before := 0

var _luck := RandomNumberGenerator.new()
var _changes := {}  # power -> how often it was done


func _initialize() -> void:
	quit(0 if _soak(OS.get_cmdline_user_args()[0]) else 1)


func _soak(save_dir: String) -> bool:
	# Loaded here because it isn't part of the project folder.
	var here: String = get_script().resource_path.get_base_dir()
	var invariants_script: GDScript = load(here.path_join("invariants.gd"))
	var config := Content.load_object("config", "world")
	var world := NewWorld.create(config)
	world.world_id = "soak"  # the same luck every time
	var island_problem := NewWorld.populate(world)
	if not island_problem.is_empty():
		printerr("SOAK FAIL: can't make the island: %s" % island_problem)
		return false
	var new_world := func() -> World: return NewWorld.create(config)
	var invariants: RefCounted = invariants_script.new(save_dir, new_world)
	var clock := TickClock.new(
		int(config["max_catchup_ticks_per_frame"]), config["seconds_per_tick"]["normal"]
	)

	_count_talks(world)
	var started := Time.get_ticks_msec()
	while world.tick < TICKS:
		for i in clock.advance(FRAME_SECONDS):
			world.step()
			if world.tick == BUILD_AT:
				_orders.hand_out(BUILD_ORDER, world)  # checked at the end
			if world.tick == WORKSHOP_AT:
				_orders.hand_out(WORKSHOP_ORDER, world)
				_give_materials(world)
			_count_spoiled(world)
			if world.tick <= DAYS_COUNTED * 1440:
				_count_minutes(world)
			var problem := ""
			if world.tick % TICKS_PER_CHANGE == 7:
				problem = _change_land(world)
			if world.tick > TICKS / 2 and world.tick % (2 * TICKS_PER_CHECK) == TICKS_PER_CHECK - 1:
				problem += _give_order(world)
			if not problem.is_empty():
				_report(world, [problem])
				return false
			if world.tick > TICKS / 2 and world.tick % 1440 == 5:
				_give_plans(world)
				_use_board(world)
				_nudge_relationships(world)
			if world.tick > TICKS / 2 and world.tick % 10 == 0:
				_move_goods(world)
			if world.tick % TICKS_PER_CHECK == 0:
				var problems: PackedStringArray = invariants.check(world)
				if not problems.is_empty():
					_report(world, problems)
					return false
				world = invariants.reloaded
				_count_talks(world)
	print("soak: %d requests, %d on the board" % [world.requests.made, world.requests.board.size()])
	print("soak: made %s, used %s" % [world.stores.made, world.stores.used])
	if (
		world.stores.made.size() < 2
		or world.stores.totals(world).is_empty()
		or _spoiled * _loads == 0
		or world.stores.used.get("tool", 0) == 0
		or world.requests.board.is_empty()
	):
		printerr(
			(
				"SOAK FAIL: no wood, stone, stored goods, spoiled food, worn-out tools, "
				+ "free-time loads or requests, so that wasn't tested"
			)
		)
		return false
	print("soak: the land was changed %s" % _changes)
	print("soak: %d food spoiled, %d loads gathered in free time" % [_spoiled, _loads])
	var is_finished: bool = (
		"storehouse_1" in world.entities and world.entities["storehouse_1"].is_built()
	)
	var idle := _without_work_or_free_time(world)
	if not idle.is_empty() or _talks == 0 or not is_finished:
		printerr("SOAK FAIL: %d talks, storehouse finished: %s" % [_talks, is_finished])
		printerr("SOAK FAIL: too little work or free time: %s" % [idle])
		return false
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	print(
		(
			"soak: %d ticks, %d checks and reloads in %.1f s"
			% [world.tick, TICKS / TICKS_PER_CHECK, seconds]
		)
	)
	return true


## How much food goes at midnight, when nobody eats.
func _count_spoiled(world: World) -> void:
	var used: int = world.stores.used.get("food", 0)
	if world.calendar.minute_of_day(world.tick) == 0:
		_spoiled += used - _used_before
	_used_before = used


## So that tools get made and worn out in time: one adult thinks now, and the others mostly
## build what the village needs.
func _give_materials(world: World) -> void:
	for counts: Dictionary in [world.entities["food_store"].stock, world.stores.made]:
		for item: String in MATERIALS:
			counts[item] = counts.get(item, 0) + MATERIALS[item]


## Returns a problem when somebody couldn't get to every place afterwards, or "".
func _change_land(world: World) -> String:
	_luck.seed = world.tick
	var power: String = LAND[_luck.randi() % LAND.size()]
	var out := Vector2.from_angle(_luck.randf() * TAU) * sqrt(_luck.randf()) * world.island_radius
	var wish := {"power": power, "at": {"x": out.x, "z": out.y}}
	if not world.powers.use(wish, world)["done"]:
		return ""
	_changes[power] = _changes.get(power, 0) + 1
	if power != "plant_forest":
		return ""
	var from: Vector2 = world.spots_at("well")[0]
	for place: Place in world.entities_of("place"):
		for spot in world.spots_at(place.id):
			if world.find_path(from, spot).is_empty():
				return "nobody gets to %s after a forest was planted" % place.id
	return ""


func _count_talks(world: World) -> void:
	world.goal_reached.connect(
		func(_world: World, _villager: Villager, goal: Dictionary) -> void:
			_loads += int(goal["id"] == Gathering.GATHER)
	)
	world.talk_started.connect(
		func(_world: World, _a: Villager, _b: Villager) -> void:
			if _world.tick <= DAYS_COUNTED * 1440:
				_talks += 1
	)


func _count_minutes(world: World) -> void:
	for villager: Villager in world.entities_of("villager"):
		if villager.is_unwell:
			_in_bed[villager.id] = true
		var counts := _worked if villager.activity == "work" else _wandered
		if villager.activity in ["work", "wander"]:
			counts[villager.id] = counts.get(villager.id, 0) + 1


## Adults work most of their 8 hours, children and elders don't, and everyone has
## at least 3 hours a day to themselves.
func _without_work_or_free_time(world: World) -> PackedStringArray:
	var problems := PackedStringArray()
	for villager: Villager in world.entities_of("villager"):
		if world.ageing.is_small(villager) or villager.id in _in_bed:
			continue  # born since, or ill or hurt: at home all day
		var worked: float = _worked.get(villager.id, 0) / 60.0 / DAYS_COUNTED
		var free: float = _wandered.get(villager.id, 0) / 60.0 / DAYS_COUNTED
		var is_worker: bool = world.routine.work.is_worker(villager)
		if (worked < 6.0 if is_worker else worked > 0.0) or free < 3.0:
			problems.append("%s: %.1f h work, %.1f h free" % [villager.id, worked, free])
	return problems


## Everyone visits a place, someone else and another place.
func _give_plans(world: World) -> void:
	var villagers := world.entities_of("villager")
	var places := world.entities_of("place")
	var spots := places.filter(Gathering.is_spot)
	var today: int = world.calendar.days_elapsed(world.tick)
	for i in villagers.size():
		var choices := [
			{"action": "gather", "target": spots[(i + today) % spots.size()].id},
			{"action": "talk_to", "target": villagers[(i + 3) % villagers.size()].id},
			{"action": "go_to", "target": places[(i + 2) % places.size()].id},
		]
		villagers[i].goals = Goals.from_choices(choices, villagers[i], world)


## Each morning a house and an idea go on the board and someone backs them. A day later
## the god says no to the house, and that he'll make every other idea.
func _use_board(world: World) -> void:
	var board := world.requests
	var today: int = world.calendar.days_elapsed(world.tick)
	for request: Dictionary in board.save_rows():
		var reply := "build_it" if request["kind"] == "idea" and today % 2 == 0 else "no"
		board.answer(request["id"], reply, world)
	var villagers := world.entities_of("villager")
	var first: Villager = villagers[today % villagers.size()]
	board.ask_for(first, {"building": "house", "near": null, "reason": "It's crowded."}, world)
	board.post_idea(first, "a windmill", "Grinding takes all day.", world)
	for request: Dictionary in board.save_rows():
		board.back(villagers[(today + 1) % villagers.size()], request["id"])


func _nudge_relationships(world: World) -> void:
	var villagers := world.entities_of("villager")
	for i in villagers.size():
		var other: Villager = villagers[(i + 3) % villagers.size()]
		world.relationships.nudge(villagers[i], other, "warm" if i % 2 == 0 else "tense")


## Until villagers build and eat from stores by themselves: whoever is at a store
## fetches something they reserved, or puts down what they carry. The others use up
## some of what they have.
func _move_goods(world: World) -> void:
	var stores := world.stores
	for villager: Villager in world.entities_of("villager"):
		var place := world.entities.get(villager.place) as Place
		if place == null or not place.is_store:
			if world.tick % 200 == 0 and not villager.carrying.is_empty():
				stores.use(villager, villager.carrying.keys()[0], 1)
		elif not villager.reserved.is_empty():
			stores.take(villager, world)
		elif world.tick % 40 == 0:
			for item: String in place.stock:
				if stores.reserve(villager, place.id, item, 2, world) > 0:
					break
		else:
			for item: String in villager.carrying.keys():
				stores.put(villager, item, 5, world)


## Nobody who is in bed gets one by name.
func _give_order(world: World) -> String:
	var order: Dictionary = ORDERS[_orders_given % ORDERS.size()].duplicate()
	_orders_given += 1
	if order.has("for"):
		order["until_tick"] = world.tick + order["for"]
		order.erase("for")
	if order["scope"].has("villagers"):
		var up: Array = order["scope"]["villagers"].filter(
			func(id: String) -> bool: return not world.entities[id].is_unwell
		)
		order["scope"] = {"villagers": up}
		if up.is_empty():
			return ""
	return _orders.hand_out(order, world)


func _report(world: World, problems: PackedStringArray) -> void:
	var hour := world.tick / TICKS_PER_CHECK
	for problem in problems:
		printerr("SOAK FAIL: game hour %d (%s): %s" % [hour, world.time_text(), problem])
