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


func test_an_hour_long_stall_is_caught_up_over_several_frames() -> void:
	var main: Main = add_child_autofree(Main.new())
	main._start_server()
	main.set_process(false)
	var cap := int(main._config["max_catchup_ticks_per_frame"])
	main._process(3600.0)
	assert_eq(main._world.tick, cap)
	var frames := 1
	while main._world.tick < 720 and frames < 720:
		var before: int = main._world.tick
		main._process(0.0)
		assert_between(main._world.tick - before, 1, cap)
		frames += 1
	assert_eq(frames, ceili(720.0 / cap))
	main._process(0.0)
	assert_eq(main._world.tick, 720, "caught up exactly")
	main._process(5.0)
	assert_eq(main._world.tick, 721, "then back to normal speed")
