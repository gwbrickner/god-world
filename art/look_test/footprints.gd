class_name Footprints
extends MultiMeshInstance3D
## The prints that people leave in snow, mud and sand, and that fill up again. All of them are
## one draw, and the oldest one goes when there are too many.
##   prints.walked("tom", person.global_position, soft, is_snow)    # every frame, or less often
## `soft` is how deep a foot sinks in there: 1 in snow or mud, 0 on grass and dry ground.

const MOST := 700
## How long a step is, for an adult, how far each foot is from the middle, and how big a print is.
const STEP := 0.27
const APART := 0.055
const SIZE := Vector2(0.095, 0.150)
## How far above the ground it lies.
const LIFTS := 0.012
const LASTS := 90.0
const SHALLOW := 0.15
## Whoever is suddenly this far away didn't walk there.
const JUMP := 3.0

## Gives which way is up on the ground at a place. Without one it's level.
var slope := Callable()
var seconds := 0.0

var _last := {}
var _next := 0
var _made := PackedFloat32Array()
var _paint := ShaderMaterial.new()


func _init() -> void:
	var square := PlaneMesh.new()
	square.size = SIZE
	_paint.shader = load("res://shaders/footprint.gdshader")
	_paint.set_shader_parameter("lasts", LASTS)
	_paint.render_priority = -1
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = square
	multimesh.instance_count = MOST
	_made.resize(MOST)
	_made.fill(-LASTS)
	for i in MOST:
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3.ZERO))
		multimesh.set_instance_custom_data(i, Color(-LASTS * 2.0, 0.0, 0.0))
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 60.0, 400.0))


func _process(delta: float) -> void:
	seconds += delta
	_paint.set_shader_parameter("now", seconds)


## `size` is how big they are next to an adult. In fast time leave it out: nobody could see them.
func walked(id: String, at: Vector3, soft: float, is_snow: bool, size := 1.0) -> void:
	if not _last.has(id) or at.distance_to(_last[id][0]) > JUMP:
		_last[id] = [at, false]
		return
	var way: Vector3 = at - _last[id][0]
	if way.length() < STEP * size:
		return
	var is_left: bool = not _last[id][1]
	_last[id] = [at, is_left]
	if soft < SHALLOW:
		return
	var up: Vector3 = slope.call(at.x, at.z) if slope.is_valid() else Vector3.UP
	var side := way.cross(up).normalized()
	var ahead := up.cross(side)
	var facing := Basis(side, up, -ahead) * Basis.from_scale(Vector3.ONE * size)
	var foot := at + side * APART * size * (-1.0 if is_left else 1.0) + up * LIFTS
	multimesh.set_instance_transform(_next, Transform3D(facing, foot))
	multimesh.set_instance_custom_data(
		_next, Color(seconds, minf(soft, 1.0), 1.0 if is_snow else 0.0)
	)
	_made[_next] = seconds
	_next = (_next + 1) % MOST


## How much rain stands on the ground, from 0 to 1: a print ends where a puddle begins.
func show_puddles(level: float) -> void:
	_paint.set_shader_parameter("puddles", level)


## Forget whoever isn't there anymore.
func forget(id: String) -> void:
	_last.erase(id)


## How many can still be seen.
func count() -> int:
	var all := 0
	for made in _made:
		all += int(seconds - made < LASTS)
	return all
