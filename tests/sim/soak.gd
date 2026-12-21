extends SceneTree
## Fast-forwards the real world for 10 game days and checks the invariants after
## every game hour, then carries on with the world it just saved and loaded.
## That's 240 restarts in a row, so anything a save leaves out shows up.
##
## Time comes from the server's own clock, fed made-up real seconds, so other
## speeds can be soaked the same way.
##
##   godot --headless --path sim -s <this file> -- <save folder>

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const TickClock := preload("res://tick_clock.gd")
const World := preload("res://world.gd")

const DAYS := 10
const TICKS := DAYS * 1440
const TICKS_PER_CHECK := 60

## The server's frame time.
const FRAME_SECONDS := 0.1


func _initialize() -> void:
	quit(0 if _soak(OS.get_cmdline_user_args()[0]) else 1)


func _soak(save_dir: String) -> bool:
	# Loaded here because it isn't part of the project folder.
	var here: String = get_script().resource_path.get_base_dir()
	var invariants_script: GDScript = load(here.path_join("invariants.gd"))
	var config := Content.load_object("config", "world")
	var world := NewWorld.create(config)
	var problem := NewWorld.populate(world)
	if not problem.is_empty():
		printerr("SOAK FAIL: can't make the island: %s" % problem)
		return false
	var new_world := func() -> World: return NewWorld.create(config)
	var invariants: RefCounted = invariants_script.new(save_dir, new_world)
	var clock := TickClock.new(
		int(config["max_catchup_ticks_per_frame"]), config["seconds_per_tick"]["normal"]
	)

	var started := Time.get_ticks_msec()
	while world.tick < TICKS:
		for i in clock.advance(FRAME_SECONDS):
			world.step()
			if world.tick % TICKS_PER_CHECK == 0:
				var problems: PackedStringArray = invariants.check(world)
				if not problems.is_empty():
					_report(world, problems)
					return false
				world = invariants.reloaded
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	print(
		(
			"soak: %d ticks, %d checks and reloads in %.1f s"
			% [world.tick, TICKS / TICKS_PER_CHECK, seconds]
		)
	)
	return true


func _report(world: World, problems: PackedStringArray) -> void:
	var hour := world.tick / TICKS_PER_CHECK
	for problem in problems:
		printerr("SOAK FAIL: game hour %d (%s): %s" % [hour, world.time_text(), problem])
