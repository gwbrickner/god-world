extends "people_case.gd"
## The cloak that's handed down, on the villagers of the app (#533).

const Looks := preload("res://client/looks.gd")

const WINTER := {"time_text": "winter day 5, year 3, 12:00"}


func before_each() -> void:
	super()
	_introduce({"tom": {"skin": 1, "hair": 1, "body": "adult"}})


func _wearing(patches: Array, more := {}, tom := {}) -> void:
	var cloak := {} if patches.is_empty() else {"cloak": {"patches": patches}}
	_snapshot(cloak.merged(tom), {"x": 9.0}, WINTER.merged(more, true))
	_view._process(0.05)


## The colours of the patches that show, the first one first.
func _colours() -> Array:
	var order: Array = _person()._people._order
	var found := []
	for number in range(1, 6):
		for mesh: MeshInstance3D in _person()._meshes:
			if mesh.name == "patch_%d_lod0" % number and mesh.visible:
				found.append(order[mesh.get_instance_shader_parameter("own_accent")])
	return found


func test_it_shows_with_a_patch_for_every_family() -> void:
	_wearing(["ana", "tom"])
	assert_true(_person().is_showing("cloak"))
	var families := ["ana", "tom"]
	assert_eq(_colours(), [Looks.patch_of("ana", families), Looks.patch_of("tom", families)])
	assert_ne(_colours()[0], _colours()[1])
	for part: String in ["fur", "cape", "shawl"]:
		assert_false(_person().is_showing(part), "in place of the %s" % part)


func test_it_comes_off_and_they_go_on_with_what_they_do() -> void:
	_wearing(["ana"], {}, {"doing": "think"})
	_wait(1.0)
	var person := _person()
	var moment: float = person._player.current_animation_position
	_wearing([], {}, {"doing": "think"})
	assert_false(person.is_showing("cloak"))
	assert_eq(_colours(), [])
	assert_eq(_person(), person, "it's still the same body")
	assert_almost_eq(person._player.current_animation_position, moment, 0.3, "without a jump")
	_wearing(["ana"], {}, {"doing": "think"})
	assert_true(person.is_showing("cloak"), "and on again on the next cold day")


func test_a_new_generation_sews_on_another_patch() -> void:
	_wearing(["ana"])
	assert_eq(_colours().size(), 1)
	_wearing(["ana", "tom"])
	assert_eq(_colours().size(), 2)
	# The sim sends the last four. If there were ever five, the oldest is the one to go.
	_wearing(["gone", "ana", "tom", "ana", "tom"])
	var families := ["ana", "tom"]
	var last := ["ana", "tom", "ana", "tom"].map(Looks.patch_of.bind(families))
	assert_eq(_colours(), last)


func test_a_family_that_died_out_keeps_its_colour() -> void:
	var colour := Looks.patch_of("holt", ["ana", "tom"])
	assert_has(Looks.FAMILY, colour)
	assert_eq(Looks.patch_of("holt", ["ana"]), colour)


func test_with_a_wreath_and_with_empty_hands() -> void:
	var wedding := {"place": "well", "villager_ids": ["tom", "ana"], "start_tick": 0}
	var with_food := {"doing": "carry", "carrying": "food", "trade": "fisher"}
	_wearing(["ana"], {"wedding": wedding}, with_food)
	assert_true(_person().is_showing("cloak"))
	assert_not_null(_person()._wreath)
	assert_eq(_person()._dressed["hat"], "")
	assert_eq(_person().item(), "", "nobody brings a basket to their wedding")
	assert_eq(_colours().size(), 1)


func test_an_older_sim_sends_none() -> void:
	_wearing([])
	assert_false(_person().is_showing("cloak"))
