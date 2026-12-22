class_name Paints
extends RefCounted
## One painted material for each palette colour, shared by everything that uses it. When
## the season turns, recolouring these recolours the whole scene.

## The colour a paint turns to at its foot, and the heights where it starts and ends.
const FEET := {
	"wall_lit": ["wall_shaded", 0.0, 1.2],
	"timber": ["dark_wood", 0.0, 2.2],
	"roof": ["roof_edge", 1.4, 3.4],
	"grass": ["leaves", 0.0, 0.13],
}
const CLAY := Color(0.72, 0.71, 0.70)

var clay := false

var _palette: Palette
var _made := {}


func _init(palette: Palette) -> void:
	_palette = palette


func paint(key: String) -> ShaderMaterial:
	if not _made.has(key):
		_made[key] = _make(key)
		_color(key)
	return _made[key]


func recolor() -> void:
	for key: String in _made:
		_color(key)


func _color(key: String) -> void:
	var base := _palette.color(key)
	if key.begins_with("stone") and not key.ends_with("deep"):
		# The blue shade turns a true grey lavender, so stone starts a little warm.
		base = base.lerp(_palette.color("wall_shaded"), 0.2)
	var foot := _palette.color(FEET[key][0]) if FEET.has(key) else base
	var material: ShaderMaterial = _made[key]
	material.set_shader_parameter("base_color", CLAY if clay else base)
	material.set_shader_parameter("foot_color", CLAY if clay else foot)


func _make(key: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	var leaf := key.begins_with("second_leaf")
	material.shader = load(
		"res://shaders/leaf.gdshader" if leaf else "res://shaders/painted.gdshader"
	)
	var foot: Array = FEET.get(key, [key, 0.0, 1.0])
	material.set_shader_parameter("foot_y", foot[1])
	material.set_shader_parameter("top_y", foot[2])
	if key == "wall_lit":
		material.set_shader_parameter("foot_strength", 0.2)
		material.set_shader_parameter("stroke_strength", 0.06)
	elif key.begins_with("roof"):
		# Straw runs down the slope, so the strokes do too.
		material.set_shader_parameter("stroke_scale", Vector3(1.2, 1.2, 17.0))
		material.set_shader_parameter("stroke_strength", 0.24)
		material.set_shader_parameter("snow_line", 0.12)
	elif key == "grass":
		material.set_shader_parameter("foot_strength", 0.75)
	elif key == "lamplight":
		material.set_shader_parameter("lamp", 1.5)
	elif key.begins_with("clothes") or key.begins_with("skin") or key.begins_with("hair"):
		# Small things, so the strokes are smaller too, and soft.
		material.set_shader_parameter("stroke_scale", Vector3(8.0, 4.0, 8.0))
		material.set_shader_parameter("stroke_strength", 0.10)
	return material
