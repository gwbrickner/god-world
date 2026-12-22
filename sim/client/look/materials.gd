extends RefCounted
## What every model is painted with, and what smoke and lamplight look like. One of these for
## the whole island, so that everything shares the same few materials and one palette.

const Paints := preload("res://client/look/paints.gd")
const Palette := preload("res://client/look/palette.gd")

## The sim's clock doesn't choose the season's colours yet (#384).
const SEASON := "summer"
const PUFFS := 14

## How strong each effect is: 1 is as designed, 0.5 is half of it, and 0 is none.
const EFFECTS := "res://client/look/effects.json"

## The wind on a calm day. Every shader reads the same one, the global `wind`.
const CALM_WIND := 0.25
const LAMP_FADES_AT := 60.0

var palette := Palette.new(SEASON)
var paints := Paints.new(palette)

var _effects: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EFFECTS))
var _growing: ShaderMaterial
var _smoke: ShaderMaterial
var _puff := SphereMesh.new()


func _init() -> void:
	RenderingServer.global_shader_parameter_set("wind", CALM_WIND * strength("wind"))
	_puff.radius = 0.2 * strength("smoke")
	_puff.height = 0.36 * strength("smoke")
	_puff.radial_segments = 16
	_puff.rings = 8


func strength(effect: String) -> float:
	return _effects.get(effect, 1.0)


## For a mesh's surface, by the name its material has in the model.
func paint(kind: String) -> ShaderMaterial:
	return paints.material(kind)


## The same paint, for a part that's still going up: it hides what isn't built yet.
func growing() -> ShaderMaterial:
	if _growing == null:
		_growing = paint("paint").duplicate()  # with the same palette texture
		_growing.shader = load("res://client/look/shaders/growing.gdshader")
	return _growing


## Soft puffs that rise from a chimney. The shader moves them. `start` is from 0 to 1, so that
## not every chimney puffs at once.
func smoke(start: float) -> MultiMeshInstance3D:
	if _smoke == null:
		_smoke = ShaderMaterial.new()
		_smoke.shader = load("res://client/look/shaders/smoke.gdshader")
		var grey := palette.color("snow").lerp(palette.color("wall_shaded"), 0.24)
		_smoke.set_shader_parameter("smoke_color", grey)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _puff
	many.instance_count = PUFFS
	for i in PUFFS:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var puffs := MultiMeshInstance3D.new()
	puffs.multimesh = many
	puffs.material_override = _smoke
	puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puffs.custom_aabb = AABB(Vector3(-7.0, -1.0, -3.0), Vector3(9.0, 6.0, 5.0))
	puffs.set_instance_shader_parameter("start", start)
	return puffs


func lamp_energy(is_first: bool) -> float:
	return (1.5 if is_first else 1.0) * strength("lamplight")


## The light that falls out of a window. The first one of a house is the brightest.
func lamplight(is_first: bool) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.omni_range = 7.0 if is_first else 5.0
	lamp.light_energy = lamp_energy(is_first)
	lamp.omni_attenuation = 1.2
	lamp.light_color = palette.color("lamplight").lerp(palette.color("dusk"), 0.25)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = LAMP_FADES_AT
	return lamp
