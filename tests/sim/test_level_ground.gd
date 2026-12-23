extends "people_case.gd"
## Every building in the app stands on level ground, whichever way it's turned (#716).

const PlacedModel := preload("res://client/placed_model.gd")
const Yard := preload("res://client/yard.gd")

const KINDS := {
	"clay_jars": Vector2i(3, 2),
	"drying_rack": Vector2i(3, 2),
	"house": Vector2i(6, 5),
	"storehouse": Vector2i(5, 4),
	"field": Vector2i(8, 6)
}


## A slope, 20 centimetres for each metre along x, and some along z.
func _slope() -> Dictionary:
	var heights := range(3600).map(func(i: int) -> int: return (i % 60) * 40 + (i / 60) * 15)
	return {"size": 60, "cell": 2.0, "heights": heights, "trodden": [], "water": []}


func _place(id: String, building: String, at: Vector2) -> Dictionary:
	var size: Vector2i = KINDS[building]
	var place := {"id": id, "building": building, "label": "", "x": at.x, "z": at.y, "look": 1}
	return place.merged(
		{"radius": Vector2(size).length() / 2.0, "provides": [], "w": size.x, "d": size.y}
	)


## The highest and the lowest point under what's drawn, without its roof.
func _tilt(shape: PlacedModel, size: Vector2i) -> float:
	var heights := []
	for i in 11 * 11:
		var share := Vector2(i % 11, i / 11) / 10.0 - Vector2(0.5, 0.5)
		var at := shape.transform * Vector3(share.x * size.x, 0.0, share.y * size.y)
		heights.append(_model.hills.height_at(at.x, at.z))
	return heights.max() - heights.min()


func test_level_to_the_corners_wherever_it_looks() -> void:
	var places := []
	for i in 10:
		var kind: String = KINDS.keys()[i % 5]
		places.append(_place("place_%d" % i, kind, Vector2.from_angle(i * 0.63) * 27.0))
	_introduce({}, places)
	_model.apply("ground", _slope(), 0)
	var site := _place("site", "clay_jars", Vector2(3.3, -9.1))
	site.merge({"stage": 1, "stage_label": "jars", "progress": 0.5, "missing": {}, "builders": []})
	for i in 2:
		_snapshot({}, {}, {"projects": [site]})
		_view._process(0.05)
	for i in 10:
		var shape: PlacedModel = _view.place_shapes["place_%d" % i]
		var kind: String = KINDS.keys()[i % 5]
		assert_lt(_tilt(shape, KINDS[kind]), 0.05, kind)
		var ground := _model.hills.height_at(shape.position.x, shape.position.z)
		assert_almost_eq(shape.position.y, ground, 0.02, "it neither floats nor sinks")
	assert_lt(_tilt(_view.project_shapes["site"], KINDS["clay_jars"]), 0.05, "a site too")
