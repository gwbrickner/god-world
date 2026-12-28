extends "people_case.gd"
## The card of a big deposit, "Build here", and who works at what stands there (#727). The messages
## are made up by the contract, and so is the content, until the sim's side is there.

const Client := preload("res://client/client.gd")
const DepositCard := preload("res://client/deposit_card.gd")
const DepositCrews := preload("res://client/deposit_crews.gd")
const Deposits := preload("res://client/deposits.gd")

const LOOKS := {"tom": {"body": "adult"}, "ana": {"body": "adult"}}
const DIG := {"doing": "dig", "place": "quarry_1"}

var _deposits: Deposits
var _card: DepositCard


func before_each() -> void:
	super()
	_deposits = Deposits.new()
	var stone := {"item": "stone", "amount": 400}
	_deposits.places = {"quarry_1": {"id": "quarry_1", "node": "stone", "resource": stone}}
	_deposits.places["clay_pit"] = {"id": "clay_pit", "node": "clay"}
	_deposits.buildings = {
		"quarry_crane":
		{
			"id": "quarry_crane",
			"label": "quarry crane",
			"on_node": "stone",
			"cost": {"wood": 40, "stone": 20},
			"requires_tech": ["masonry"]
		},
		"clay_works": {"id": "clay_works", "label": "clay works", "on_node": "clay"},
	}
	_deposits.skills = {"masonry": "Masonry"}
	_card = add_child_autofree(DepositCard.new(_deposits))
	_static()


func _static(more := []) -> void:
	var quarry := {"id": "quarry_1", "label": "The quarry", "x": 20.0, "z": -20.0, "radius": 5.0}
	var well := {"id": "well", "label": "The well", "x": 0.0, "z": 0.0, "radius": 1.5}
	var places := [quarry.merged({"provides": []}), well.merged({"provides": []})]
	_introduce(LOOKS, places + more)
	_snapshot({}, {}, {"resources": {"quarry_1": 390}})


func _on_it(building: String, more := {}) -> Dictionary:
	var place := {"id": "b1", "building": building, "label": building, "x": 20.0, "z": -20.0}
	place.merge({"w": 10, "d": 10, "look": 0, "radius": 5.0, "provides": []})
	return place.merged(more, true)


func test_only_a_deposit_has_a_card() -> void:
	assert_false(_card.open("well", _model))
	assert_false(_card.visible)
	assert_true(_card.open("quarry_1", _model))
	assert_string_contains(_card.text(), "The quarry\nThere's plenty of stone here.")
	assert_string_contains(_card.text(), "Build a quarry crane here")
	assert_string_contains(_card.text(), "Takes 40 wood and 20 stone. They need to know masonry.")
	assert_false("clay" in _card.text(), "that's for another one")
	_card.close.pressed.emit()
	assert_false(_card.visible)


func test_how_much_is_left_in_words() -> void:
	for step: Array in [
		[390, "plenty"], [100, "still some"], [3, "only a little"], [0, "no stone"]
	]:
		_snapshot({}, {}, {"resources": {"quarry_1": step[0]}})
		_card.open("quarry_1", _model)
		assert_string_contains(_card.text(), step[1])
		assert_false("%" in _card.text())


func test_the_sims_answer_is_shown_as_it_is() -> void:
	_card.open("quarry_1", _model)
	watch_signals(_card)
	_card.buttons["quarry_crane"].pressed.emit()
	assert_signal_emitted_with_parameters(_card, "build_chosen", ["quarry_crane", "quarry_1"])
	_card.wait_for("client-000007", _model)
	assert_true(_card.buttons["quarry_crane"].disabled, "not twice")
	var answer := {"re": "client-000001", "done": false, "text": "For somebody else."}
	assert_false(_card.hear(answer, _model))
	answer = {"re": "client-000007", "done": false, "text": "Nobody knows masonry yet."}
	assert_true(_card.hear(answer, _model))
	assert_string_contains(_card.text(), "Nobody knows masonry yet.")
	assert_false(_card.buttons["quarry_crane"].disabled, "he may try again")
	_card.wait_for("", _model)
	assert_string_contains(_card.text(), DepositCard.NO_CONNECTION)
	_card.put_away()
	_card.open("quarry_1", _model)
	assert_false("connection" in _card.text(), "an old answer is gone")


func test_one_building_for_each_deposit() -> void:
	_card.open("quarry_1", _model)
	var site := _on_it("quarry_crane", {"stage": 1, "stage_label": "wheel", "progress": 0.4})
	site.merge({"missing": {}, "builders": []})
	_snapshot({}, {}, {"projects": [site]})
	_card.refresh(_model)
	assert_string_contains(_card.text(), "The quarry crane is being built.")
	assert_eq(_card.buttons.size(), 0)
	_static([_on_it("quarry_crane")])
	assert_true(_card.open("b1", _model), "also with a click on the building")
	assert_string_contains(_card.text(), "The quarry\n")
	assert_string_contains(_card.text(), "The quarry crane stands here.")


func test_the_client_asks_and_hears() -> void:
	var client: Client = add_child_autofree(Client.new("", "user://gut_build_here.cfg"))
	client.deposit_card._deposits = _deposits
	client.model = _model
	client.deposit_card.open("quarry_1", _model)
	client.deposit_card.buttons["quarry_crane"].pressed.emit()
	assert_string_contains(client.deposit_card.text(), DepositCard.NO_CONNECTION)
	client.deposit_card.wait_for("client-000001", _model)
	var body := {"re": "client-000001", "done": true, "text": "They start tomorrow."}
	client._on_received("build_result", body, 1)
	assert_string_contains(client.deposit_card.text(), "They start tomorrow.")
	client._close_the_top_one()
	assert_false(client.deposit_card.visible)


func test_somebody_moves_it_and_the_others_dig_beside() -> void:
	for building: String in DepositCrews.BUILDINGS:
		_static([_on_it(building, {"id": building})])
		for minute in 18:
			var tom := DIG.merged({"x": 20.0, "z": -13.5})
			_snapshot(tom, DIG.merged({"x": 22.0, "z": -13.5}))
			_wait(3.0)
		var crew: DepositCrews.Crew = _view._deposit_crews._crews[building]
		assert_eq(crew.deposit, "quarry_1")
		assert_eq(crew.who, "tom", building)
		var walked := crew.works._walked
		assert_gt(walked, 1.0, building + " moves")
		assert_has(["walk", "grind", "pull"], _person().word(), building)
		assert_eq(_person("ana").word(), "dig", building)
		_snapshot({"x": 0.0, "z": 3.0}, {"x": 2.0, "z": 3.0})
		_wait(0.2)
		walked = crew.works._walked
		_wait(2.0)
		assert_eq(crew.works._walked, walked, "and stands still without them")
