extends "people_case.gd"
## A family keeps its colour for good (#533), on everything that has one.

const BigDays := preload("res://client/big_days.gd")
const Looks := preload("res://client/looks.gd")

const NUMBERS := {"tom": 0, "holt": 1, "ana": 2}


## Tom's and Ana's families, and the Holts, who have died out.
func _families(numbers: Variant) -> void:
	var people := []
	for id: String in ["tom", "ana"]:
		people.append({"id": id, "name": id, "family": id, "age": 30, "partner": null})
	var died := {"date": "summer day 1, year 1", "cause": "old_age"}
	var hanne := {"id": "hanne", "name": "Hanne", "family": "holt", "age": 80, "partner": null}
	people.append(hanne.merged({"died": died}))
	var body := {"people": people}
	if numbers != null:
		body["numbers"] = numbers
	_model.apply("families", body, _tick)


## Tom wears a cloak with these patches on a cold day, and Ana is there or not.
func _a_cold_day(patches: Array, ana := {"x": 9.0}) -> void:
	var time := {"time_text": "winter day 1, year 9, 12:00"}
	_snapshot({"cloak": {"patches": patches}}, ana, time)
	_view._process(0.05)


func _patch() -> String:
	for mesh: MeshInstance3D in _person()._meshes:
		if mesh.name == "patch_1_lod0" and mesh.visible:
			return _person()._people._order[mesh.get_instance_shader_parameter("own_accent")]
	return ""


func test_nobodys_colour_changes_when_a_family_dies_out() -> void:
	_introduce()
	_families(NUMBERS)
	_a_cold_day(["holt", "tom"])
	assert_eq(_person("tom").who["family"], Looks.FAMILY[0])
	assert_eq(_person("ana").who["family"], Looks.FAMILY[2])
	assert_eq(_patch(), Looks.FAMILY[1], "the Holts' patch, though none of them lives")
	var body := _person("tom")
	_a_cold_day(["holt", "tom"], {})  # Ana was the last of hers
	assert_eq(_person("tom"), body, "Tom isn't even made again")
	assert_eq(_person("tom").who["family"], Looks.FAMILY[0])
	assert_eq(_patch(), Looks.FAMILY[1])
	assert_eq(Looks.colour_of("ana", _model), Looks.FAMILY[2])


func test_it_is_one_colour_on_clothes_flags_boats_and_patches() -> void:
	_introduce()
	_families(NUMBERS)
	_a_cold_day(["ana"])
	var colour: String = _person("ana").who["family"]
	assert_eq(_patch(), colour)
	assert_eq(BigDays._band_of("ana", _model), BigDays.BANDS[colour])
	assert_eq(BigDays._band_of("hanne", _model), BigDays.BANDS[Looks.FAMILY[1]], "the dead too")


func test_there_are_more_families_than_colours() -> void:
	_introduce()
	_families({"tom": 0, "ana": Looks.FAMILY.size()})
	assert_eq(Looks.colour_of("ana", _model), Looks.colour_of("tom", _model), "round again")


func test_an_older_sim_has_no_numbers() -> void:
	_introduce()
	_families(null)
	_a_cold_day(["ana"])
	assert_eq(_person("ana").who["family"], Looks.FAMILY[0], "by the alphabet, as ever")
	assert_eq(_person("tom").who["family"], Looks.FAMILY[1])
	assert_has(Looks.FAMILY, Looks.colour_of("holt", _model))
	_families(NUMBERS)
	_model.apply("welcome", {"world_id": "", "time_text": "", "speed": SPEED}, 0)
	assert_eq(_model.family_numbers, {}, "another server may have other families")
