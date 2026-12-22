extends MultiMeshInstance3D
## Footprints in snow, wet sand and mud (#445). They fade, and the oldest make room for new ones,
## so there are never more than so many.

const Hills := preload("res://client/hills.gd")
const Materials := preload("res://client/look/materials.gd")
const Worn := preload("res://client/worn.gd")

const EFFECT := "footprints"
const MOST := 700
const LASTS := 90.0
## Metres from one step to the next, and between the feet.
const STEP := 0.36
const APART := 0.085
const SIZE := Vector2(0.16, 0.30)
const ABOVE := 0.025
## Farther from the camera nobody sees them.
const REACH := 45.0
## Whoever goes farther than this in one frame was put there, or it's fast speed.
const JUMP := 3.0
const SNOW_FROM := 0.5
const MUD_FROM := 0.3
const WORN_FROM := 0.35
const SAND := 0.40

var _hills: Hills
var _worn: Worn
var _paint := ShaderMaterial.new()
var _strength := 1.0
var _now := 0.0
var _next := 0
var _last := {}  # villager id -> where their last print is
var _is_left := {}  # villager id -> which foot is next


func _init(hills: Hills, worn: Worn) -> void:
	_hills = hills
	_worn = worn
	_paint.shader = load("res://client/look/shaders/footprint.gdshader")
	_paint.set_shader_parameter("lasts", LASTS)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	var foot := PlaneMesh.new()
	foot.size = SIZE
	multimesh.mesh = foot
	multimesh.instance_count = MOST
	for i in MOST:
		multimesh.set_instance_custom_data(i, Color(-LASTS, 0.0, 0.0))
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)


func use_materials(materials: Materials) -> void:
	_strength = materials.strength(EFFECT)


## `people` is where everybody is, by villager id.
func go(delta: float, snow: float, puddles: float, camera: Vector3, people: Dictionary) -> void:
	_now += delta
	_paint.set_shader_parameter("now", _now)
	for id: String in _last.keys():
		if id not in people:
			_last.erase(id)
	if _strength <= 0.0:
		return
	for id: String in people:
		var at: Vector3 = people[id]
		var before: Vector3 = _last.get(id, at)
		var way := Vector2(at.x - before.x, at.z - before.z)
		if id in _last and way.length() < STEP:
			continue
		_last[id] = at
		if way.length() > JUMP or way.length() < STEP or at.distance_to(camera) > REACH:
			continue
		if _shows(Vector2(at.x, at.z), at.y, snow, puddles):
			_print(at, way.normalized(), _is_left.get(id, false))
			_is_left[id] = not _is_left.get(id, false)


## How many can still be seen, for tests.
func count() -> int:
	return mini(_next, MOST)


func _shows(at: Vector2, height: float, snow: float, puddles: float) -> bool:
	var ground := _hills.height_at(at.x, at.y)
	if height > ground + 0.05:
		return false  # on a floor
	if snow > SNOW_FROM or not _hills.is_flat() and ground < Hills.SEA_LEVEL + SAND:
		return true
	return puddles > MUD_FROM and _worn.at(at) > WORN_FROM


func _print(at: Vector3, way: Vector2, is_left: bool) -> void:
	var side := Vector3(-way.y, 0.0, way.x) * (APART if is_left else -APART)
	var spot := at + side
	spot.y = _hills.height_at(spot.x, spot.z) + ABOVE
	# It lies along the slope.
	var ahead := Vector3(way.x, 0.0, way.y)
	var rise := _hills.height_at(spot.x + way.x * 0.2, spot.z + way.y * 0.2) + ABOVE - spot.y
	var along := (ahead * 0.2 + Vector3.UP * rise).normalized()
	var across := Vector3.UP.cross(along).normalized()
	var turned := Basis(across, along.cross(across), along)
	var i := _next % maxi(roundi(MOST * minf(_strength, 1.0)), 1)
	multimesh.set_instance_transform(i, Transform3D(turned, spot))
	multimesh.set_instance_custom_data(i, Color(_now, minf(_strength, 1.0), 0.0))
	_next += 1
