extends MultiMeshInstance3D
## The thick grass around the camera (look/shaders/carpet.gdshader). The shader puts each tuft in
## its place. This only says where the camera is, how high the ground is, and where nothing
## grows.

const Hills := preload("res://client/hills.gd")
const Materials := preload("res://client/look/materials.gd")

## Tufts to a side of the square around the camera, and the metres between them.
const ACROSS := 160
const SPACING := 0.27
const BLADES := 7
## From higher up than this, nobody sees it.
const HIGHEST := 24.0

var _paint: ShaderMaterial


func _init() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _tuft()
	multimesh.instance_count = ACROSS * ACROSS
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves them, so the engine can't know where they are.
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)


func use_materials(materials: Materials) -> void:
	_paint = materials.carpet()
	_paint.set_shader_parameter("across", ACROSS)
	_paint.set_shader_parameter("spacing", SPACING)
	_paint.set_shader_parameter("reach", ACROSS * SPACING / 2.0)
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
		_paint.set_shader_parameter("middle", (Vector2(camera.x, camera.z) / SPACING).floor())


## A few bent blades that lean away from each other. UV.y is how far up a blade it is.
static func _tuft() -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in BLADES:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / BLADES + random.randf() * 0.6)
		var side := out.cross(Vector3.UP) * random.randf_range(0.010, 0.015)
		var foot := out * random.randf_range(0.01, 0.07)
		var height := random.randf_range(0.13, 0.25)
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
