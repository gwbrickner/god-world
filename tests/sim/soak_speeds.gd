extends SceneTree
## Runs the real server for a game day at each speed, plus a day of changes, and
## checks the invariants after every game hour. A real client connected to it
## changes the speed. Only the time is made up. As in soak.gd, the server carries
## on with the world that was just saved and loaded.
##
##   godot --headless --path sim -s <this file> -- <save folder>

const Connection := preload("res://client/connection.gd")
const Content := preload("res://content.gd")
const Main := preload("res://main.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const TICKS_PER_CHECK := 60

## The server's frame time.
const FRAME_SECONDS := 0.1

## Meters per tick on the day of changes, so that walks take many ticks.
const SLOW_WALK := 2.0

const GIVE_UP_MSEC := 5000

var _main := Main.new()  # never in the tree, so it only runs when told to
var _client := Connection.new()
var _config: Dictionary
var _invariants: RefCounted
var _checks := 0
var _problem := ""


func _initialize() -> void:
	var save_dir: String = OS.get_cmdline_user_args()[0]
	# Loaded here because it isn't part of the project folder.
	var here: String = get_script().resource_path.get_base_dir()
	var invariants_script: GDScript = load(here.path_join("invariants.gd"))
	_config = Content.load_object("config", "world")
	var new_world := func() -> World: return NewWorld.create(_config)
	_invariants = invariants_script.new(save_dir.path_join("checks"), new_world)
	_main._client_port = "0"
	_main._start_server(save_dir.path_join("server"))

	var started := Time.get_ticks_msec()
	for part: Callable in [_idle_day, _normal_day, _fast_day, _day_of_changes]:
		if _problem.is_empty():
			part.call()
	if _problem.is_empty():
		var seconds := (Time.get_ticks_msec() - started) / 1000.0
		print("speeds: %d ticks, %d checks in %.1f s" % [_main._world.tick, _checks, seconds])
	else:
		printerr("SOAK FAIL: %s: %s" % [_main._world.time_text(), _problem])
	_client.close()
	_main.free()
	quit(0 if _problem.is_empty() else 1)


func _idle_day() -> void:
	_run(DAY, "idle")


func _normal_day() -> void:
	_connect()
	_run(DAY, "normal")


## With a target, which has to end it on exactly the right tick.
func _fast_day() -> void:
	_set_speed({"mode": "fast", "until": {"days": 1}}, "fast")
	_run(DAY - 1, "fast")
	_run(1, "fast", "normal")


func _day_of_changes() -> void:
	_config["walk_speed"] = SLOW_WALK
	_main._world.walk_speed = SLOW_WALK
	var end := _main._world.tick + DAY
	_run(200, "normal")
	_set_speed({"mode": "fast"}, "fast")
	_run(250, "fast")
	_set_speed({"mode": "normal"}, "normal")
	_run(130, "normal")

	# Leaving during a fast-forward.
	_set_speed({"mode": "fast", "until": {"next": "season"}}, "fast")
	_run(90, "fast")
	_client.close()
	_client.address = ""  # or it would connect again by itself
	_wait_for(func() -> bool: return _main._speed.mode == "idle", "idle after the client left")
	_run(100, "idle")

	# Coming back while someone is in the middle of a hop.
	while _problem.is_empty() and _hoppers().is_empty():
		_run(1, "idle")
		if _main._world.tick >= end:
			_problem = "nobody was in the middle of a hop"
	if not _problem.is_empty():
		return
	var hopper := _hoppers()[0]
	var set_off_from := hopper.position
	_connect()
	if hopper.arrival_tick != 0 or hopper.position == set_off_from:
		_problem = "%s wasn't put where they'd walked to" % hopper.id
	_run(end - _main._world.tick, "normal")


## Villagers who set off at least 2 ticks ago and won't arrive for 2 more.
func _hoppers() -> Array[Villager]:
	var found: Array[Villager] = []
	for villager: Villager in _main._world.entities_of("villager"):
		var is_hopping := villager.arrival_tick >= _main._world.tick + 2
		if is_hopping and villager._position_tick <= _main._world.tick - 2:
			found.append(villager)
	return found


## Runs that many ticks and checks that they all run at `speed`, take as long as
## they should, and leave the world at `speed_after` (by default the same).
func _run(ticks: int, speed: String, speed_after := speed) -> void:
	var seconds_per_tick: float = _config["seconds_per_tick"][speed]
	var frames := 0
	var target := _main._world.tick + ticks
	while _problem.is_empty() and _main._world.tick < target:
		var before: int = _main._world.tick
		if _main._speed.mode != speed or _main._world.is_light != (speed == "idle"):
			_problem = "expected %s speed, got %s" % [speed, _main._speed.mode]
			return
		_main._process(FRAME_SECONDS)
		_client.poll(0.0)
		frames += 1
		if _main._world.tick != before and _main._world.tick % TICKS_PER_CHECK == 0:
			_check()
	if not _problem.is_empty():
		return
	var off := absf(frames * FRAME_SECONDS - ticks * seconds_per_tick)
	if off > seconds_per_tick + FRAME_SECONDS:
		_problem = "%d ticks at %s speed were off by %.1f s" % [ticks, speed, off]
	elif _main._speed.mode != speed_after:
		_problem = "expected %s speed after that, got %s" % [speed_after, _main._speed.mode]


func _check() -> void:
	_checks += 1
	var problems: PackedStringArray = _invariants.check(_main._world)
	if not problems.is_empty():
		_problem = "\n".join(problems)
		return
	var is_light := _main._world.is_light
	_main._world = _invariants.reloaded
	_main._world.set_light(is_light)


func _connect() -> void:
	_client.open("127.0.0.1:%d" % _main._client_server.port())
	_wait_for(func() -> bool: return _main._speed.mode == "normal", "normal after connecting")
	if _main._world.is_light:
		_problem = "still at light detail with a client connected"


func _set_speed(body: Dictionary, expected: String) -> void:
	_client.send("set_speed", body)
	_wait_for(func() -> bool: return _main._speed.mode == expected, "%s speed" % expected)


## Lets the two ends talk, without any game time passing.
func _wait_for(done: Callable, what: String) -> void:
	var deadline := Time.get_ticks_msec() + GIVE_UP_MSEC
	while _problem.is_empty() and not done.call():
		_main._process(0.0)
		_client.poll(0.0)
		OS.delay_msec(1)
		if Time.get_ticks_msec() > deadline:
			_problem = "never got to %s" % what
