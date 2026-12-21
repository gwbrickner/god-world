extends GutTest
## The server loop: real frame time in, whole ticks out.

const Main := preload("res://main.gd")

var _saved_max_fps: int


func before_each() -> void:
	_saved_max_fps = Engine.max_fps


func after_each() -> void:
	Engine.max_fps = _saved_max_fps


func test_server_ticks_once_every_five_real_seconds() -> void:
	var main: Main = add_child_autofree(Main.new())
	main._start_server()
	# Drive the frames by hand so the test doesn't wait on real time.
	main.set_process(false)
	main._process(4.5)
	assert_eq(main._world.tick, 0)
	main._process(0.5)
	assert_eq(main._world.tick, 1)
	main._process(10.0)
	assert_eq(main._world.tick, 3)


func test_nothing_runs_without_a_mode() -> void:
	var main: Main = add_child_autofree(Main.new())
	assert_false(main.is_processing())
	assert_null(main._world)
