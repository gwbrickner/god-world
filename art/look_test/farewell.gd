class_name Farewell
extends Node3D
## When somebody dies of old age: a small warm light leaves them and goes up into the evening.
##   var farewell := Farewell.new(palette)
##   person.add_child(farewell)
##   farewell.stop_at(6.0)      # one moment, for a picture

## The light grows on their chest, waits a little, and then rises, slowly at first.
const GROWS := 2.5
const WAITS := 1.0
const RISES := 9.0
const FROM := Vector3(0.0, 0.30, 0.30)
const HIGH := 11.0
const SWAY := 0.28
const TRAIL := 9

var _palette: Palette
var _light := OmniLight3D.new()
var _sparks: Array[MeshInstance3D] = []
var _time := 0.0


func _init(palette: Palette) -> void:
	_palette = palette


func _ready() -> void:
	for i in TRAIL + 1:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * (0.75 if i == 0 else 0.22 * (1.0 - i / (TRAIL + 3.0)))
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		paint.albedo_texture = Blessing._soft_spot()
		quad.material = paint
		var spark := MeshInstance3D.new()
		spark.mesh = quad
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(spark)
		_sparks.append(spark)
	_light.light_color = _palette.color("lamplight-light")
	_light.omni_range = 3.2
	_light.omni_attenuation = 1.3
	add_child(_light)
	_show()


func _process(delta: float) -> void:
	_time += delta
	_show()


func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_show()


func _place_at(time: float) -> Vector3:
	var share := clampf((time - GROWS - WAITS) / RISES, 0.0, 1.0)
	var up := share * share * (1.6 - 0.6 * share)
	return (
		FROM
		+ Vector3(sin(share * 9.0) * SWAY * sqrt(share), up * HIGH, cos(share * 7.0) * SWAY * share)
	)


func _show() -> void:
	var there := (
		smoothstep(0.0, GROWS, _time)
		* (1.0 - smoothstep(GROWS + WAITS + RISES * 0.8, GROWS + WAITS + RISES, _time))
	)
	var warm := _palette.color("lamplight-light")
	for i in _sparks.size():
		_sparks[i].position = _place_at(_time - i * 0.16)
		var strong := (
			there
			if i == 0
			else (
				there
				* 0.7
				* (1.0 - i / (TRAIL + 1.0))
				* smoothstep(GROWS + WAITS, GROWS + WAITS + 1.5, _time)
			)
		)
		(_sparks[i].mesh as QuadMesh).material.albedo_color = warm * strong
	_light.position = _place_at(_time)
	_light.light_energy = 1.6 * there
