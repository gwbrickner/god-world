extends Node3D
## Rain, snow, petals and leaves in the air around the camera.

## Snowflakes catch what light there is at night.
const Palette := preload("res://client/look/palette.gd")

const SNOW_GLOWS := 0.42
const BOX := Vector3(26.0, 14.0, 26.0)
## How many of each, how fast they fall, how much they sway and spin, and how solid.
const KINDS := {
	"rain": {"count": 5200, "fall": 13.0, "wind": 6.5, "sway": 0.0, "spin": 0.0, "alpha": 0.34},
	"snowfall": {"count": 2600, "fall": 1.1, "wind": 1.8, "sway": 0.35, "spin": 0.0, "alpha": 0.95},
	"petals": {"count": 160, "fall": 0.7, "wind": 2.0, "sway": 0.6, "spin": 2.2, "alpha": 1.0},
}

## Drops that burst on the ground.
const DRIPS := 500

var _paints := {}
var _drips := ShaderMaterial.new()


func _init() -> void:
	for kind: String in KINDS:
		_add(kind)
	_add_drips()


func show_look(now: Dictionary, palette: Palette) -> void:
	for kind: String in KINDS:
		var paint: ShaderMaterial = _paints[kind]
		var speed := Vector3(-float(now["wind"]) * KINDS[kind]["wind"], -KINDS[kind]["fall"], 0.4)
		paint.set_shader_parameter("speed", speed)
		paint.set_shader_parameter("amount", clampf(now[kind], 0.0, 1.0))
	_drips.set_shader_parameter("amount", clampf(now["rain"], 0.0, 1.0))
	_drips.set_shader_parameter("color", palette.color("snow"))
	_paints["petals"].set_shader_parameter("color_a", palette.color("second_leaf"))
	_paints["petals"].set_shader_parameter("color_b", palette.color("second_leaf-light"))
	for kind: String in ["rain", "snowfall"]:
		for key: String in ["color_a", "color_b"]:
			_paints[kind].set_shader_parameter(key, palette.color("snow"))


func _add(kind: String) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://client/look/shaders/falling.gdshader")
	for key: String in ["sway", "spin", "alpha", "count"]:
		paint.set_shader_parameter(key, float(KINDS[kind][key]))
	paint.set_shader_parameter("glow", SNOW_GLOWS if kind == "snowfall" else 0.0)
	paint.set_shader_parameter("box", BOX)
	paint.set_shader_parameter("streak", 1.0 if kind == "rain" else 0.0)
	paint.set_shader_parameter("is_line", 1.0 if kind == "rain" else 0.0)
	_paints[kind] = paint
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _shape(kind)
	many.instance_count = KINDS[kind]["count"]
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for i in many.instance_count:
		var at := Vector3(random.randf(), random.randf(), random.randf()) * BOX
		var size := Basis.from_scale(Vector3.ONE * random.randf_range(0.6, 1.2))
		many.set_instance_transform(i, Transform3D(size, at))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	instance.material_override = paint
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# They move in the shader, so the engine can't know where they are.
	instance.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(instance)


func _add_drips() -> void:
	_drips.shader = load("res://client/look/shaders/drip.gdshader")
	_drips.set_shader_parameter("count", float(DRIPS))
	var crown := QuadMesh.new()
	crown.size = Vector2(0.11, 0.09)
	crown.center_offset = Vector3(0.0, 0.045, 0.0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = crown
	many.instance_count = DRIPS
	for i in DRIPS:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	instance.material_override = _drips
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(instance)


func _shape(kind: String) -> Mesh:
	if kind == "rain":
		var streak := BoxMesh.new()
		streak.size = Vector3(0.0055, 0.42, 0.0055)
		return streak
	if kind == "snowfall":
		var flake := SphereMesh.new()
		flake.radius = 0.028
		flake.height = 0.056
		flake.radial_segments = 6
		flake.rings = 3
		return flake
	var petal := PrismMesh.new()
	petal.size = Vector3(0.07, 0.10, 0.004)
	return petal
