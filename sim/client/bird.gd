extends MeshInstance3D
## A small bird that sits on the ground, hops, and flies to somewhere else in a bow.

const SPEED := 7.0
const HOP_EVERY := 1.7
const HOP := 0.14
## A little bigger than life, like the heads of the people.
const SIZE := 1.2

static var _shape: ArrayMesh

var is_flying := false

var _from := Vector3.ZERO
var _over := Vector3.ZERO  # what its way bends toward
var _to := Vector3.ZERO
var _seconds := 0.0
var _takes := 1.0
var _waits := 0.0  # before it takes off
var _hops_in := 0.0
var _random := RandomNumberGenerator.new()


func _init(own: int, paint: ShaderMaterial) -> void:
	if _shape == null:
		_shape = _make()
	mesh = _shape
	material_override = paint
	scale = Vector3.ONE * SIZE
	_random.seed = own
	set_instance_shader_parameter("own", _random.randf())
	set_instance_shader_parameter("flying", 0.0)
	visibility_range_end = 90.0
	custom_aabb = AABB(Vector3.ONE * -0.3, Vector3.ONE * 0.6)  # wings reach out of the mesh


## Takes off after `waits` seconds, so that a flock doesn't move like one thing.
func fly(to: Vector3, waits: float) -> void:
	_from = position
	_to = to
	var way := _to - _from
	var side := Vector3(-way.z, 0.0, way.x) * _random.randf_range(-0.3, 0.3)
	_over = (_from + _to) / 2.0 + side + Vector3.UP * clampf(way.length() * 0.45, 2.0, 9.0)
	_takes = maxf(way.length() * 1.2 / SPEED, 0.8)
	_seconds = 0.0
	_waits = waits
	is_flying = true


func go(delta: float, height_at: Callable) -> void:
	if not is_flying:
		_sit(delta, height_at)
		return
	_waits -= delta
	if _waits > 0.0:
		return
	_seconds += delta
	var share := minf(_seconds / _takes, 1.0)
	var eased := lerpf(share, smoothstep(0.0, 1.0, share), 0.6)
	var before := position
	position = _from.lerp(_over, eased).lerp(_over.lerp(_to, eased), eased)
	set_instance_shader_parameter("flying", smoothstep(0.0, 0.06, minf(share, 1.0 - share)))
	var way := position - before
	if way.length_squared() > 1e-8:
		rotation = Vector3(clampf(way.normalized().y, -0.7, 0.7), atan2(-way.x, -way.z), 0.0)
	if share == 1.0:
		is_flying = false
		rotation.x = 0.0
		_hops_in = _random.randf() * HOP_EVERY


## A hop now and then, each time another way.
func _sit(delta: float, height_at: Callable) -> void:
	_hops_in -= delta
	if _hops_in > 0.0:
		return
	_hops_in = HOP_EVERY * _random.randf_range(0.4, 1.8)
	rotation.y += _random.randf_range(-1.1, 1.1)
	position += Vector3(-sin(rotation.y), 0.0, -cos(rotation.y)) * HOP
	position.y = height_at.call(position.x, position.z)


## It looks toward -z. The vertex colour is 1 on the belly.
static func _make() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rings of the body from the beak to the tail: z, height, and how thick it is.
	var rings := [
		[-0.135, 0.105, 0.0],
		[-0.10, 0.11, 0.028],
		[-0.05, 0.09, 0.040],
		[0.02, 0.07, 0.045],
		[0.08, 0.072, 0.022],
		[0.17, 0.085, 0.012]
	]
	for n in rings.size() - 1:
		for i in 6:
			var corners := [[n, i], [n + 1, i], [n, i + 1], [n, i + 1], [n + 1, i], [n + 1, i + 1]]
			for corner: Array in corners:
				var ring: Array = rings[corner[0]]
				var around := Vector2.from_angle(TAU * corner[1] / 6.0) * float(ring[2])
				tool.set_uv(Vector2.ZERO)
				tool.set_color(Color(float(around.y < -0.002), 0.0, 0.0))
				tool.set_normal(Vector3(around.x, around.y, 0.0).normalized())
				tool.add_vertex(Vector3(around.x, float(ring[1]) + around.y, ring[0]))
	for side: float in [-1.0, 1.0]:
		var wing := [
			Vector3(0.02, 0.10, -0.05),
			Vector3(0.02, 0.10, 0.05),
			Vector3(0.12, 0.10, -0.06),
			Vector3(0.12, 0.10, 0.045),
			Vector3(0.23, 0.10, 0.01)
		]
		for corner: int in [0, 1, 2, 2, 1, 3, 2, 3, 4]:
			var at: Vector3 = wing[corner] * Vector3(side, 1.0, 1.0)
			tool.set_uv(Vector2(absf(at.x) / 0.23, 0.0))
			tool.set_color(Color.BLACK)
			tool.set_normal(Vector3.UP)
			tool.add_vertex(at)
	return tool.commit()
