extends GutTest
## The PC app's cards for the living and the dead, graves, chronicle and recap (#370), against
## the sim's real client server.

const Client := preload("res://client/client.gd")
const ClientServer := preload("res://client_server.gd")
const Content := preload("res://content.gd")
const Inspector := preload("res://client/inspector.gd")
const NewWorld := preload("res://new_world.gd")
const People := preload("res://client/people.gd")
const SelfTest := preload("res://client/self_test.gd")
const Speed := preload("res://speed.gd")
const ViewModel := preload("res://client/view_model.gd")
const World := preload("res://world.gd")

const SETTINGS := "user://gut_client_lives.cfg"

var _world: World
var _server: ClientServer
var _client: Client


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS)  # a client writes it when it goes, after after_each()
	_world = NewWorld.create(Content.load_object("config", "world"))
	_world.self_build.is_on = false
	assert_eq(NewWorld.populate(_world), "")
	_server = ClientServer.new(1000.0, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))
	assert_eq(_server.listen(0), OK)
	_open()


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func _open() -> void:
	_client = add_child_autofree(Client.new("127.0.0.1:%d" % _server.port(), SETTINGS))


func _until(condition: Callable, what: String) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			fail_test("never happened: %s" % what)
			return false
		_server.poll(_world)
		await get_tree().process_frame
	return true


func _is_showing() -> bool:
	return _client.model.tick == _world.tick and not _client.model.people.is_empty()


func _has_details() -> bool:
	return not _client.model.details.is_empty()


func test_a_card_has_the_family_and_a_relative_opens_theirs() -> void:
	await _until(_is_showing, "the families")
	_client.select("mira")
	await _until(_has_details, "Mira's details")
	_client.inspector.show_villager(_client.model)
	var text := _client.inspector.text()
	assert_string_contains(text, "Married to Tom Holt")
	assert_string_contains(text, "Children: Elsie Holt")
	assert_string_contains(text, "age 27")
	_client.inspector._family.meta_clicked.emit("elsie")
	assert_eq(_client.model.selected, "elsie")
	_client.inspector.show_villager(_client.model)
	assert_string_contains(_client.inspector.text(), "Parents: Tom Holt, Mira Holt")


func test_only_what_the_server_sends_is_on_the_card() -> void:
	assert_eq(Inspector._about_text({"age": 27}), ", age 27")
	var stands_in := {"age": 44, "job": "stone cutter", "trade": "farmer"}
	assert_eq(Inspector._about_text(stands_in), ", age 44")
	assert_eq(Inspector._known_text(stands_in), "Farmer, new to it. Stone cutter today")
	var all := {
		"age": 41,
		"job": "gatherer",
		"health": "ill",
		"trade": "healer",
		"practice": 0.254,
		"guild": "in the woodcutters' guild",
		"reputation": "the generous Fenns",
		"feuds": ["the Holts"],
		"habits": ["goes to the well at dusk"],
	}
	var text := Inspector._about_text(all) + "\n" + Inspector._known_text(all)
	for part: String in [
		", age 41",
		"Healer, still learning. Gatherer today",
		"Gravely ill",
		"In the woodcutters' guild",
		"One of the generous Fenns",
		"Feuding with the Holts",
		"Goes to the well at dusk"
	]:
		assert_string_contains(text, part)
	assert_string_contains(Inspector._work_text({"trade": "x", "practice": 1}), "X, a master")
	var usual := {"age": 30, "job": "baker", "trade": "baker"}
	assert_eq(Inspector._known_text(usual), "Baker, new to it", "it's said once")


func test_the_card_says_what_a_scholar_works_on() -> void:
	var study := {"bent": "plants"}
	assert_eq(Inspector._known_text({"study": study}), "Cares most about what grows")
	study.merge({"question": "Why does the food rot?", "step": "look", "tried": 0})
	var line := "Watches where the trouble is: Why does the food rot?"
	assert_eq(Inspector._known_text({"study": study}), line)
	study.merge({"step": "try", "tried": 1}, true)
	line = "Tries something: Why does the food rot? 1 try failed"
	assert_eq(Inspector._known_text({"study": study}), line)


func test_the_dead_have_a_card_and_a_grave() -> void:
	await _until(_is_showing, "the families")
	_client.select("hanne")
	_world.deaths.die(_world.entities["hanne"], "old_age", _world)
	for i in 2 * 1440:
		_world.step()
	await _until(func() -> bool: return _client.model.graves.size() == 1, "a grave")
	await _until(func() -> bool: return _client.view.grave_shapes.size() == 1, "it's drawn")
	_client.inspector.show_villager(_client.model)
	assert_true(_client.inspector.visible, "still chosen")
	var text := _client.inspector.text()
	assert_string_contains(text, "Hanne Fenn")
	assert_string_contains(text, "Died of old age at 62, spring day 1, year 1")
	assert_string_contains(text, "Children: Oskar Fenn")
	assert_false(_client.inspector._needs.visible)

	var grave: Dictionary = _client.model.graves[0]
	var label: Label3D = _client.view.grave_shapes["hanne"].get_child(0)
	assert_false(label.visible)
	_client.view.show_grave_text("hanne")
	assert_true(label.visible)
	assert_string_contains(label.text, "Hanne Fenn\nDied of old age at 62")
	var above := Vector3(grave["x"], 10.0, grave["z"])
	assert_eq(_client.model.grave_on_line(above, Vector3.DOWN), grave)
	assert_eq(_client.model.grave_on_line(above + Vector3(9, 0, 9), Vector3.DOWN), {})


func test_the_chronicle_has_the_news_and_the_history_newest_first() -> void:
	_world.chronicle.keep(0, "wedding", "Mira and Tom got married", ["mira", "tom"])
	_world.chronicle.add_news(0, "A [b]wedding[/b] by the well.")
	await _until(_is_showing, "the world")
	_client.chronicle.toggle()
	await _until(func() -> bool: return _client.model.news.size() == 1, "the news")
	_world.step()
	_world.chronicle.keep(1, "birth", "Pip Holt was born", ["pip"])
	await _until(func() -> bool: return _client.model.history.size() == 2, "the birth")
	_client.chronicle.show_chronicle(_client.model)
	var history := _client.chronicle.text("History")
	assert_lt(history.find("Pip Holt was born"), history.find("Mira and Tom got married"))
	assert_string_contains(history, "Mira Holt, Tom Holt")
	var news := _client.chronicle.text("News")
	assert_string_contains(news, "A [b]wedding[/b] by the well.")
	assert_string_starts_with(news, "Today\nPip Holt was born\n", "until its news is written")
	_client.chronicle.person_chosen.emit("tom")
	assert_eq(_client.model.selected, "tom")


func test_a_recap_stays_until_it_is_closed() -> void:
	await _until(_is_showing, "the world")
	assert_false(_client.recap_box.visible)
	_client.model.apply("recap", {"since_tick": 1, "text": "It was quiet."}, 9)
	await get_tree().process_frame
	assert_true(_client.recap_box.visible)
	assert_eq(_client.recap_box.text(), "It was quiet.")
	_client.recap_box.close.pressed.emit()
	await get_tree().process_frame
	assert_false(_client.recap_box.visible)


func test_escape_closes_one_window_after_the_other() -> void:
	await _until(_is_showing, "the world")
	_client.chronicle.toggle()
	_client.model.apply("recap", {"since_tick": 1, "text": "It was quiet."}, 9)
	await get_tree().process_frame
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	_client._input(escape)
	await get_tree().process_frame
	assert_false(_client.recap_box.visible)
	assert_true(_client.chronicle.visible)
	_client._input(escape)
	assert_false(_client.chronicle.visible)


func test_a_new_entry_does_not_move_what_he_is_reading() -> void:
	await _until(_is_showing, "the world")
	for i in 60:
		_world.chronicle.keep(0, "birth", "Child %d was born" % i, [])
	_client.chronicle.toggle()
	_world.step()
	await _until(func() -> bool: return _client.model.history.size() == 60, "the history")
	_client.chronicle.tabs.current_tab = 1
	var box: RichTextLabel = _client.chronicle._texts["History"]
	var bar := box.get_v_scroll_bar()
	await _until(func() -> bool: return bar.max_value > 1000.0, "it's long")
	bar.value = 300.0
	var from_bottom := bar.max_value - bar.value
	_world.step()
	_world.chronicle.keep(1, "wedding", "Mira and Tom got married", [])
	await _until(func() -> bool: return _client.model.history.size() == 61, "the wedding")
	for i in 3:
		await get_tree().process_frame
	assert_almost_eq(bar.max_value - bar.value, from_bottom, 2.0)
	assert_gt(bar.value, 300.0)


func test_the_last_tick_seen_is_kept_and_sent() -> void:
	var seen := []
	_server.client_returned.connect(
		func(_w: World, _c: Object, tick: int) -> void: seen.append(tick)
	)
	for i in 5:
		_world.step()
	await _until(_is_showing, "the world")
	assert_eq(seen, [], "this PC never saw it before")
	_client.free()
	for i in 7:
		_world.step()
	_open()
	await _until(func() -> bool: return not seen.is_empty(), "coming back")
	assert_eq(seen, [5])


func test_an_older_server_without_any_of_it_is_fine() -> void:
	var model := ViewModel.new()
	model.villagers["tom"] = ViewModel.Villager.new()
	model.villagers["tom"].name = "Tom Holt"
	model.selected = "tom"
	var inspector: Inspector = autofree(Inspector.new())
	inspector.show_villager(model)
	assert_true(inspector.visible)
	assert_eq(People.family_text("tom", model), "")
	assert_eq(People.name_of("nobody", model), "nobody")


func test_the_self_test_checks_the_new_windows() -> void:
	_world.chronicle.keep(0, "first", "The first field was finished", [])
	var test: SelfTest = add_child_autofree(SelfTest.new("127.0.0.1:%d" % _server.port()))
	test.set_process(false)
	var is_ready := func() -> bool:
		_world.step()
		return test._has_everything() and test._entries.size() == 1
	await _until(is_ready, "the self-test")
	assert_eq(test.lives_problem(), "")
	test._entries.append({"text": "Nobody saw this"})
	assert_string_contains(test.lives_problem(), "the chronicle doesn't show")
	test._graves.append({"id": "x", "x": 0.0, "z": 0.0})
	assert_string_contains(test.lives_problem(), "graves drawn")
