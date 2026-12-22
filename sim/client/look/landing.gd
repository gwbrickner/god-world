extends Node3D
## How a gift from the god comes down: it sinks out of the air, gives a little when it touches the
## ground, blows some dust away, and glows for a moment. Add it to the gift where that will stand.
##   gift.add_child(Landing.new(palette))
## Afterwards the gift stands exactly where it was put, and this takes itself away.

const Palette := preload("res://client/look/palette.gd")

const Blessed := preload("res://client/look/blessing.gd")
const SECONDS := 2.6
const HIGH := 3.2
## When it touches the ground, and how long it goes on moving after that.
const TOUCHES := 0.8
const SETTLES := 0.55
const DUST := 14
const DUST_SECONDS := 1.3
## How wide the dust starts, and how big the glow is.
const WIDE := 0.62
const GLOW := Vector3(0.9, 0.6, 0.9)

var _palette: Palette
var _gift: Node3D
var _stands: Transform3D
var _dust := MultiMeshInstance3D.new()
var _glow: Node3D
var _time := 0.0


func _init(palette: Palette) -> void:
	_palette = palette


func _ready() -> void:
	_gift = get_parent()
	_stands = _gift.transform
	# The dust and the glow stay on the ground while the gift comes down.
	top_level = true
	global_position = _gift.global_position
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = QuadMesh.new()
	(many.mesh as QuadMesh).size = Vector2.ONE * 2.0
	many.instance_count = DUST
	for i in DUST:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var material := ShaderMaterial.new()
	material.shader = load("res://client/look/shaders/motes.gdshader")
	material.set_shader_parameter("mote_color", _palette.color("path-light"))
	material.set_shader_parameter("dusty", 1.0)
	_dust.multimesh = many
	_dust.material_override = material
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.custom_aabb = AABB(Vector3(-1.5, -0.2, -1.5), Vector3(3.0, 1.2, 3.0))
	_dust.set_instance_shader_parameter("room", Vector3.ONE * WIDE)
	add_child(_dust)
	_glow = Blessed.new(_palette, GLOW)
	add_child(_glow)
	_glow.set_process(false)
	_show()


func _process(delta: float) -> void:
	_time += delta
	if _time >= SECONDS:
		_gift.transform = _stands
		queue_free()
		return
	_show()


## Holds one moment, for a picture.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_show()


func _show() -> void:
	var fall := clampf(_time / TOUCHES, 0.0, 1.0)
	var up := HIGH * (1.0 - fall * fall)
	var after := clampf((_time - TOUCHES) / SETTLES, 0.0, 1.0)
	# It gives, comes back a little too far, and is still.
	var squash := 0.16 * sin(after * TAU) * (1.0 - after) * (1.0 - after) if fall >= 1.0 else 0.0
	var shape := Basis.from_scale(Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5))
	_gift.transform = Transform3D(_stands.basis * shape, _stands.origin + Vector3.UP * up)
	var dusty := clampf((_time - TOUCHES) / DUST_SECONDS, 0.0, 1.0)
	_dust.visible = dusty > 0.0 and dusty < 1.0
	_dust.set_instance_shader_parameter("age", dusty)
	_glow.call("stop_at", clampf(_time / SECONDS, 0.0, 1.0) * float(Blessed.SECONDS))
