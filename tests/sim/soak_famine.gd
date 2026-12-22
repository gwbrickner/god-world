extends SceneTree
## Four game days with no food in the stores, and none to be found on the island. The
## invariants are checked after every game hour, and every day has to look like a day:
## nobody dies of hunger yet, so everyone still sleeps, moves around and works.
##
##   godot --headless --path sim -s <this file> -- <save folder>

const Content := preload("res://content.gd")
const Items := preload("res://items.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DAYS := 4

var _minutes := {}  # villager id -> activity -> game minutes today
var _places := {}  # villager id -> places they were at today


func _initialize() -> void:
	quit(0 if _soak(OS.get_cmdline_user_args()[0]) else 1)


func _soak(save_dir: String) -> bool:
	var here: String = get_script().resource_path.get_base_dir()
	var invariants_script: GDScript = load(here.path_join("invariants.gd"))
	var config := Content.load_object("config", "world")
	config["accidents"]["on"] = false  # this is about hunger, and nobody may be in bed
	config["sickness"]["on"] = false
	config["starting_stock"] = {}
	var world := NewWorld.create(config)
	world.world_id = "soak"  # the same luck every time
	if not NewWorld.populate(world).is_empty():
		printerr("SOAK FAIL: can't make the island")
		return false
	for place: Place in world.entities_of("place"):
		if place.has_some() and place.resource["item"] in Items.foods():
			place.resource = {}
	var new_world := func() -> World: return NewWorld.create(config)
	var invariants: RefCounted = invariants_script.new(save_dir, new_world)
	var checks := 0
	while world.tick < DAYS * DAY:
		world.step()
		_note(world)
		var problems := PackedStringArray()
		if world.tick % DAY == 0:
			problems = _stuck(world)
		if world.tick % 60 == 0:
			checks += 1
			problems.append_array(invariants.check(world))
			world = invariants.reloaded
		if not problems.is_empty():
			printerr("SOAK FAIL: tick %d of the famine: %s" % [world.tick, problems])
			return false
	print("famine: %d ticks, %d checks" % [world.tick, checks])
	return true


func _note(world: World) -> void:
	for villager: Villager in world.entities_of("villager"):
		var today: Dictionary = _minutes.get_or_add(villager.id, {})
		today[villager.activity] = today.get(villager.activity, 0) + 1
		_places.get_or_add(villager.id, {})[villager.place] = true


func _stuck(world: World) -> PackedStringArray:
	var problems := PackedStringArray()
	for villager: Villager in world.entities_of("villager"):
		var today: Dictionary = _minutes[villager.id]
		var is_worker: bool = world.routine.work.is_worker(villager)
		if today.get("sleep", 0) < 7 * 60 or _places[villager.id].size() < 4:
			problems.append("%s: %s at %s" % [villager.id, today, _places[villager.id].keys()])
		if is_worker and today.get("work", 0) < 7 * 60:
			problems.append("%s hardly worked: %s" % [villager.id, today])
		if "eat" in today or "forage" in today:
			problems.append("%s found something to eat: %s" % [villager.id, today])
	_minutes.clear()
	_places.clear()
	return problems
