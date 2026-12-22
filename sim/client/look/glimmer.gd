extends MultiMeshInstance3D
## What stays on a field or a building site while it's blessed, after the light of the blessing
## itself has gone: a few small lights now and then.
##   var glimmer := Glimmer.new(palette, Vector3(6.0, 0.8, 5.0))   # as big as what's blessed
##   field.add_child(glimmer)
##   glimmer.end()        # when the blessing is over: it fades and takes itself away

## Lights for each square metre, and the fewest and most of them.
const Palette := preload("res://client/look/palette.gd")

const THICK := 0.32
const FEWEST := 5
const MOST := 14
const FADES := 3.0
const SEEN := 60.0

static var _paint: ShaderMaterial

var _here := 0.0
var _goal := 1.0


func _init(palette: Palette, room: Vector3) -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = QuadMesh.new()
	(multimesh.mesh as QuadMesh).size = Vector2.ONE * 2.0
	multimesh.instance_count = clampi(roundi(room.x * room.z * THICK), FEWEST, MOST)
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load("res://client/look/shaders/glimmer.gdshader")
	_paint.set_shader_parameter("mote_color", palette.color("lamplight-light"))
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-room.x, 0.0, -room.z) / 2.0, room + Vector3.UP * 0.6)
	visibility_range_end = SEEN
	set_instance_shader_parameter("room", room)
	set_instance_shader_parameter("here", 0.0)


func _process(delta: float) -> void:
	_here = move_toward(_here, _goal, delta / FADES)
	set_instance_shader_parameter("here", _here)
	if _here == _goal:
		set_process(false)
		if _goal == 0.0:
			queue_free()


func end() -> void:
	_goal = 0.0
	set_process(true)
