extends GutTest
## The server loop: real frame time in, whole ticks out.

const Main := preload("res://main.gd")

const DIR := "user://gut_main_saves"


class LateBrain:
	extends Main.BrainLink
	var is_there := false
	var memories: Array[Dictionary] = []

	func start(_url: String) -> void:
		pass

	func poll(_delta: float, _world: Main.World) -> void:
		pass

	func is_open() -> bool:
		return is_there

	func send(type: String, body: Dictionary, _tick := 0) -> void:
		if type == "memory_event":
			memories.append(body)


var _saved_max_fps: int


func before_each() -> void:
	_saved_max_fps = Engine.max_fps


func after_each() -> void:
	Engine.max_fps = _saved_max_fps
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


## Real seconds per tick with no client connected.
func _idle(main: Main) -> float:
	return main._config["seconds_per_tick"]["idle"]


func test_a_server_nobody_watches_ticks_at_idle_speed() -> void:
	var main: Main = add_child_autofree(Main.new())
	main._client_port = "0"
	main._start_server(DIR)
	# Drive the frames by hand so the test doesn't wait on real time.
	main.set_process(false)
	main._process(_idle(main) - 0.5)
	assert_eq(main._world.tick, 0)
	main._process(0.5)
	assert_eq(main._world.tick, 1)
	main._process(2.0 * _idle(main))
	assert_eq(main._world.tick, 3)


func test_nothing_runs_without_a_mode() -> void:
	var main: Main = add_child_autofree(Main.new())
	assert_false(main.is_processing())
	assert_null(main._world)


func test_autosaves_every_game_hour() -> void:
	var main: Main = add_child_autofree(Main.new())
	main._client_port = "0"
	main._start_server(DIR)
	main.set_process(false)
	var path := main._store.path_for(main._world.world_id)
	assert_eq(main._autosave_every_ticks, 60)
	for i in 59:
		main._process(_idle(main))
	assert_eq(main._store.read(path)["tick"], 0, "only the save from the start")
	main._process(_idle(main))
	assert_eq(main._store.read(path)["tick"], 60)


func test_made_requests_close_once_the_brain_can_hear_about_it() -> void:
	var brain := LateBrain.new()
	var main: Main = add_child_autofree(Main.new())
	main._client_port = "0"
	main._brain = brain
	main._brain_url = "ws://pretend"
	main._start_server(DIR)
	main.set_process(false)
	var world := main._world
	world.requests.post_idea(world.entities["ana"], "a windmill", "My arms hurt.", world)
	world.requests.answer("request-1", "build_it", world)
	var line := "The god made the windmill"
	var about := {"world": world.world_id, "request": "request-1", "made": ["windmill"]}
	main._fulfilments.assign([about.merged({"line": line})])
	main._process(0.0)
	assert_eq(world.requests.board.size(), 1, "nobody would remember it yet")
	brain.is_there = true
	main._process(0.0)
	main._process(0.0)
	assert_eq(brain.memories.map(func(m: Dictionary) -> String: return m["text"]), [line])
	var saved := main._store.read(main._store.path_for(world.world_id))
	assert_eq(saved["requests"], [], "saved at once, so the next start doesn't tell them again")


func test_an_empty_save_gets_its_island() -> void:
	var old_world: Main.World = Main.World.new(Main.Content.load_object("config", "world"))
	old_world.step()
	assert_true(Main.SaveStore.new(DIR).write(old_world))
	var main: Main = add_child_autofree(Main.new())
	main._client_port = "0"
	main._start_server(DIR)
	main.set_process(false)
	assert_eq(main._world.world_id, old_world.world_id)
	assert_eq(main._world.tick, 1)
	assert_eq(main._world.entities_of("villager").size(), 8)


func test_a_long_stall_is_caught_up_over_several_frames() -> void:
	var main: Main = add_child_autofree(Main.new())
	main._client_port = "0"
	main._start_server(DIR)
	main.set_process(false)
	var cap := int(main._config["max_catchup_ticks_per_frame"])
	main._process(720.0 * _idle(main))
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
	main._process(_idle(main))
	assert_eq(main._world.tick, 721, "then back to one at a time")
