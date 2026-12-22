extends MeshInstance3D
## The sea around the island (look/shaders/water.gdshader). The shader moves it. This gives it
## the shape of the coast and the light.

const Hills := preload("res://client/hills.gd")
const Materials := preload("res://client/look/materials.gd")

## Out to where the camera sees no farther, and round, so that it has no corners.
const RADIUS := 3400.0
const DEPTH := 1.0
## How far the water runs up the sand and back, in metres of height.
const RUNS_UP := 0.05

var _paint: ShaderMaterial


func _init() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
	disc.height = DEPTH
	disc.cap_bottom = false
	disc.radial_segments = 128
	mesh = disc
	position.y = Hills.SEA_LEVEL + RUNS_UP - DEPTH / 2.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func use_materials(materials: Materials) -> void:
	_paint = materials.water()
	_paint.set_shader_parameter("sea_level", Hills.SEA_LEVEL)
	_paint.set_shader_parameter("runs_up", RUNS_UP)
	material_override = _paint


func show_land(hills: Hills, island_radius: float) -> void:
	if hills.is_flat():  # an island that ends in a wall, with only sea around it
		var bottom := PackedFloat32Array([Hills.DEEPEST]).to_byte_array()
		var flat := Image.create_from_data(1, 1, false, Image.FORMAT_RF, bottom)
		_paint.set_shader_parameter("height_map", ImageTexture.create_from_image(flat))
		_paint.set_shader_parameter("height_points", 1.0)
	else:
		_paint.set_shader_parameter("height_map", ImageTexture.create_from_image(hills.picture()))
		_paint.set_shader_parameter("height_points", hills.picture().get_width())
		_paint.set_shader_parameter("height_area", hills.reach())
	_paint.set_shader_parameter("map_ends", island_radius)


func show_light(toward_sun: Vector3) -> void:
	_paint.set_shader_parameter("to_sun", toward_sun)
