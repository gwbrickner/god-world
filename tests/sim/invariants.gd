extends RefCounted
## What must always be true of the world (CLAUDE.md, Testing). The soak test
## checks it after every game hour.

const Entity := preload("res://entity.gd")
const Goals := preload("res://goals.gd")
const Orders := preload("res://orders.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const ROUTINE := ["idle", "wander", "eat", "sleep", "talk", "work", "forage", "funeral", "wedding"]

## The copy of the world that the last check() loaded from its save. The soak
## carries on with it, as the server does after a restart.
var reloaded: World

var _store: SaveStore
var _new_world: Callable
var _last_tick := -1
var _ages: Dictionary[String, Array] = {}  # villager id -> [season, age] at the last check
var _orders := Orders.new()


## `new_world` returns an empty world with the same rules, to load saves into.
func _init(save_dir: String, new_world: Callable) -> void:
	_store = SaveStore.new(save_dir)
	_new_world = new_world


## Returns every broken invariant, each naming the villager if there is one.
func check(world: World) -> PackedStringArray:
	var problems := PackedStringArray()
	if world.tick < _last_tick:
		problems.append("time went backward: tick %d after %d" % [world.tick, _last_tick])
	_last_tick = world.tick
	for villager: Villager in world.entities_of("villager"):
		problems.append_array(_check_position(villager, world))
		problems.append_array(_check_needs(villager))
		problems.append_array(_check_activity(villager, world))
		for feeling: float in [villager.trust, villager.fear]:
			if not (feeling >= 0.0 and feeling <= 1.0):
				problems.append("%s has trust or fear at %s" % [villager.id, feeling])
		problems.append_array(_check_age(villager, world))
	for row: Array in world.relationships.save_rows():
		for id: String in [row[0], row[1]]:
			if id not in world.entities:
				problems.append("someone still feels something about %s, who is gone" % id)
	problems.append_array(_check_goods(world))
	problems.append_array(_check_save_and_load(world))
	return problems


## Everyone ages by the same amount as each season begins, and never the other way.
func _check_age(villager: Villager, world: World) -> PackedStringArray:
	var season: int = world.calendar.seasons_elapsed(world.tick)
	var problems := PackedStringArray()
	if villager.id in _ages:
		var last: Array = _ages[villager.id]
		var expected: float = last[1] + (season - last[0]) * world.ageing.years_per_season()
		if absf(villager.age - expected) > 0.01:
			problems.append("%s is %s years old, not %s" % [villager.id, villager.age, expected])
	_ages[villager.id] = [season, villager.age]
	return problems


func _check_position(villager: Villager, world: World) -> PackedStringArray:
	var problems := PackedStringArray()
	# Written so that a position that isn't a number fails too.
	if not villager.position.length() <= world.island_radius:
		problems.append("%s is outside the island at %s" % [villager.id, villager.position])
	for place: Place in world.entities_of("place"):
		if not place.wild.is_empty():
			continue  # only a name for things that grow anywhere (#727)
		if villager.position.distance_to(place.position) < place.radius:
			problems.append("%s is inside %s at %s" % [villager.id, place.id, villager.position])
	return problems


func _check_needs(villager: Villager) -> PackedStringArray:
	var problems := PackedStringArray()
	for need: String in villager.needs:
		var value: float = villager.needs[need]
		if not (value >= 0.0 and value <= 100.0):
			problems.append("%s has %s at %s, outside 0 to 100" % [villager.id, need, value])
	return problems


## Everything they do comes from the routine, or from an order on the menu.
func _check_activity(villager: Villager, world: World) -> PackedStringArray:
	for goal: Dictionary in villager.goals:
		if not Goals.is_valid(goal, villager, world):
			return ["%s plans %s, which isn't on the menu" % [villager.id, goal]]
	if (villager.activity in ["work", "forage"]) == villager.task.is_empty():
		return ["%s is doing %s with the task %s" % [villager.id, villager.activity, villager.task]]
	if world.ageing.stays_home(villager):
		var is_busy := not villager.order.is_empty() or not villager.goals.is_empty()
		var allowed := ["idle", "eat", "sleep"] + (["forage"] if villager.is_starving else [])
		if is_busy or villager.activity not in allowed:
			return ["%s is doing %s instead of staying home" % [villager.id, villager.activity]]
	if villager.order.is_empty():
		if villager.activity not in ROUTINE:
			return ["%s is doing %s, which nobody told them to" % [villager.id, villager.activity]]
	elif villager.activity != villager.order["id"] or not _orders.is_valid(villager, world):
		return [
			"%s is doing %s under the order %s" % [villager.id, villager.activity, villager.order]
		]
	return []


## Nothing is below 0, counted twice, lost or promised to two villagers.
func _check_goods(world: World) -> PackedStringArray:
	var problems := PackedStringArray()
	var found := {}
	var holders := world.entities_of("place") + world.entities_of("villager")
	for holder: Entity in holders:
		var counts: Dictionary = holder.stock if holder is Place else holder.carrying
		var sources := 0
		for source: String in holder.food_from:
			sources += holder.food_from[source]
		if sources > counts.get("food", 0) or holder.food_from.values().any(_is_below_1):
			problems.append("%s has food from %s of %s" % [holder.id, holder.food_from, counts])
		for item: String in counts:
			found[item] = found.get(item, 0) + counts[item]
			if counts[item] < 0:
				problems.append("%s has %d of %s" % [holder.id, counts[item], item])
			if holder is Place and world.stores.available(holder.id, item, world) < 0:
				problems.append("%s has less %s than is reserved" % [holder.id, item])
	for villager: Villager in world.entities_of("villager"):
		if villager.tool_uses > 0.0:
			found["tool"] = found.get("tool", 0) + 1
	var items := found.duplicate()
	items.merge(world.stores.made)
	for item: String in items:
		var made: int = world.stores.made.get(item, 0)
		var used: int = world.stores.used.get(item, 0)
		if made != found.get(item, 0) + used:
			problems.append(
				(
					"%d of %s were made, but %d are in the village and %d used"
					% [made, item, found.get(item, 0), used]
				)
			)
	return problems


func _check_save_and_load(world: World) -> PackedStringArray:
	reloaded = null
	if not _store.write(world):
		return ["the world can't be saved: %s" % _store.error]
	var saved := _store.read(_store.path_for(world.world_id))
	if saved.is_empty():
		return ["the save can't be read: %s" % _store.error]
	var loaded: World = _new_world.call()
	var error := loaded.restore(saved)
	if not error.is_empty():
		return ["the save can't be loaded: %s" % error]

	reloaded = loaded

	var problems := PackedStringArray()
	if loaded.tick != world.tick or loaded.world_id != world.world_id:
		problems.append("save and load changed the tick or the world id")
	if loaded.deaths.save_rows() != world.deaths.save_rows():
		problems.append("save and load changed who is dead")
	if (
		loaded.relationships.save_rows() != world.relationships.save_rows()
		or loaded.relationships.save_stage_rows() != world.relationships.save_stage_rows()
	):
		problems.append("save and load changed the relationships")
	if loaded.farming.save_seed() != world.farming.save_seed():
		problems.append("save and load changed the seed")
	if loaded.reputation.save_state() != world.reputation.save_state():
		problems.append("save and load changed what families are known for")
	if loaded.feuds.save_state() != world.feuds.save_state():
		problems.append("save and load changed the feuds")
	if loaded.guilds.masters != world.guilds.masters:
		problems.append("save and load changed the guilds")
	if loaded.stores.save_rows() != world.stores.save_rows():
		problems.append("save and load changed how many goods were made or used")
	if (
		loaded.requests.save_rows() != world.requests.save_rows()
		or loaded.requests.made != world.requests.made
	):
		problems.append("save and load changed the request board")
	if (
		loaded.chronicle.save_rows() != world.chronicle.save_rows()
		or loaded.chronicle.history != world.chronicle.history
		or loaded.chronicle.news != world.chronicle.news
		or loaded.techs.save_rows() != world.techs.save_rows()
	):
		problems.append("save and load changed the chronicle")
	if loaded.entities.keys() != world.entities.keys():
		problems.append("save and load changed which entities there are, or their order")
		return problems
	for id in world.entities:
		var before: Entity = world.entities[id]
		var after: Entity = loaded.entities[id]
		if before.kind != after.kind or before.save_state() != after.save_state():
			problems.append("save and load changed %s" % id)
	return problems


static func _is_below_1(count: int) -> bool:
	return count < 1
