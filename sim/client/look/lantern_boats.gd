extends Node3D
## The evening after a funeral: everybody who was there sets a paper boat with a lantern on the
## water. The boats drift out with the tide, and go out one by one near the horizon.
##   var spots := LanternBoats.along_the_shore(middle, out, 12, height_at, sea_level)
##   # Person i kneels at spots[i][0], looks along `out`, and puts the boat at spots[i][1].
##   var boats := LanternBoats.new(models, palette, spots, out, colours, "world and funeral")
##   sea.add_child(boats)
##   boats.go(minutes)      # game minutes since the first boat, every frame, with the fractions
##   if LanternBoats.is_over(minutes): boats.queue_free()
## Where a boat is and whether it's lit comes from the minutes alone. So it's the same in fast
## speed, on every device, and after the app was closed in between.

## Game minutes from one boat to the next.
const Palette := preload("res://client/look/palette.gd")
const ModelSet := preload("res://client/look/model_set.gd")

const EVERY := 0.6
## How far they get in a game minute, in metres, and how many minutes they take to get going.
const SPEED := 0.95
const EASE := 6.0
## Each has its own pace, slower or faster by this share, or they'd stay in line like beads.
const UNEVEN := 0.22
## Each goes out somewhere between these minutes after it was set down, and takes so long.
const GOES_OUT := Vector2(58.0, 96.0)
const FADES := 2.5
## They come apart a little on their way: so much of the first room, for each metre.
const SPREADS := 0.012
## Room for each person along the shore, and how deep the water is where a boat is put.
const ROOM := 0.85
const DEPTH := 0.06
const REACH := 14.0
const KNEELS := 0.45
const MOST := 40
## The lanterns' light on the people at the shore: a few lights for all of them together.
const LIGHTS := 3
const LIGHT := 2.2
const LIGHT_REACH := 6.0

var minutes := -1.0

var _starts: Array[Vector3] = []
var _way: Vector2
var _middle := 0.0  # of the starts, across the way
var _ends: Array[float] = []
var _phases: Array[float] = []
var _paces: Array[float] = []
var _boats: Array[Node3D] = []
var _lamps := []  # the glowing meshes of each boat
var _glow := MultiMeshInstance3D.new()
var _lights: Array[OmniLight3D] = []
var _seconds := 0.0


## `spots` is what along_the_shore() gave, `out` the way to the open sea, and `colours` one of
## `red`, `yellow`, `blue` and `green` for each boat.
func _init(
	models: ModelSet, palette: Palette, spots: Array, out: Vector2, colours: Array, key: String
) -> void:
	_way = out.normalized()
	var random := RandomNumberGenerator.new()
	random.seed = hash(key)
	for i in mini(spots.size(), MOST):
		_starts.append(spots[i][1])
		_middle += _across(spots[i][1])
		_ends.append(random.randf_range(GOES_OUT.x, GOES_OUT.y))
		_phases.append(random.randf() * TAU)
		_paces.append(SPEED * random.randf_range(1.0 - UNEVEN, 1.0 + UNEVEN))
		var boat := models.place(self, "lantern_boat", spots[i][1])
		_leave_only(boat, ["boat", "light", colours[i % colours.size()]])
		boat.visible = false
		_boats.append(boat)
		_lamps.append(
			ModelSet.meshes(boat).filter(func(m: Node) -> bool: return m.name.begins_with("light"))
		)
	_middle /= maxf(_starts.size(), 1.0)
	_make_glow(palette)
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = palette.color("lamplight").lerp(palette.color("orange"), 0.35)
		light.omni_range = LIGHT_REACH
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lights.append(light)


## Whether the last boat has gone out.
static func is_over(since: float) -> bool:
	return since > MOST * EVERY + GOES_OUT.y + FADES


## Where people kneel in a row at the edge of the water, and where each puts a boat: an array of
## [stand, boat]. `middle` is near the shore, `out` the way to the open sea. `height_at` gives
## the ground's height at x and z. Where there's no water there's no spot.
static func along_the_shore(
	middle: Vector2, out: Vector2, count: int, height_at: Callable, sea: float
) -> Array:
	var way := out.normalized()
	var side := way.orthogonal()
	var spots := []
	for i in mini(count, MOST):
		# From the middle to both sides, so a small group is close together.
		var along := ceilf(i / 2.0) * (1.0 if i % 2 else -1.0) * ROOM
		var from := middle + side * along
		var far := -REACH
		while far < REACH and _height(height_at, from + way * far) > sea - DEPTH:
			far += 0.05
		if far >= REACH:
			continue
		var boat := from + way * far
		var stand := boat - way * KNEELS
		spots.append(
			[
				Vector3(stand.x, maxf(_height(height_at, stand), sea - 0.04), stand.y),
				Vector3(boat.x, sea, boat.y)
			]
		)
	return spots


static func _height(height_at: Callable, at: Vector2) -> float:
	return height_at.call(at.x, at.y)


## Where a boat is after so many minutes, without the waves.
func place_of(boat: int, since: float) -> Vector3:
	var own := maxf(since - boat * EVERY, 0.0)
	var far := _paces[boat] * (own - EASE * (1.0 - exp(-own / EASE)))
	var start := _starts[boat]
	var room := (_across(start) - _middle) * far * SPREADS
	# The current bends the same way for all that come by, so they never meet.
	var bend := 1.6 * sin(far * 0.055) * smoothstep(0.0, 14.0, far)
	var side := _way.orthogonal() * (room + bend)
	return start + Vector3(_way.x * far + side.x, 0.0, _way.y * far + side.y)


## How bright a boat's lantern is, from 0 to 1. Nobody has set it down before its time.
func light_of(boat: int, since: float) -> float:
	var own := since - boat * EVERY
	return 0.0 if own < 0.0 else 1.0 - smoothstep(_ends[boat], _ends[boat] + FADES, own)


func go(since: float) -> void:
	minutes = since
	var near := PackedVector3Array()
	near.resize(LIGHTS)
	var close := PackedFloat32Array()
	close.resize(LIGHTS)
	for i in _boats.size():
		var bright := light_of(i, since)
		var boat := _boats[i]
		boat.visible = bright > 0.0
		var at := place_of(i, since)
		var wave := _seconds * 1.1 + _phases[i]
		if boat.visible:
			boat.position = at + Vector3.UP * (0.012 * sin(wave) + 0.006 * sin(wave * 1.7))
			var turn := atan2(-_way.y, _way.x) + 0.35 * sin(_seconds * 0.13 + _phases[i] * 3.0)
			boat.rotation = Vector3(0.05 * sin(wave * 0.9), turn, 0.06 * sin(wave * 0.7 + 1.0))
			for lamp: GeometryInstance3D in _lamps[i]:
				lamp.set_instance_shader_parameter("lit", bright)
			var here := bright * (1.0 - smoothstep(1.0, 9.0, at.distance_to(_starts[i])))
			var third := _third_of(i)
			near[third] += at * here
			close[third] += here
		_glow.multimesh.set_instance_transform(
			i, Transform3D(Basis.IDENTITY, boat.position + Vector3.UP * 0.11)
		)
		_glow.multimesh.set_instance_custom_data(i, Color(bright, _phases[i] / TAU, 0.0, 0.0))
	for i in LIGHTS:
		_lights[i].visible = close[i] > 0.01
		if _lights[i].visible:
			_lights[i].position = near[i] / close[i] + Vector3.UP * 0.5
			_lights[i].light_energy = LIGHT * minf(close[i] / 2.0, 1.0)


func _process(delta: float) -> void:
	_seconds += delta
	go(minutes)


static func _leave_only(boat: Node3D, parts: Array) -> void:
	for mesh: MeshInstance3D in ModelSet.meshes(boat):
		if String(mesh.name).left(-5) not in parts:
			mesh.free()


## Which of the lights a boat belongs to, from one end of the row to the other.
func _third_of(boat: int) -> int:
	var row := maxf(_starts.size() * ROOM, 0.01)
	return clampi(int(((_across(_starts[boat]) - _middle) / row + 0.5) * LIGHTS), 0, LIGHTS - 1)


func _across(at: Vector3) -> float:
	return _way.orthogonal().dot(Vector2(at.x, at.z))


## A glow and a streak for each lantern, all of them drawn in one go.
func _make_glow(palette: Palette) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for kind: float in [0.0, 1.0]:
		for corner: Vector2 in [
			Vector2(-1, -1),
			Vector2(1, -1),
			Vector2(1, 1),
			Vector2(-1, -1),
			Vector2(1, 1),
			Vector2(-1, 1)
		]:
			tool.set_uv(Vector2(corner.x, -corner.y) * 0.5 + Vector2.ONE * 0.5)
			tool.set_uv2(Vector2(kind, 0.0))
			tool.add_vertex(Vector3(corner.x, corner.y, 0.0))
	var paint := ShaderMaterial.new()
	paint.shader = load("res://client/look/shaders/afloat.gdshader")
	paint.set_shader_parameter("glow_color", palette.color("lamplight"))
	paint.set_shader_parameter("level", _starts[0].y if _starts else 0.0)
	paint.render_priority = 1  # over the sea, which is see-through too
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = tool.commit()
	many.instance_count = _boats.size()
	_glow.multimesh = many
	_glow.material_override = paint
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.custom_aabb = AABB(Vector3.ONE * -200.0, Vector3.ONE * 400.0)
	add_child(_glow)
