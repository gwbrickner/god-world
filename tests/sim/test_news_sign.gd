extends GutTest
## The small sign when something has happened (#646).

const Client := preload("res://client/client.gd")
const NewsSign := preload("res://client/news_sign.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}
const SETTINGS := "user://gut_news_sign.cfg"

var _model: ViewModel
var _sign: NewsSign
var _tick := 0


func before_each() -> void:
	_tick = 0
	_model = ViewModel.new()
	_sign = add_child_autofree(NewsSign.new())
	_connect_to(_model)


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func _connect_to(model: ViewModel) -> void:
	model.apply("welcome", {"world_id": "w", "time_text": "", "speed": SPEED}, 0)
	model.apply("world_static", {"island_radius": 60.0, "places": [], "villagers": []}, 0)


func _minute(more := {}) -> void:
	_tick += 1
	var body := {"time_text": "", "speed": SPEED, "villagers": []}
	_model.apply("snapshot", body.merged(more, true), _tick)
	_sign.show_news(_model, 0.0, true)


func _happens(text: String, kind := "started") -> void:
	var entry := {"tick": _tick, "kind": kind, "text": text, "villager_ids": [], "cause": "nature"}
	_model.apply("happenings", {"happenings": [entry.merged({"x": 9.0, "z": 4.0})]}, _tick)


func _wait(seconds: float, may_show := true) -> void:
	for i in roundi(seconds * 10.0):
		_sign.show_news(_model, 0.1, may_show)


func _request(id: String, status := "open") -> Dictionary:
	var asked := {"id": id, "kind": "building", "title": "A house", "status": status}
	return asked.merged({"askers": [{"villager_id": "mira", "name": "Mira Holt"}]})


func test_one_at_a_time_and_gone_after_some_seconds() -> void:
	_minute()
	_wait(1.0)
	assert_eq(_sign.text(), "")
	_happens("The village started a house")
	_happens("Tom was born", "birth")
	_wait(1.0)
	assert_eq(_sign.text(), "The village started a house")
	assert_almost_eq(_sign.modulate.a, 1.0, 0.01)
	_wait(NewsSign.SECONDS)
	assert_eq(_sign.text(), "Tom was born")
	_wait(NewsSign.SECONDS + 0.2)
	assert_eq(_sign.text(), "")
	assert_false(_sign.visible)


func test_only_what_lead_named_gets_one() -> void:
	_minute()
	_happens("The dog barked", "dog_barked")
	_happens("Ana died", "death")
	_wait(0.5)
	assert_eq(_sign.text(), "")


func test_a_new_request_has_one_and_an_old_one_has_none() -> void:
	_minute({"requests": [_request("old")]})
	_wait(0.5)
	assert_eq(_sign.text(), "", "it was there before the app")
	_minute({"requests": [_request("old"), _request("new"), _request("done", "granted")]})
	_wait(0.5)
	assert_eq(_sign.text(), "Mira Holt asks you: A house")
	_minute({"requests": [_request("old"), _request("new")]})
	_wait(NewsSign.SECONDS + 0.2)
	assert_eq(_sign.text(), "", "once is enough")


func test_none_in_fast_speed_and_none_of_it_afterwards() -> void:
	_minute()
	_happens("The village started a house")
	_wait(1.0)
	_minute({"speed": {"mode": "fast", "until_tick": null, "until_text": null}})
	_happens("The first house was finished", "first")
	_wait(1.0)
	assert_eq(_sign.text(), "", "the one that was there is gone too")
	_minute()
	_wait(1.0)
	assert_eq(_sign.text(), "")


func test_many_at_once_do_not_pile_up() -> void:
	_minute()
	for i in 9:
		_happens("Line %d" % i)
	var seen := {}
	for i in 40:
		_wait(1.0)
		seen[_sign.text()] = true
	assert_eq(seen.keys(), ["Line 6", "Line 7", "Line 8", ""])


func test_it_waits_while_the_recap_is_there() -> void:
	_minute()
	_happens("The village started a house")
	_wait(20.0, false)
	assert_false(_sign.visible)
	_wait(1.0)
	assert_eq(_sign.text(), "The village started a house")


func test_after_a_new_connection_everything_before_is_old() -> void:
	_minute()
	_happens("The village started a house")
	_connect_to(_model)
	_minute({"requests": [_request("new")]})
	_wait(0.5)
	assert_eq(_sign.text(), "")
	_happens("Tom was born", "birth")
	_wait(0.5)
	assert_eq(_sign.text(), "Tom was born")


func test_a_click_flies_there() -> void:
	var client: Client = add_child_autofree(Client.new("127.0.0.1:1", SETTINGS))
	client.set_process(false)
	client._on_received("welcome", {"world_id": "w", "time_text": "", "speed": SPEED}, 0)
	var house := {"id": "h", "label": "", "x": 20.0, "z": 0.0, "radius": 4.0, "provides": []}
	house.merge({"building": "house", "w": 6, "d": 5})
	var mira := {"id": "mira", "name": "Mira Holt", "family": "holt"}
	var body := {"island_radius": 60.0, "places": [house], "villagers": [mira]}
	client._on_received("world_static", body, 0)
	mira = {"id": "mira", "x": -9.0, "z": 5.0, "activity": "", "needs": {}}
	body = {"time_text": "", "speed": SPEED, "villagers": [mira], "requests": [_request("r")]}
	client._on_received("snapshot", body, 1)
	client.view._process(0.05)
	var goals := {
		Vector2(20.0, 0.0): {"text": "", "where": "h", "x": 20.0, "z": 0.0},
		Vector2(-20.0, 12.0): {"text": "", "where": "gone", "x": -20.0, "z": 12.0},
		Vector2(-9.0, 5.0): {"text": "", "asker": "mira"},
	}
	for spot: Vector2 in goals:
		client.news_sign._shown = goals[spot]
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		client.news_sign._gui_input(click)
		client.view._camera._glide.custom_step(10.0)
		var at: Vector3 = client.view._camera.position
		assert_between(Vector2(at.x, at.z).distance_to(spot), 1.0, 16.0)
	assert_eq(client.model.selected, "mira", "whoever asks, with their card")
	assert_true(client.village_column.ask.button_pressed, "and what they ask for")
