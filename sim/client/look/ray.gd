extends MeshInstance3D
## Soft light from above, for whatever the god does: a gift, a blessing, somebody who gets well, a
## dream. All of these share it, so that people learn what it means.
##   var ray := Ray.new(palette, 1.4)    # how wide, in metres
##   ray.strong = 0.5                    # 0 is nothing; it never needs more than 1

const Palette := preload("res://client/look/palette.gd")

const HIGH := 7.5
## How much of the light there is by day. At night less does the same.
const BRIGHT := 0.42

static var _paint: ShaderMaterial

var strong := 0.0:
	set(value):
		strong = value
		visible = value > 0.001
		set_instance_shader_parameter("strong", value * BRIGHT)


func _init(palette: Palette, wide: float, high := HIGH) -> void:
	var square := QuadMesh.new()
	square.size = Vector2(wide, high)
	square.center_offset = Vector3(0.0, high / 2.0, 0.0)
	mesh = square
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load("res://client/look/shaders/ray.gdshader")
	_paint.set_shader_parameter(
		"light_color", palette.color("lamplight-light").lerp(Color.WHITE, 0.3)
	)
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-wide, 0.0, -wide), Vector3(wide * 2.0, high, wide * 2.0))
	set_instance_shader_parameter("start", fposmod(wide * 7.3, 1.0))
	strong = 0.0
