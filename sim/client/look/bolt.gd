extends Node3D
## His own lightning: one broad, branched bolt out of a small dark cloud, sparks and smoke where it
## hits, and light that throws shadows. It takes itself away.
##   var bolt := Bolt.new(palette, mood, "world and tick")    # the same key gives the same bolt
##   bolt.struck.connect(...)                     # when it hits: thunder, and who's near flinches
##   island.add_child(bolt)
##   bolt.position = spot                         # on the ground
## What it leaves in the grass is a scorch: `mark()` says how it looks after so many minutes.

## It hits right now.
signal struck

const Palette := preload("res://client/look/palette.gd")
const Mood := preload("res://client/look/mood.gd")

const PIECES := 8
const SIDES := 6
## In seconds: how long the cloud gathers before it, and how long everything takes.
const BEFORE := 0.5
const SECONDS := 8.0
## The light comes once, and goes. There's never a second one within so many seconds, whatever he
## does: three flashes a second can harm somebody.
const RISES := 0.05
const STAYS := 0.13
const FADES := 0.42
const APART := 1.5
## How long the bolt itself stands, and how fast it comes down.
const STANDS := 0.34
const GOES := 0.24
const COMES_DOWN := 0.05

## How high up the cloud is, in metres, and how wide the bolt is there and at the ground.
const HIGH := 24.0
const WIDE := Vector2(0.30, 0.13)
const HALO := 3.4
## How far it goes to the side on its way, and from where it comes.
const BENDS := 1.5
const LEANS := 3.5
const BRANCHES := 4
const PUFFS := 12
const SPARKS := 34
const SMOKE := 9
## The light, over the ground, and how far it reaches.
const LIGHT_AT := Vector3(0.9, 5.0, 0.7)
const LIGHT_REACH := 60.0
const LIGHT := 5.0
## How much darker the sun gets while the cloud gathers.
const DARKER := 0.40

## How long one sees the scorch, in game minutes, and how wide it is, from its middle.
const SCORCH_MINUTES := 1440.0
const SCORCH := 1.5
## A camera nearer than this shakes the most, and one farther away than that not at all.
const SHAKES := Vector2(10.0, 48.0)
const SHAKE_SECONDS := 0.5
const SHAKE := 0.11

static var _last_light := -APART

var _palette: Palette
var _mood: Mood
var _luck := RandomNumberGenerator.new()
var _time := 0.0
var _has_struck := false
var _is_lit := true
var _core := MeshInstance3D.new()
var _halo := MeshInstance3D.new()
var _cloud: MultiMeshInstance3D
var _sparks: MultiMeshInstance3D
var _smoke: MultiMeshInstance3D
var _light := OmniLight3D.new()


## Without a mood the sun stays as bright as it is.
func _init(palette: Palette, mood: Mood, key: String) -> void:
	_palette = palette
	_mood = mood
	_luck.seed = hash(key)


func _ready() -> void:
	var pale := _palette.color("snow").lerp(_palette.color("clothes_cool-light"), 0.22)
	var ways := _ways()
	_core.mesh = _tubes(ways, 1.0)
	_core.material_override = _paint("bolt", {"heart": Color.WHITE, "rim": pale})
	_halo.mesh = _tubes(ways, HALO)
	# Violet, and not white: before a bright sky a white one couldn't be seen.
	var violet := _palette.color("clothes_cool").lerp(Color(0.52, 0.42, 0.86), 0.62)
	_halo.material_override = _paint("bolt", {"heart": violet, "rim": violet, "soft": 1.0})
	for part: MeshInstance3D in [_halo, _core]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	(_halo.material_override as ShaderMaterial).render_priority = 1
	(_core.material_override as ShaderMaterial).render_priority = 2

	var dark := _palette.color("rain").darkened(0.52)
	_cloud = _many(_ball(12, 6), PUFFS, _paint("strike_cloud", {"dark": dark, "lit": pale}))
	_cloud.position = ways[0][0][0]
	_cloud.custom_aabb = AABB(Vector3(-12.0, -6.0, -12.0), Vector3(24.0, 12.0, 24.0))
	var hot := {
		"hot": _palette.color("lamplight-light"),
		"cooling": _palette.color("orange"),
		"earth": _palette.color("path").darkened(0.55),
	}
	var bit := BoxMesh.new()
	bit.size = Vector3.ONE
	_sparks = _many(bit, SPARKS, _paint("spark", hot))
	_sparks.custom_aabb = AABB(Vector3(-6.0, -0.5, -6.0), Vector3(12.0, 6.0, 12.0))
	var grey := _palette.color("stone").lerp(_palette.color("wall_shaded"), 0.25)
	_smoke = _many(_ball(12, 6), SMOKE, _paint("strike_smoke", {"smoke_color": grey}))
	_smoke.custom_aabb = AABB(Vector3(-7.0, -1.0, -5.0), Vector3(11.0, 9.0, 10.0))

	_light.position = LIGHT_AT
	_light.light_color = pale
	_light.omni_range = LIGHT_REACH
	_light.omni_attenuation = 0.6
	_light.shadow_enabled = true
	add_child(_light)
	_show()


func _exit_tree() -> void:
	if _mood != null:
		_mood.shade(0.0)


func _process(delta: float) -> void:
	_time += delta
	if not _has_struck and _time >= BEFORE:
		_has_struck = true
		var now := Time.get_ticks_msec() / 1000.0
		_is_lit = may_light(now - _last_light)
		if _is_lit:
			_last_light = now
		struck.emit()
	if _time >= SECONDS:
		queue_free()
		return
	_show()


## Holds one moment of it, for a picture. It hits at BEFORE.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_show()


## Whether it may light up the land, so many seconds after the last one.
static func may_light(seconds: float) -> bool:
	return seconds >= APART


## How bright the light is, so many seconds after it hit: from 0 to 1, up once and down once.
static func light_at(seconds: float) -> float:
	if seconds <= 0.0 or seconds >= STAYS + FADES:
		return 0.0
	if seconds < STAYS:
		return smoothstep(0.0, RISES, seconds)
	return pow(1.0 - (seconds - STAYS) / FADES, 1.8)


## How dark it is while the cloud gathers, from 0 to 1. The bolt ends it.
static func dark_at(seconds: float) -> float:
	if seconds < BEFORE:
		return smoothstep(0.0, BEFORE * 0.8, seconds)
	return 1.0 - smoothstep(BEFORE, BEFORE + 1.2, seconds)


## Where the camera is off its place, in metres to its side and up, so many seconds after the bolt
## hit so many metres away. Leave it out for whoever doesn't want such movements.
static func shake_at(seconds: float, metres: float) -> Vector2:
	if seconds < 0.0 or seconds >= SHAKE_SECONDS:
		return Vector2.ZERO
	var much := SHAKE * (1.0 - smoothstep(SHAKES.x, SHAKES.y, metres))
	much *= pow(1.0 - seconds / SHAKE_SECONDS, 2.0)
	return Vector2(sin(seconds * 61.0) * 0.6, cos(seconds * 47.0)) * much


## What it leaves in the grass, for `materials().scorch()`: x, z, how wide, and how strong it still
## is after so many game minutes, from 1 to 0.
static func mark(at: Vector3, minutes: float) -> Vector4:
	var left := 1.0 - smoothstep(0.35, 1.0, minutes / SCORCH_MINUTES)
	return Vector4(at.x, at.z, SCORCH, left)


func _show() -> void:
	var since := _time - BEFORE
	var light := light_at(since) if _is_lit else 0.0
	var stands := 1.0 - smoothstep(STANDS, STANDS + GOES, since)
	var is_there := since > 0.0 and stands > 0.0
	for part: MeshInstance3D in [_core, _halo]:
		part.visible = is_there
		part.set_instance_shader_parameter("down", clampf(since / COMES_DOWN, 0.0, 1.0))
		part.set_instance_shader_parameter("strong", stands)
	_cloud.visible = _time < BEFORE + 3.0
	_cloud.set_instance_shader_parameter("gathered", smoothstep(0.0, BEFORE, _time))
	_cloud.set_instance_shader_parameter("gone", smoothstep(0.6, 3.0, since))
	_cloud.set_instance_shader_parameter("flash", light)
	for part: MultiMeshInstance3D in [_sparks, _smoke]:
		part.visible = since > 0.0
		part.set_instance_shader_parameter("age", maxf(since, 0.0))
	_light.visible = light > 0.0
	_light.light_energy = LIGHT * light
	if _mood != null:
		_mood.shade(DARKER * dark_at(_time))


## The bolt and its branches, each as points from the top down with how wide it is there in `w`:
## [the points, the widths, how far down it begins and ends].
func _ways() -> Array:
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	var turn := _luck.randf() * TAU
	var top := Vector3(cos(turn), 0.0, sin(turn)) * _luck.randf_range(0.4, 1.0) * LEANS
	for i in PIECES + 1:
		var down := i / float(PIECES)
		var free := sin(down * PI) * BENDS
		var aside := Vector3(_luck.randf_range(-free, free), 0.0, _luck.randf_range(-free, free))
		var up := HIGH * (1.0 - down)
		if i > 0 and i < PIECES:
			up += _luck.randf_range(-0.25, 0.25) * HIGH / PIECES
		points.append(top * (1.0 - down) + aside + Vector3.UP * up)
		widths.append(lerpf(WIDE.x, WIDE.y, down))
	var all := [[points, widths]]
	for i in BRANCHES:
		# Every second bend has one, on the way down, and each goes to another side.
		var from := 1 + i * (PIECES - 2) / BRANCHES
		turn += TAU * 0.38 + _luck.randf_range(-0.4, 0.4)
		var way := Vector3(cos(turn), 0.0, sin(turn))
		var branch := PackedVector3Array([points[from]])
		var thin := PackedFloat32Array([widths[from] * 0.62])
		var bits := 4 - i / 2
		for bit in bits:
			var next := branch[-1] + way * _luck.randf_range(0.7, 1.6)
			next.y -= _luck.randf_range(1.0, 1.9)
			next += way.rotated(Vector3.UP, PI / 2.0) * _luck.randf_range(-0.6, 0.6)
			next.y = maxf(next.y, 1.5)
			branch.append(next)
			thin.append(thin[0] * (1.0 - (bit + 1.0) / bits) + 0.012)
		all.append([branch, thin])
	return all


## A tube along each of the ways. Its rings lie flat, which is right for what goes down.
func _tubes(ways: Array, wider: float) -> ArrayMesh:
	var corners := PackedVector3Array()
	var normals := PackedVector3Array()
	var downs := PackedVector2Array()
	var faces := PackedInt32Array()
	for way: Array in ways:
		var first := corners.size()
		for i: int in way[0].size():
			var middle: Vector3 = way[0][i]
			for side in SIDES:
				var out := Vector3.RIGHT.rotated(Vector3.UP, side * TAU / SIDES)
				corners.append(middle + out * float(way[1][i]) * wider)
				normals.append(out)
				downs.append(Vector2(0.0, 1.0 - middle.y / HIGH))
		for i: int in way[0].size() - 1:
			for side in SIDES:
				var here := first + i * SIDES + side
				var beside := first + i * SIDES + (side + 1) % SIDES
				faces.append_array([here, beside, here + SIDES])
				faces.append_array([beside, beside + SIDES, here + SIDES])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = downs
	arrays[Mesh.ARRAY_INDEX] = faces
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


func _paint(shader: String, values: Dictionary) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://client/look/shaders/%s.gdshader" % shader)
	for key: String in values:
		paint.set_shader_parameter(key, values[key])
	return paint


func _many(mesh: Mesh, count: int, paint: ShaderMaterial) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var all := MultiMeshInstance3D.new()
	all.multimesh = many
	all.material_override = paint
	all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(all)
	return all


## One metre high, so that the shader says how big it is.
func _ball(around: int, rings: int) -> SphereMesh:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = around
	ball.rings = rings
	return ball
