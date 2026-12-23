extends MultiMeshInstance3D
## The thick grass around the camera (look/shaders/carpet.gdshader). The shader puts each tuft in
## its place. This only says where the camera is and where nothing grows. The heights are in
## its material.

const ModelLibrary := preload("res://client/model_library.gd")

## The high grass, and the low grass that closes the gaps right in front of the camera: tufts to
## a side of the square around the camera, and the metres between them.
const HIGH := {
	"name": "high",
	"across": 160,
	"spacing": 0.27,
	"blades": 7,
	"height": [0.13, 0.25],
	"wide": 0.012,
	"out": 0.07
}
const LOW := {
	"name": "low",
	"across": 190,
	"spacing": 0.125,
	"blades": 5,
	"height": [0.07, 0.13],
	"wide": 0.020,
	"out": 0.10
}
## The artist's low wide tuft, under both and farther out.
const TUFT := {"name": "tuft", "across": 110, "spacing": 0.42, "file": "ground_tuft"}
## From higher up than this, nobody sees it.
const HIGHEST := 24.0
## Only what's in front of the camera is drawn, and so much more to either side: the camera may
## still turn before the picture is drawn. In degrees, and in metres around the camera.
const SPARE_TURN := 14.0
const SPARE := 1.5

## The squares that are drawn, counted from the middle of the island.
var cells := Rect2i()

var _kind: Dictionary
var _paint: ShaderMaterial


func _init(kind: Dictionary) -> void:
	_kind = kind
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _tuft(LOW if "file" in kind else kind)  # until the models are there
	multimesh.instance_count = kind["across"] * kind["across"]
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves them, so the engine can't know where they are.
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)


func use_library(library: ModelLibrary) -> void:
	if "file" in _kind and library.people() != null:  # the models are there
		multimesh.mesh = _with_tips(library.model_set().shared_mesh(_kind["file"]))
	_paint = library.materials().carpet(_kind["name"])
	_paint.set_shader_parameter("spacing", _kind["spacing"])
	_paint.set_shader_parameter("reach", _kind["across"] * _kind["spacing"] / 2.0)
	_paint.set_shader_parameter("closed", 0.0 if _kind == HIGH else 1.0)
	material_override = _paint


func show_share(share: float) -> void:
	_paint.set_shader_parameter("share", share)


## `taken` has a byte for each cell of a square `wide` metres across: 0 where grass grows.
func set_land(taken: PackedByteArray, wide: float) -> void:
	var side := int(sqrt(taken.size()))
	if side == 0 or _paint == null:
		return
	var free := Image.create_from_data(side, side, false, Image.FORMAT_R8, taken)
	_paint.set_shader_parameter("taken_map", ImageTexture.create_from_image(free))
	_paint.set_shader_parameter("taken_area", wide)


func follow(camera: Camera3D, ground: float) -> void:
	var at := camera.position
	visible = _paint != null and at.y - ground < HIGHEST
	if visible:
		_paint.set_shader_parameter("camera_at", Vector3(at.x, at.y - ground, at.z))
		var spacing: float = _kind["spacing"]
		var across: int = _kind["across"]
		var here := Vector2(at.x, at.z)
		var seen := seen_by(camera, across * spacing / 2.0)
		var low := Vector2i((seen.position / spacing).floor())
		var high := Vector2i((seen.end / spacing).ceil())
		var all := Rect2i(
			Vector2i((here / spacing).floor()) - Vector2i.ONE * (across / 2), Vector2i.ONE * across
		)
		cells = Rect2i(low, high - low).intersection(all)
		_paint.set_shader_parameter("first", cells.position)
		_paint.set_shader_parameter("in_a_row", maxi(cells.size.x, 1))
		multimesh.visible_instance_count = cells.get_area()


## The ground in front of the camera, as far as `reach`: x and z of a box around it.
static func seen_by(camera: Camera3D, reach: float) -> Rect2:
	var here := Vector2(camera.position.x, camera.position.z)
	var whole := Rect2(here, Vector2.ZERO).grow(reach)
	var high := tan(deg_to_rad(camera.fov / 2.0))
	var size := (
		camera.get_viewport().get_visible_rect().size if camera.is_inside_tree() else Vector2.ONE
	)
	var wide := high * size.x / maxf(size.y, 1.0)
	var ahead := -camera.basis.z
	var way := Vector2(ahead.x, ahead.z)
	# Looking down that far, it also sees the ground behind itself.
	if (
		rad_to_deg(asin(clampf(-ahead.y, -1.0, 1.0))) + camera.fov / 2.0 > 88.0
		or way.is_zero_approx()
	):
		return whole
	var side := 0.0
	for x: float in [-wide, wide]:
		for y: float in [-high, high]:
			var ray := camera.basis * Vector3(x, y, -1.0)
			side = maxf(side, absf(way.angle_to(Vector2(ray.x, ray.z))))
	side += deg_to_rad(SPARE_TURN)
	var seen := Rect2(here, Vector2.ZERO).grow(SPARE)
	for turn: float in [-side, side]:
		seen = seen.expand(here + way.normalized().rotated(clampf(turn, -PI, PI)) * reach)
	for straight: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if absf(way.angle_to(straight)) < side:
			seen = seen.expand(here + straight * reach)
	return seen.intersection(whole)


## A few bent blades that lean away from each other. UV.y is how far up a blade it is.
static func _tuft(kind: Dictionary) -> ArrayMesh:
	var wide: float = kind["wide"]
	var out_most: float = kind["out"]
	var random := RandomNumberGenerator.new()
	random.seed = 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in kind["blades"]:
		var out := Vector3.FORWARD.rotated(
			Vector3.UP, TAU * i / kind["blades"] + random.randf() * 0.6
		)
		var side := out.cross(Vector3.UP) * wide * random.randf_range(0.8, 1.25)
		var foot := out * out_most * random.randf_range(0.15, 1.0)
		var height: float = random.randf_range(kind["height"][0], kind["height"][1])
		var bend := random.randf_range(0.03, 0.10)
		var knee := foot + out * bend * 0.35 + Vector3.UP * height * 0.6
		var top := foot + out * bend + Vector3.UP * height
		var points := [foot - side, foot + side, knee - side * 0.8, knee + side * 0.8, top]
		var ups := [0.0, 0.0, 0.6, 0.6, 1.0]
		for corner: int in [0, 1, 2, 1, 3, 2, 2, 3, 4]:
			tool.set_uv(Vector2(0.0, ups[corner]))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(points[corner])
	tool.index()  # corners that two triangles share are worked out once
	return tool.commit()


## A model for the shader: UV.y says how far up a point is, as in _tuft().
static func _with_tips(model: Mesh) -> ArrayMesh:
	var arrays := model.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var top := maxf(model.get_aabb().end.y, 0.001)
	var tips := PackedVector2Array()
	for point in points:
		tips.append(Vector2(0.0, clampf(point.y / top, 0.0, 1.0)))
	arrays[Mesh.ARRAY_TEX_UV] = tips
	arrays[Mesh.ARRAY_COLOR] = null
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
