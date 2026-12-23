extends RefCounted
## Puts up what comes out on a big day: a wedding, a festival or a funeral. What stands where is
## in big_days.json, seen from the middle: the well, or the grave.
##   var days := BigDays.new(models)
##   var feast := days.put_up(self, "festival", Vector3.ZERO, height_at)
## `middle` is seen from the parent, and `turn` is the grave's own. `height_at` is a function that
## gives the ground's height at x and z. Take the day down again with `feast.queue_free()`.

const ModelSet := preload("res://client/look/model_set.gd")

const FILE := "res://client/look/big_days.json"
const COLOURS: Array[String] = ["red", "yellow", "blue", "green"]
## How long a piece of string or garland is, and how far apart things hang on it.
const PIECE := 0.5
const APART := {"lanterns": 0.95, "pennants": 0.36}
const HANGS := {"lanterns": "paper_lantern", "pennants": "pennant"}
## Tables and the stage stay level, so they stand on the highest ground under them: how wide
## and deep they are. Their legs go on below the ground.
const LEVEL := {
	"long_table": Vector2(2.0, 0.8), "long_bench": Vector2(1.9, 0.3), "stage": Vector2(2.9, 2.0)
}

var data: Dictionary

var _models: ModelSet


func _init(models: ModelSet) -> void:
	_models = models
	data = JSON.parse_string(FileAccess.get_file_as_string(FILE))


func put_up(
	parent: Node3D, day: String, middle: Vector3, height_at: Callable, turn := 0.0
) -> Node3D:
	var all := Node3D.new()
	all.name = day.capitalize()
	parent.add_child(all)
	all.position = middle
	all.rotation_degrees.y = turn
	var on := func(at: Vector2) -> float:
		var there := all.transform * Vector3(at.x, 0.0, at.y)
		return float(height_at.call(there.x, there.z)) - middle.y
	for thing: Array in data[day]["things"]:
		var at := Vector2(thing[1][0], thing[1][1])
		var up := _level(at, thing[2], LEVEL.get(thing[0], Vector2.ZERO), on)
		if thing[0] == "banner":
			banner(_models, all, thing[3][0], Vector3(at.x, up, at.y), thing[2])
			continue
		var model := _models.place(all, thing[0], Vector3(at.x, up, at.y), thing[2])
		if thing.size() > 3:
			show_only(model, thing[3])
	for string: Array in data[day].get("strings", []):
		var ends: Array[Vector3] = []
		for end: Array in [string[1], string[2]]:
			ends.append(Vector3(end[0], end[2] + on.call(Vector2(end[0], end[1])), end[1]))
		hang(_models, all, string[0], ends[0], ends[1], string[3])
	return all


## Hangs a garland, or a string with lanterns or pennants, between two points. `slack` is how far
## its middle hangs below them, in metres.
static func hang(
	models: ModelSet, parent: Node3D, kind: String, from: Vector3, to: Vector3, slack := 0.3
) -> Node3D:
	var all := Node3D.new()
	parent.add_child(all)
	var at := func(t: float) -> Vector3:
		return from.lerp(to, t) + Vector3.DOWN * slack * 4.0 * t * (1.0 - t)
	var length := 0.0
	for i in 24:
		length += (at.call(i / 24.0) as Vector3).distance_to(at.call((i + 1) / 24.0))
	var count := maxi(roundi(length / PIECE), 2)
	for i in count:
		var a: Vector3 = at.call(float(i) / count)
		var b: Vector3 = at.call(float(i + 1) / count)
		var piece := models.place(all, "garland" if kind == "garland" else "string", (a + b) / 2.0)
		# Along x, with its front to the side: flowers look out, whichever way it runs.
		var along := (b - a).normalized()
		var side := along.cross(Vector3.UP).normalized()
		piece.basis = Basis(along * a.distance_to(b) / PIECE, side.cross(along), side)
	if kind not in HANGS:
		return all
	var turn := rad_to_deg(atan2(-(to.z - from.z), to.x - from.x))
	var hung := maxi(floori(length / float(APART[kind])), 1)
	for i in hung:
		var model := models.place(all, HANGS[kind], at.call((i + 0.5) / hung), turn)
		show_only(model, ["light", COLOURS[i % COLOURS.size()]])
	return all


## A pole with a cloth in one of the COLOURS.
static func banner(
	models: ModelSet, parent: Node3D, colour: String, at: Vector3, turn := 0.0
) -> Node3D:
	var pole := models.place(parent, "banner", at, turn)
	var hook: Node3D = pole.find_child("cloth", true, false)
	show_only(models.place(pole, "banner_cloth", hook.position), [colour])
	return pole


## Leaves only these parts of a model.
static func show_only(model: Node3D, parts: Array) -> void:
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		if String(mesh.name).left(-5) not in parts:
			mesh.free()


## Where somebody sits or stands on one of the things: at the spot with this name, seen from the
## same middle, and which way they look.
func spot(feast: Node3D, thing: int, name: String) -> Array:
	var mark: Node3D = feast.get_child(thing).find_child(name, true, false)
	var place := feast.global_transform.affine_inverse() * mark.global_transform
	return [place.origin, rad_to_deg(place.basis.get_euler().y)]


func _level(at: Vector2, turn: float, size: Vector2, on: Callable) -> float:
	var up: float = on.call(at)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		up = maxf(up, on.call(at + (corner * size / 2.0).rotated(-deg_to_rad(turn))))
	return up
