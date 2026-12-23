extends RefCounted
## The two materials everything is painted with. Which colour a face has is written in its
## UV, as a column of one small palette texture. So a whole village needs two materials,
## and when the season turns, updating that texture recolours all of it.

const Palette := preload("res://client/look/palette.gd")

const SUFFIXES: Array[String] = ["", "-dark", "-light", "-deep", "-warm", "-straw"]
const ROWS := 4
## The colour a paint turns to at its foot, the heights where it starts and ends, and how
## strongly.
const FEET := {
	"wall_lit": ["wall_shaded", 0.0, 1.2, 0.2],
	"timber": ["dark_wood", 0.0, 2.2, 0.35],
	"roof": ["roof_edge", 1.4, 3.4, 0.35],
	# Its own colour, because leaves are orange in autumn.
	"grass": ["grass-deep", 0.0, 0.13, 0.45],
}
## Materials with a shader of their own name. All others are "painted".
const SHADERS: Array[String] = ["leaf", "pond", "butterfly", "bird", "bee", "fish"]
const POND := "pond"
const CLAY := Color(0.72, 0.71, 0.70)

var clay := false

var _palette: Palette
var _texture: ImageTexture
var _made := {}


func _init(palette: Palette) -> void:
	_palette = palette


## The material for a mesh's surface: "paint", "leaf" for the leaves that can drop, or "pond" for
## still water. The game
## asks for "butterfly", "bird", "bee" and "fish" itself, for what those shaders move.
func material(kind: String) -> ShaderMaterial:
	if _texture == null:
		_texture = ImageTexture.create_from_image(_image())
	if not _made.has(kind):
		var made := ShaderMaterial.new()
		var shader := kind if kind in SHADERS else "painted"
		made.shader = load("res://client/look/shaders/%s.gdshader" % shader)
		made.set_shader_parameter("palette", _texture)
		var leaves := _palette.order.find("leaves") * SUFFIXES.size()
		made.set_shader_parameter("leaf_columns", Vector2i(leaves, leaves + 2 * SUFFIXES.size()))
		made.set_shader_parameter("lamp_color", _palette.color("lamplight"))
		made.set_shader_parameter("still_green", _palette.color("green").lightened(0.12))
		if kind == POND:
			_color_pond(made)
		_made[kind] = made
	return _made[kind]


func recolor() -> void:
	if _texture:
		_texture.update(_image())
	if _made.has(POND):
		_color_pond(_made[POND])


## As the streams have it (stream_water.gd), but still water shows more of the sky.
func _color_pond(made: ShaderMaterial) -> void:
	var sea := _palette.color("clothes_cool").lerp(_palette.color("sky"), 0.22)
	made.set_shader_parameter("deep", sea)
	made.set_shader_parameter("shallow", sea.lerp(_palette.color("sky"), 0.45))
	made.set_shader_parameter("foam", _palette.color("snow"))
	made.set_shader_parameter("mud", _palette.color("path-dark"))
	made.set_shader_parameter("gravel", _palette.color("stone").lerp(_palette.color("path"), 0.6))


func _image() -> Image:
	var wide := _palette.order.size() * SUFFIXES.size()
	var image := Image.create_empty(wide, ROWS, false, Image.FORMAT_RGBAF)
	for i in _palette.order.size():
		for j in SUFFIXES.size():
			_fill(image, i * SUFFIXES.size() + j, _palette.order[i], SUFFIXES[j])
	return image


func _fill(image: Image, column: int, name: String, suffix: String) -> void:
	var base := _palette.color(name + suffix)
	if name == "stone" and suffix != "-deep":
		# The blue shade turns a true grey lavender, so stone starts a little warm.
		base = base.lerp(_palette.color("wall_shaded"), 0.2)
	var feet: Array = (
		FEET.get(name, [name, 0.0, 1.0, 0.0]) if suffix == "" else [name, 0.0, 1.0, 0.0]
	)
	var foot := _palette.color(feet[0])
	if clay:
		base = CLAY
		foot = CLAY
	base = base.srgb_to_linear()
	# Snow slides off most things sooner than off a shaggy roof.
	base.a = 0.12 if name == "roof" else 0.44
	var brush := Color(3.2, 1.1, 3.2, 0.12)
	if name == "wall_lit":
		brush.a = 0.06
	elif name == "roof":
		# Straw runs down the slope, so the strokes do too.
		brush = Color(1.2, 1.2, 17.0, 0.24)
	elif name.begins_with("clothes") or name.begins_with("skin") or name.begins_with("hair"):
		# Small things, so the strokes are smaller too, and soft.
		brush = Color(8.0, 4.0, 8.0, 0.10)
	image.set_pixel(column, 0, base)
	image.set_pixel(column, 1, foot.srgb_to_linear())
	image.set_pixel(column, 2, brush)
	# Below 0 for glass, which shows the sky by day and the lamp behind it by night.
	var glow := 1.5 if name == "lamplight" else -1.5 if name == "glass" else 0.0
	image.set_pixel(column, 3, Color(feet[1], feet[2], feet[3], glow))
