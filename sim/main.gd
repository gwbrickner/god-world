extends Node
## Entry point for both the headless server and the PC client.
##
## Arguments go after `--`:
##   --smoke-test    print a marker and quit with exit code 0
##   --server        run the world at normal speed until stopped
##   --run-ticks N   run N ticks as fast as possible, then quit with exit code 0

const Content := preload("res://content.gd")
const TickClock := preload("res://tick_clock.gd")
const World := preload("res://world.gd")

const SMOKE_TEST_ARG := "--smoke-test"
const SERVER_ARG := "--server"
const RUN_TICKS_ARG := "--run-ticks"

## The server draws nothing, and ticks are seconds apart. Without a cap the
## headless main loop would run far more often than it needs to.
const SERVER_MAX_FPS := 10

var _world: World
var _clock: TickClock
var _config: Dictionary


func _ready() -> void:
	set_process(false)
	var args := OS.get_cmdline_user_args()
	if SMOKE_TEST_ARG in args:
		print("smoke-test: main scene ready (Godot %s)" % Engine.get_version_info().string)
		get_tree().quit(0)
	elif RUN_TICKS_ARG in args:
		_run_ticks(args)
	elif SERVER_ARG in args:
		_start_server()


func _process(delta: float) -> void:
	for i in _clock.advance(delta):
		_world.step()


func _start_server() -> void:
	if not _create_world():
		return
	_clock = TickClock.new(int(_config["max_catchup_ticks_per_frame"]))
	Engine.max_fps = SERVER_MAX_FPS
	set_process(true)
	print("server: started at tick %d (%s)" % [_world.tick, _world.time_text()])


func _run_ticks(args: PackedStringArray) -> void:
	var index := args.find(RUN_TICKS_ARG) + 1
	var value := args[index] if index < args.size() else ""
	if not value.is_valid_int() or value.to_int() < 0:
		_fail("%s needs a whole number of ticks, 0 or more" % RUN_TICKS_ARG)
		return
	if not _create_world():
		return
	for i in value.to_int():
		_world.step()
	print("run-ticks: finished at tick %d (%s)" % [_world.tick, _world.time_text()])
	get_tree().quit(0)


func _create_world() -> bool:
	_config = Content.load_object("config", "world")
	if _config.is_empty():
		_fail("no world settings")
		return false
	_world = World.new(_config)
	return true


func _fail(message: String) -> void:
	printerr("ERROR: %s" % message)
	get_tree().quit(1)
