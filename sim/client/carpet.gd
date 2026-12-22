extends MultiMeshInstance3D
## The thick grass around the camera (look/shaders/carpet.gdshader). The shader puts each tuft in
## its place. This only says where the camera is, how high the ground is, and where nothing
## grows.

const Hills := preload("res://client/hills.gd")
const Materials := preload("res://client/look/materials.gd")

## The high grass, and the low grass that closes the gaps right in front of the camera: tufts to
## a side of the square around the camera, and the metres between them.
const HIGH := {
	"across": 160, "spacing": 0.27, "blades": 7, "height": [0.13, 0.25], "wide": 0.012, "out": 0.07
}
const LOW := {
	"across": 190, "spacing": 0.125, "blades": 5, "height": [0.07, 0.13], "wide": 0.020, "out": 0.10
}
## From higher up than this, nobody sees it.
const HIGHEST := 24.0

var _kind: Dictionary
var _paint: ShaderMaterial


func _init(kind: Dictionary) -> void:
	_kind = kind
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _tuft(kind)
	multimesh.instance_count = kind["across"] * kind["across"]
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves them, so the engine can't know where they are.
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)


func use_materials(materials: Materials) -> void:
	var is_low := _kind == LOW
	_paint = materials.carpet(is_low)
	_paint.set_shader_parameter("across", _kind["across"])
	_paint.set_shader_parameter("spacing", _kind["spacing"])
	_paint.set_shader_parameter("reach", _kind["across"] * _kind["spacing"] / 2.0)
	_paint.set_shader_parameter("closed", float(is_low))
	material_override = _paint


## `taken` has a byte for each cell of a square `wide` metres across: 0 where grass grows.
func set_land(hills: Hills, taken: PackedByteArray, wide: float) -> void:
	var side := int(sqrt(taken.size()))
	if side == 0 or _paint == null:
		return
	var free := Image.create_from_data(side, side, false, Image.FORMAT_R8, taken)
	_paint.set_shader_parameter("taken_map", ImageTexture.create_from_image(free))
	_paint.set_shader_parameter("taken_area", wide)
	_paint.set_shader_parameter("height_map", ImageTexture.create_from_image(hills.picture()))
	_paint.set_shader_parameter("height_area", maxf(hills.reach(), 1.0))
	_paint.set_shader_parameter("height_points", hills.picture().get_width())


func follow(camera: Vector3, ground: float) -> void:
	visible = _paint != null and camera.y - ground < HIGHEST
	if visible:
		var above := Vector3(camera.x, camera.y - ground, camera.z)
		_paint.set_shader_parameter("camera_at", above)
		_paint.set_shader_parameter(
			"middle", (Vector2(camera.x, camera.z) / _kind["spacing"]).floor()
		)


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
	return tool.commit()
