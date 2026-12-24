extends GutTest
## Two villagers in the PC app's own view, for the tests of what they look like and do.

const IslandView := preload("res://client/island_view.gd")
const Person := preload("res://client/person.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}

var _model: ViewModel
var _view: IslandView
var _tick := 0


func before_each() -> void:
	_tick = 0
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)  # each test decides how the time goes
	_view._crowd._rhythm.has_rests = false  # by luck, and test_sounds_never_repeat has them


func _introduce(looks := {}, places := []) -> void:
	var who := []
	for id: String in ["tom", "ana"]:
		var one := {"id": id, "name": id.capitalize(), "family": id}
		if id in looks:
			one["looks"] = looks[id]
		who.append(one)
	_model.apply("world_static", {"island_radius": 60.0, "places": places, "villagers": who}, _tick)


func _snapshot(tom: Dictionary, ana := {}, more := {}) -> void:
	_tick += 1
	var villagers := []
	for one: Array in [["tom", tom], ["ana", ana]]:
		if one[0] == "tom" or not ana.is_empty():
			var entry := {"id": one[0], "x": 8.0, "z": 0.0, "activity": "", "needs": {}}
			villagers.append(entry.merged(one[1], true))
	var body := {"time_text": "", "speed": SPEED, "villagers": villagers}
	_model.apply("snapshot", body.merged(more, true), _tick)


## Lets time go by, in frames.
func _wait(seconds: float) -> void:
	for i in ceili(seconds * 30.0):
		_model.advance(1.0 / 30.0)
		_view._process(1.0 / 30.0)


func _person(id := "tom") -> Person:
	return _view.bodies[id] as Person


func _flat(id := "tom") -> Vector2:
	return Vector2(_view.bodies[id].position.x, _view.bodies[id].position.z)


## Whether they look toward a spot, give or take 5 degrees.
func _looks_at(id: String, spot: Vector2) -> bool:
	var way := spot - _flat(id)
	var off := angle_difference(_view.bodies[id].rotation.y, atan2(way.x, way.y))
	return absf(off) < deg_to_rad(5.0)
