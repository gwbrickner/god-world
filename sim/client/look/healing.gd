extends Node3D
## Somebody gets well. Soft light falls on them, and small lights and petals rise around them from
## their feet to over their head. It takes itself away.
##   var healing := Healing.new(palette, 1.1)    # how high they are, in metres
##   person.add_child(healing)

const Palette := preload("res://client/look/palette.gd")
const Ray := preload("res://client/look/ray.gd")

const SECONDS := 4.5
const COUNT := 40
const PETALS := 10
## How far around them it goes, and how wide the light is, as a share of how high they are.
const AROUND := 0.38
const WIDE := 2.0
const COMES := 0.18
const GOES := 0.55

var _palette: Palette
var _high: float
var _rises := MultiMeshInstance3D.new()
var _ray: Ray
var _time := 0.0


func _init(palette: Palette, high := 1.1) -> void:
	_palette = palette
	_high = high


func _ready() -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = QuadMesh.new()
	(many.mesh as QuadMesh).size = Vector2.ONE * 2.0
	many.instance_count = COUNT
	for i in COUNT:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var paint := ShaderMaterial.new()
	paint.shader = load("res://client/look/shaders/healing.gdshader")
	# The green of new leaves in the light, and petals.
	var glow := _palette.color("lamplight-light").lerp(_palette.color("near_hills-light"), 0.45)
	paint.set_shader_parameter("mote_color", glow)
	paint.set_shader_parameter("petal_color", _palette.color("skin_1").lerp(Color.WHITE, 0.35))
	paint.set_shader_parameter("count", float(COUNT))
	paint.set_shader_parameter("petals", float(PETALS))
	_rises.multimesh = many
	_rises.material_override = paint
	_rises.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rises.custom_aabb = AABB(Vector3(-1.0, -0.1, -1.0), Vector3(2.0, _high * 1.7, 2.0))
	_rises.set_instance_shader_parameter("room", Vector2(_high, _high * AROUND))
	add_child(_rises)
	_ray = Ray.new(_palette, _high * WIDE)
	add_child(_ray)
	_show(_time / SECONDS)


func _process(delta: float) -> void:
	_time += delta
	if _time >= SECONDS:
		queue_free()
		return
	_show(_time / SECONDS)


## Holds one moment, for a picture.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_show(seconds / SECONDS)


func _show(age: float) -> void:
	_rises.set_instance_shader_parameter("age", age)
	_ray.strong = smoothstep(0.0, COMES, age) * (1.0 - smoothstep(GOES, 1.0, age))
