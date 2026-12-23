extends GutTest
## Clothes of the Renaissance, on the same people (#536).

const ModelLibrary := preload("res://client/model_library.gd")
const People := preload("res://client/look/people.gd")

const TOM := {"trade": "farmer", "size": "adult", "cut": "tunic"}

var _library: ModelLibrary
var _people: People


func before_each() -> void:
	_library = ModelLibrary.new()
	_people = _library.people()


func _parts(more: Dictionary, season := "summer", weather := "clear") -> Array[String]:
	return _people.parts(_people.dressed(TOM.merged(more, true), season, weather))


func test_without_an_era_nothing_changes() -> void:
	var today := _parts({})
	assert_has(today, "tunic")
	assert_has(today, "apron")
	assert_eq(_parts({"era": "medieval"}), today)
	assert_eq(_parts({"fine": true}), today, "nobody is dressed finely yet")


func test_most_people_change_a_little_and_keep_what_their_trade_wears() -> void:
	var shown := _parts({"era": "renaissance"})
	for part: String in ["jerkin", "apron", "straw_hat", "hoe"]:
		assert_has(shown, part)
	assert_does_not_have(shown, "tunic")
	assert_has(_parts({"era": "renaissance", "cut": "dress"}), "kirtle")


func test_those_who_are_well_off_dress_finely_and_keep_their_tool() -> void:
	var fine := {"era": "renaissance", "fine": true}
	var shown := _parts(fine)
	for part: String in ["doublet", "puffs", "sleeves", "ruff", "beret", "hoe"]:
		assert_has(shown, part)
	for part: String in ["tunic", "apron", "straw_hat"]:
		assert_does_not_have(shown, part)
	assert_has(_parts(fine.merged({"cut": "dress"})), "round_hood")
	assert_has(_parts(fine.merged({"cut": "robe"})), "coat")
	var caped := _parts(fine.merged({"half_cape": true}))
	assert_has(caped, "half_cape")
	assert_does_not_have(caped, "puffs")


func test_warm_clothes_go_over_them() -> void:
	var fine := {"era": "renaissance", "fine": true, "half_cape": true}
	for how: Dictionary in [
		fine, fine.merged({"cloak": ["orange"]}), fine.merged({"cut": "dress"})
	]:
		for part: String in ["puffs", "ruff", "half_cape"]:
			assert_does_not_have(_parts(how, "winter"), part)
			assert_does_not_have(_parts(how, "summer", "rain"), part)
	assert_eq(_parts(fine, "winter").count("sleeves"), 1)


func test_a_wreath_takes_the_place_of_the_beret() -> void:
	var fine := {"era": "renaissance", "fine": true, "wreath": {"model": "flowers"}}
	assert_does_not_have(_parts(fine), "beret")
	assert_has(_parts(fine), "hair_top")


func test_children_who_have_a_hat_get_a_beret() -> void:
	for size: String in ["child", "small_child"]:
		var child := {
			"era": "renaissance", "fine": true, "size": size, "cut": "dress", "hat": "cap"
		}
		assert_has(_parts(child), "beret")
