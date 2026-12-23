extends GutTest
## The PC client's view model, address parsing, camera and inspector, without a
## server.

const Connection := preload("res://client/connection.gd")
const FlyCamera := preload("res://client/fly_camera.gd")
const Content := preload("res://content.gd")
const Inspector := preload("res://client/inspector.gd")
const NeedWords := preload("res://client/need_words.gd")
const ViewModel := preload("res://client/view_model.gd")

const NEEDS := {
	"hunger": 71.0, "purpose": 60.0, "rest": 90.0, "safety": 80.0, "social": 55.0, "warmth": 70.0
}

const NORMAL := {"mode": "normal", "until_tick": null, "until_text": null}

var _model: ViewModel


func before_each() -> void:
	_model = ViewModel.new()
	var who := [
		{"id": "tom", "name": "Tom Holt", "family": "holt"},
		{"id": "ana", "name": "Ana Reed", "family": "reed"},
	]
	_model.apply("welcome", {"time_text": "spring day 1, year 1, 06:00", "speed": NORMAL}, 0)
	_model.apply("world_static", {"island_radius": 60.0, "places": [], "villagers": who}, 0)


func _snapshot(tick: int, tom: Vector2, activity := "idle") -> void:
	var villagers := []
	for id: String in ["tom", "ana"]:
		var spot := tom if id == "tom" else Vector2(20.0, 0.0)
		villagers.append(
			{"id": id, "x": spot.x, "z": spot.y, "activity": activity, "needs": NEEDS.duplicate()}
		)
	_model.apply(
		"snapshot", {"time_text": "tick %d" % tick, "speed": NORMAL, "villagers": villagers}, tick
	)


func test_the_first_snapshot_places_everyone_at_once() -> void:
	_snapshot(1, Vector2(5.0, 5.0))
	assert_eq(_model.position_of("tom"), Vector2(5.0, 5.0))
	assert_eq(_model.villagers["tom"].name, "Tom Holt")
	assert_eq(_model.time_text, "tick 1")


func test_villagers_slide_between_snapshots() -> void:
	_snapshot(1, Vector2.ZERO)
	_model.advance(4.0)
	_snapshot(2, Vector2(8.0, 0.0))
	assert_eq(_model.position_of("tom"), Vector2.ZERO)
	_model.advance(1.0)
	assert_almost_eq(_model.position_of("tom").x, 2.0, 0.001)
	_model.advance(2.0)
	assert_almost_eq(_model.position_of("tom").x, 6.0, 0.001)
	_model.advance(30.0)
	assert_eq(_model.position_of("tom"), Vector2(8.0, 0.0), "stops when it gets there")


func test_slides_or_snaps_by_the_tick_gap_however_far_the_walk() -> void:
	var far := Vector2(50.0, 0.0)
	var cases := {101: true, 102: true, 103: false, 700: false, 100: false, 40: false}
	for next_tick: int in cases:
		before_each()
		_snapshot(100, Vector2.ZERO)
		_model.advance(4.0)
		_snapshot(next_tick, far)
		var expected := Vector2.ZERO if cases[next_tick] else far
		assert_eq(_model.position_of("tom"), expected, "from tick 100 to %d" % next_tick)
	_model.apply("welcome", {"time_text": "", "speed": NORMAL}, 41)
	_snapshot(41, Vector2.ZERO)
	assert_eq(_model.position_of("tom"), Vector2.ZERO, "reconnecting snaps")


func test_an_early_snapshot_does_not_jerk_a_sliding_villager() -> void:
	_snapshot(1, Vector2.ZERO)
	_model.advance(4.0)
	_snapshot(2, Vector2(8.0, 0.0))
	_model.advance(2.0)
	var before := _model.position_of("tom")
	_snapshot(3, Vector2(8.0, 4.0))
	assert_eq(_model.position_of("tom"), before)


func test_villagers_who_leave_disappear() -> void:
	_snapshot(1, Vector2.ZERO)
	_model.apply("snapshot", {"time_text": "", "speed": NORMAL, "villagers": []}, 2)
	assert_eq(_model.villagers.size(), 0)


func test_a_click_finds_the_villager_in_front() -> void:
	_snapshot(1, Vector2.ZERO)
	var from := Vector3(-30.0, 1.0, 0.0)
	assert_eq(_model.villager_on_line(from, Vector3.RIGHT), "tom", "ana stands behind tom")
	assert_eq(_model.villager_on_line(-from + Vector3.UP * 2.0, Vector3.LEFT), "ana")
	assert_eq(_model.villager_on_line(from, Vector3.BACK), "")
	assert_eq(
		_model.villager_on_line(from + Vector3.UP * 5.0, Vector3.RIGHT), "", "over their heads"
	)


func test_a_full_bar_reads_as_good() -> void:
	var inspector: Inspector = autofree(Inspector.new())
	_snapshot(1, Vector2.ZERO, "eating")
	_model.select("tom")
	var wanted := {
		94.0: "Well fed", 60.0: "Fed", 33.0: "Hungry", 5.0: "Very hungry", 0.0: "Very hungry"
	}
	for value: float in wanted:
		_model.villagers["tom"].needs["hunger"] = value
		inspector.show_villager(_model)
		assert_eq(inspector._words["hunger"].text, wanted[value])
		assert_almost_eq(inspector._bars["hunger"].value, value, 0.1)
	assert_eq(inspector._words["rest"].text, "Rested")
	assert_eq(NeedWords.of("fresh_air", 3.0), "Fresh Air", "one that nobody has words for")


func test_every_need_has_words() -> void:
	for file in DirAccess.get_files_at(Content.default_dir().path_join("needs")):
		var need := file.get_basename()
		assert_has(NeedWords.WORDS, need)
		assert_eq(NeedWords.WORDS[need].size(), NeedWords.FROM.size())


func test_the_inspector_follows_the_messages() -> void:
	var inspector: Inspector = autofree(Inspector.new())
	_snapshot(1, Vector2.ZERO, "eating")
	inspector.show_villager(_model)
	assert_false(inspector.visible)
	_model.select("tom")
	inspector.show_villager(_model)
	assert_true(inspector.visible)
	for text: String in ["Tom Holt", "Eating", "hunger 71", "warmth 70", "purpose 60"]:
		assert_string_contains(inspector.text(), text)
	_model.apply(
		"villager_detail", {"re": "x", "found": true, "villager": {"id": "tom", "age": 41}}, 1
	)
	_snapshot(2, Vector2.ZERO, "walking home")
	_model.villagers["tom"].needs["hunger"] = 99.0
	inspector.show_villager(_model)
	for text: String in ["age 41", "Walking home", "hunger 99"]:
		assert_string_contains(inspector.text(), text)
	_model.apply("villager_detail", {"re": "y", "found": false}, 2)
	inspector.show_villager(_model)
	assert_false(inspector.visible, "closes when they're gone")


## Shows Tom's details with these fields, and returns the panel's text.
func _inspect(fields: Dictionary) -> String:
	var inspector: Inspector = autofree(Inspector.new())
	_snapshot(1, Vector2.ZERO)
	_model.select("tom")
	inspector.show_villager(_model)
	assert_false("null" in inspector.text(), "nor before the details are in")
	var villager := {"id": "tom", "age": 41}.merged(fields)
	_model.apply("villager_detail", {"re": "x", "found": true, "villager": villager}, 1)
	inspector.show_villager(_model)
	return inspector.text()


func test_the_inspector_shows_their_job() -> void:
	assert_string_contains(_inspect({"job": "woodcutter"}), "age 41, woodcutter")
	assert_string_contains(_inspect({"tool": 32}), "Tool, 32 uses left")
	assert_string_contains(_inspect({"tool": 1}), "Tool, 1 use left")
	assert_false("Tool" in _inspect({}))


func test_the_inspector_shows_what_is_on_their_mind() -> void:
	var memories := [{"tick": 9, "text": "Newest"}, {"tick": 2, "text": "Oldest"}]
	var text := _inspect(
		{"thought": "I'm thirsty.", "memories": memories, "reflection": "A good day."}
	)
	for line: String in ['"I\'m thirsty."', "- Newest\n- Oldest", '"A good day."']:
		assert_string_contains(text, line)
	assert_string_contains(_inspect({"memories": []}), "Nothing on their mind yet")


func test_the_inspector_shows_trust_and_fear() -> void:
	assert_string_contains(
		_inspect({"trust": 0.51, "fear": 0.2}), "Trust in you 51, fear of you 20"
	)


func test_the_inspector_says_nothing_about_a_mind_it_does_not_know() -> void:
	var text := _inspect({})
	assert_false("mind" in text or "Thinking" in text, text)
	assert_string_contains(_inspect({"memories": [], "thought": "Rain."}), 'Thinking: "Rain."')


func test_the_inspector_names_friends_and_rivals() -> void:
	var cases := {0.5: "Friends: Ana Reed", 0.2: "Friends: Ana Reed", -0.3: "Rivals: Ana Reed"}
	for score: float in cases:
		var feelings := [{"villager_id": "ana", "score": score}, {"villager_id": "x", "score": 1.0}]
		assert_string_contains(_inspect({"relationships": feelings}), cases[score])
	for score: float in [0.19, 0.0, -0.2]:
		var text := _inspect({"relationships": [{"villager_id": "ana", "score": score}]})
		assert_false("Friends" in text or "Rivals" in text)


func test_family_is_not_listed_again_as_friends() -> void:
	var ana := {"id": "ana", "name": "Ana Reed", "family": "reed", "parents": []}
	ana["partner"] = {"villager_id": "tom", "stage": "married"}
	var tom := {"id": "tom", "name": "Tom Holt", "family": "holt", "parents": []}
	tom["partner"] = {"villager_id": "ana", "stage": "married"}
	var feelings := [{"villager_id": "ana", "score": 0.9}]
	_model.apply("families", {"people": [tom, ana]}, 1)
	assert_false("Friends" in _inspect({"relationships": feelings}))
	feelings[0]["score"] = -0.6
	assert_string_contains(_inspect({"relationships": feelings}), "Rivals: Ana Reed", "that's news")
	tom["partner"] = null
	ana["partner"] = null
	feelings[0]["score"] = 0.9
	assert_string_contains(_inspect({"relationships": feelings}), "Friends: Ana Reed")
	ana["parents"] = ["tom"]
	assert_false("Friends" in _inspect({"relationships": feelings}), "a child")
	ana["parents"] = []
	tom["parents"] = ["ana"]
	assert_false("Friends" in _inspect({"relationships": feelings}), "a parent")


func test_an_answer_about_someone_else_is_ignored() -> void:
	_snapshot(1, Vector2.ZERO)
	_model.select("tom")
	var ana := {"id": "ana", "age": 30}
	_model.apply("villager_detail", {"re": "x", "found": true, "villager": ana}, 1)
	assert_eq(_model.details, {})


func test_addresses() -> void:
	assert_eq(Connection.url_of("godworld-dev"), "ws://godworld-dev:8770/v1/client")
	assert_eq(Connection.url_of(" 10.0.0.5:9000 "), "ws://10.0.0.5:9000/v1/client")
	assert_eq(Connection.url_of("ws://host:1/v1/client"), "ws://host:1/v1/client")
	for bad: String in [
		"", "a b", "host:port", "host:0", "host:70000", "http://host", "ws://host:1/other", "a:1:2"
	]:
		assert_eq(Connection.url_of(bad), "", bad)


func test_the_camera_flies_level_and_stays_above_the_ground() -> void:
	var camera: FlyCamera = add_child_autofree(FlyCamera.new())
	var start := camera.position
	camera.fly(Vector3.FORWARD, 5.0)
	assert_almost_eq(camera.position.y, start.y, 0.001, "forward is level, though it looks down")
	assert_almost_eq(camera.position.z, start.z - 5.0, 0.001)
	camera.fly(Vector3.DOWN, 1000.0)
	assert_almost_eq(camera.position.y, FlyCamera.MIN_HEIGHT, 0.001)
	camera.look(Vector2(0.0, -100000.0))
	assert_almost_eq(camera.rotation.x, FlyCamera.MAX_PITCH, 0.001)
	for i in 200:
		camera.zoom(-1, Vector2.ZERO)
		camera._process(0.1)
	assert_lte(camera.position.length(), FlyCamera.MAX_DISTANCE + 1.0)
