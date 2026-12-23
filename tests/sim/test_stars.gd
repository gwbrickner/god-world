extends "people_case.gd"
## The stars of those who died, in the app (#533).

const Stars := preload("res://client/stars.gd")


func _grave(id: String, tick: int, more := {}) -> Dictionary:
	var grave := {"id": id, "name": id.capitalize(), "age": 70, "tick": tick, "cause": "old_age"}
	return grave.merged({"x": 20.0, "z": 5.0}).merged(more)


func _someone_who_died(date: String) -> Dictionary:
	var died := {"date": date, "cause": "old_age"}
	return {"name": "Hanne", "family": "a", "age": 70, "died": died, "partner": null}


## Two graves, and Hanne died on a summer day 1.
func _night(share := 1.0) -> void:
	_introduce()
	_snapshot({}, {}, {"time_text": "summer day 1, year 4, 23:00"})
	_model.graves = [_grave("jory", 900, {"trade": "fisher"}), _grave("hanne", 500)]
	_model.people = {"hanne": _someone_who_died("summer day 1, year 2")}
	_model.people_version += 1
	_view._process(0.05)
	_view._stars.set_night(share)


func test_the_oldest_come_first_and_have_their_day() -> void:
	_night()
	var dead := Stars.remembered(_model, "summer day 1,")
	assert_eq(dead.map(func(one: Dictionary) -> String: return one["id"]), ["hanne", "jory"])
	assert_eq([dead[0]["is_their_day"], dead[1]["is_their_day"]], [true, false])
	assert_eq(dead[1]["trade"], "fisher", "as the sim says it")
	assert_false(
		Stars.remembered(_model, "summer day 11,")[0]["is_their_day"], "not on another day"
	)


func test_whoever_points_at_them_reads_who_it_was() -> void:
	_night()
	var stars: Stars = _view._stars
	var camera: Camera3D = _view._camera
	camera.look_at_from_position(Vector3(0, 5, 0), Vector3(0, 5, 0) + stars._stars.ways["hanne"])
	var middle := camera.get_viewport().get_visible_rect().size / 2.0
	assert_true(_view._is_sky_at(middle))
	stars.go(_model, camera, middle)
	assert_true(stars._name.visible)
	assert_string_contains(stars._name.text, "Hanne")
	assert_string_contains(stars._name.text, "year 2")
	stars.go(_model, camera, Vector2.INF)
	assert_false(stars._name.visible)


func test_nobody_finds_a_star_by_day_or_in_the_ground() -> void:
	_night(0.0)
	var stars: Stars = _view._stars
	var camera: Camera3D = _view._camera
	camera.look_at_from_position(Vector3(0, 5, 0), Vector3(0, 5, 0) + stars._stars.ways["hanne"])
	var middle := camera.get_viewport().get_visible_rect().size / 2.0
	assert_false(_view._is_sky_at(middle), "by day")
	stars.go(_model, camera, middle)
	assert_false(stars._name.visible)
	stars.set_night(1.0)
	camera.look_at_from_position(Vector3(0, 5, 0), Vector3(3, 0, 0))
	assert_false(_view._is_sky_at(middle), "nobody lies under the ground there")


func test_an_older_sim_says_no_trade() -> void:
	_night()
	assert_eq(_view._stars._stars.ways.size(), 2, "they have stars all the same")
