extends RefCounted
## What every model is painted with, and what smoke and lamplight look like. One of these for
## the whole island, so that everything shares the same few materials and one palette.

const Paints := preload("res://client/look/paints.gd")
const Palette := preload("res://client/look/palette.gd")

## What the palette starts with, until the daylight says which season it is.
const SEASON := "summer"
const PUFFS := 14
## As many as the ground can show at once: MOST_SCORCHES in scorch.gdshaderinc.
const MOST_SCORCHES := 8

## How strong each effect is: 1 is as designed, 0.5 is half of it, and 0 is none.
const EFFECTS := "res://client/look/effects.json"
const LAMP_FADES_AT := 60.0

## How much of an effect is left on weaker graphics cards, by its name.
var less := {}
var palette := Palette.new(SEASON)
var paints := Paints.new(palette)

var _effects: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EFFECTS))
var _ground: ShaderMaterial
var _carpets: Dictionary[String, ShaderMaterial] = {}  # by the name in carpet.gd
var _land := []  # its picture, points and width
var _wood := []  # where trees stand close: the picture, and how wide it reaches
var _puddles := 0.0
var _parched := 0.0
var _scorches: Array[Vector4] = []
var _growing: ShaderMaterial
var _smoke: ShaderMaterial
var _puff := SphereMesh.new()


func _init() -> void:
	_puff.radius = 0.2 * strength("smoke")
	_puff.height = 0.36 * strength("smoke")
	_puff.radial_segments = 16
	_puff.rings = 8


func strength(effect: String) -> float:
	return _effects.get(effect, 1.0) * less.get(effect, 1.0)


## For weaker graphics cards: `shares` says how much of each effect is left.
func thin(shares: Dictionary) -> void:
	less = shares


## For a mesh's surface, by the name its material has in the model.
func paint(kind: String) -> ShaderMaterial:
	return paints.material(kind)


## The same paint, for a part that's still going up: it hides what isn't built yet.
func growing() -> ShaderMaterial:
	if _growing == null:
		_growing = paint("paint").duplicate()  # with the same palette texture
		_growing.shader = load("res://client/look/shaders/growing.gdshader")
	return _growing


## The ground: a meadow with worn paths, and shade beside walls and trees.
func ground() -> ShaderMaterial:
	if _ground == null:
		_ground = ShaderMaterial.new()
		_ground.shader = load("res://client/look/shaders/island.gdshader")
		color_ground()
	return _ground


## The heights of the land: `points` to a side of a square that's `wide` metres across. The ground
## and its grass read them in their shaders, so when this picture changes, they move.
func show_land(heights: Texture2D, points: int, wide: float) -> void:
	_land = [heights, points, wide]
	for paint: ShaderMaterial in [ground()] + _carpets.values():
		_put_land(paint)


func _put_land(paint: ShaderMaterial) -> void:
	if not _land.is_empty():
		paint.set_shader_parameter("height_map", _land[0])
		paint.set_shader_parameter("height_points", _land[1])
		paint.set_shader_parameter("height_area", _land[2])


## The thick grass that stands on it, close to the camera.
func carpet(kind := "high") -> ShaderMaterial:
	if kind not in _carpets:
		_carpets[kind] = ShaderMaterial.new()
		_carpets[kind].shader = load("res://client/look/shaders/carpet.gdshader")
		color_ground()
		_show_what_is_left()
		_put_scorches(_carpets[kind])
		_put_land(_carpets[kind])
		_put_wood(_carpets[kind])
	return _carpets[kind]


func wet_sand() -> Color:
	return palette.color("path").lerp(palette.color("timber"), 0.34)


## The season has changed: the ground and its grass always have the same colours.
func color_ground() -> void:
	for paint: ShaderMaterial in [ground()] + _carpets.values():
		for key: String in ["grass", "near_hills"]:
			paint.set_shader_parameter(key, palette.color(key))
		paint.set_shader_parameter("path_color", palette.color("path"))
		paint.set_shader_parameter("wet_sand", wet_sand())
		var litter := palette.color("path").lerp(palette.color("timber"), 0.56)
		paint.set_shader_parameter("litter", litter)
		paint.set_shader_parameter("fallen", palette.color("leaves"))
		paint.set_shader_parameter("stone_color", palette.color("stone"))
		var meadow := palette.color("grass").lerp(palette.color("green"), 0.42)
		paint.set_shader_parameter("meadow", meadow)
		paint.set_shader_parameter(
			"straw", palette.color("roof").lerp(palette.color("green"), 0.26)
		)


## Where people walk, and where it's shady (worn.gd).
func mark_ground(marks: Texture2D, reach: float) -> void:
	for paint: ShaderMaterial in [ground()] + _carpets.values():
		paint.set_shader_parameter("marks_map", marks)
		paint.set_shader_parameter("marks_area", Vector3(0.0, 0.0, reach))


## Where trees stand close (forest_floor.gd). The floor there has leaves and moss, and no meadow.
func mark_wood(wood: Texture2D, reach: float) -> void:
	_wood = [wood, reach]
	for paint: ShaderMaterial in [ground()] + _carpets.values():
		_put_wood(paint)


func _put_wood(paint: ShaderMaterial) -> void:
	if not _wood.is_empty():
		paint.set_shader_parameter("wood_map", _wood[0])
		paint.set_shader_parameter("wood_area", _wood[1])


## How much lower than usual the sea stands, in metres: the ground it leaves is wet, with ribs and
## small pools (low_tide.gd).
func lay_bare(drop: float) -> void:
	ground().set_shader_parameter("low_tide", drop)


## What the weather leaves behind, from 0 to 1: water on the paths, and yellow grass.
func leave_behind(puddles: float, parched: float) -> void:
	_puddles = puddles * strength("puddles")
	_parched = parched * strength("drought")
	_show_what_is_left()


func _show_what_is_left() -> void:
	for paint: ShaderMaterial in [ground()] + _carpets.values():
		paint.set_shader_parameter("parched", _parched)
		paint.set_shader_parameter("puddles", _puddles)


## Where he has struck today, each as `Bolt.mark()` says it. Call it now and then, because they
## fade within a day. Of too many, the last ones show.
func scorch(marks: Array[Vector4]) -> void:
	_scorches = marks.filter(func(mark: Vector4) -> bool: return mark.w > 0.0)
	_scorches = _scorches.slice(-MOST_SCORCHES)
	for paint: ShaderMaterial in [ground()] + _carpets.values():
		_put_scorches(paint)


func _put_scorches(paint: ShaderMaterial) -> void:
	var all := PackedVector4Array(_scorches)
	all.resize(MOST_SCORCHES)
	paint.set_shader_parameter("scorched", all)
	paint.set_shader_parameter("scorches", _scorches.size())


## Drifts of flowers, which only the ground shows from far away. The picture has their colours,
## each as strong as they stand there, and `reach` is how wide it lies in metres.
func mark_flowers(drifts: Texture2D, reach: float) -> void:
	ground().set_shader_parameter("flower_map", drifts)
	ground().set_shader_parameter("flower_area", reach)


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
