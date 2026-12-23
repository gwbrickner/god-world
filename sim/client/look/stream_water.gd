extends Node3D
## Draws the streams: the water in its bed, and reeds and stones along it.
##
##   add_child(water)
##   water.show_streams(streams, height_at)   # again whenever the cells or the ground change
##   water.run()          # a new one: the water comes down from the spring
##   water.recolor()      # the season has changed
##   water.shine(1.0)     # 0 at night and under clouds, like Water.shine()

## Metres a second that the water comes down a new bed.
const Palette := preload("res://client/look/palette.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Streams := preload("res://client/look/streams.gd")

const COMES := 9.0
const EVERYWHERE := 10000.0
## How many points across the strip, and how far it reaches past the water.
const ACROSS := 6
const EARTH := 0.75
## The middle of the pool, so far down the line. Its size is Streams.POOL.
const POOL_AT := 0.6
## Water farther off than this isn't told to the shader.
const FAR := 3.0
## Close to the sea there's only sand.
const REEDS_ABOVE := 0.35
const STONES: Array[String] = ["brook_stones", "brook_stones_02"]
const REEDS: Array[String] = ["reeds", "reeds_02"]

var _palette: Palette
var _models: ModelSet
var _paint := ShaderMaterial.new()
var _strip := MeshInstance3D.new()
var _around: Array[Node] = []
var _runs := EVERYWHERE
var _longest := 0.0


func _init(palette: Palette, models: ModelSet) -> void:
	_palette = palette
	_models = models
	_paint.shader = load("res://client/look/shaders/stream.gdshader")
	_paint.set_shader_parameter("pool", Vector2(POOL_AT, Streams.POOL))
	_strip.material_override = _paint
	_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_strip)
	recolor()
	set_process(false)


func recolor() -> void:
	var sea := _palette.color("clothes_cool").lerp(_palette.color("sky"), 0.22)
	_paint.set_shader_parameter("deep", sea)
	_paint.set_shader_parameter("shallow", sea.lerp(_palette.color("sky"), 0.45))
	_paint.set_shader_parameter("foam", _palette.color("snow"))
	_paint.set_shader_parameter("mud", _palette.color("path-dark"))
	_paint.set_shader_parameter("gravel", _palette.color("stone"))


func shine(glitter: float) -> void:
	_paint.set_shader_parameter("glitter", glitter)


## `height_at` is the ground with the beds in it.
func show_streams(streams: Streams, height_at: Callable) -> void:
	for node in _around:
		node.queue_free()
	_around.clear()
	_longest = 0.0
	_strip.mesh = null
	if streams.lines.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := 0
	var spots := {}
	for line in streams.lines:
		var others: Array[Streams.Line] = []
		for other in streams.lines:
			if other == line.into or other.into == line:
				others.append(other)
		first = _lay(tool, line, others, first)
		_longest = maxf(_longest, line.length())
		_put_around(line, streams, height_at, spots)
	tool.generate_normals()
	_strip.mesh = tool.commit()
	for kind: String in spots:
		_draw_many(kind, spots[kind])


## Lets the water come down from the spring.
func run() -> void:
	_runs = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_runs += delta * COMES
	if _runs > _longest + 2.0:
		_runs = EVERYWHERE
		set_process(false)
	_paint.set_shader_parameter("runs", _runs)


## One strip along the line. It starts a little behind the spring, for the back of the pool. Each
## point knows how far it is from the water of the streams that meet this one, so that where two
## meet it's one water and no bank runs across.
func _lay(
	tool: SurfaceTool, line: Streams.Line, others: Array[Streams.Line], first: int
) -> int:
	var rows := 0
	for i in range(-3, line.points.size()):
		var at := line.points[maxi(i, 0)]
		var way := line.way(maxi(i, 0))
		if i < 0:
			at += Vector3(way.x, 0.0, way.y) * i * Streams.STEP
		var half := line.half[maxi(i, 0)]
		var runs := half if i * Streams.STEP > Streams.POOL_ENDS else Streams.NARROW
		var wide := maxf(half, Streams.POOL if i * Streams.STEP < Streams.POOL_ENDS else 0.0)
		var beside := way.orthogonal()
		for k in ACROSS + 1:
			var off := (k * 2.0 / ACROSS - 1.0) * (wide + EARTH)
			var spot := at + Vector3(beside.x, 0.0, beside.y) * off
			var other := FAR
			for one in others:
				other = minf(other, one.off(Vector2(spot.x, spot.z)))
			tool.set_uv(Vector2(off, i * Streams.STEP))
			tool.set_uv2(Vector2(runs, line.falls(maxi(i, 0))))
			tool.set_color(Color((maxf(other, -1.0) + 1.0) / 4.0, 1.0 if line.into else 0.0, 0.0))
			tool.add_vertex(spot)
		rows += 1
	for row in rows - 1:
		for k in ACROSS:
			var i := first + row * (ACROSS + 1) + k
			for corner: int in [0, 1, ACROSS + 1, 1, ACROSS + 2, ACROSS + 1]:
				tool.add_index(i + corner)
	return first + rows * (ACROSS + 1)


func _put_around(line: Streams.Line, streams: Streams, height_at: Callable, spots: Dictionary) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector2i(roundi(line.points[0].x), roundi(line.points[0].z)))
	# A ring of stones round the spring, open where the water leaves.
	var spring := line.points[0]
	var out := line.way(0)
	for i in 8:
		var way := out.rotated(TAU * (i + 1.0) / 9.0 + random.randf_range(-0.1, 0.1))
		var middle := Vector2(spring.x, spring.z) + out * POOL_AT
		var at := middle + way * random.randf_range(1.0, 1.15)
		_put(spots, STONES[i % 2], at, height_at, random, 1.3, 1.9)
	var side := 1.0
	var reeds_at := random.randf_range(4.0, 7.0)
	for i in range(4, line.points.size()):
		var at := Vector2(line.points[i].x, line.points[i].z)
		var beside := line.way(i).orthogonal()
		var along := i * Streams.STEP
		for n in 2 if random.randf() < 0.35 else 1:
			var off := line.half[i] + random.randf_range(-0.10, 0.45)
			var turn := 1.0 if random.randf() < 0.5 else -1.0
			_put(spots, STONES[i % 2], at + beside * turn * off, height_at, random, 0.55, 1.6)
		if along < reeds_at or line.points[i].y < REEDS_ABOVE:
			continue
		# A group of reeds, then a while nothing, then one on the other side.
		for n in random.randi_range(4, 8):
			var off := line.half[i] + random.randf_range(0.02, 0.50)
			var spot := at + beside * side * off + line.way(i) * random.randfn(0.0, 0.55)
			if streams.off(spot) > -0.35:
				_put(spots, REEDS[int(random.randf() < 0.4)], spot, height_at, random, 0.75, 1.15)
		side = -side
		reeds_at = along + random.randf_range(4.0, 9.0)


func _put(
	spots: Dictionary,
	kind: String,
	at: Vector2,
	height_at: Callable,
	random: RandomNumberGenerator,
	least: float,
	most: float
) -> void:
	var turned := Basis(Vector3.UP, random.randf() * TAU).scaled(
		Vector3.ONE * random.randf_range(least, most)
	)
	var place := Transform3D(turned, Vector3(at.x, height_at.call(at.x, at.y), at.y))
	spots.get_or_add(kind, []).append(place)


func _draw_many(kind: String, places: Array) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _models.shared_mesh(kind)
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = many
	drawn.set_instance_shader_parameter("sways", ModelSet.sway(kind))
	if kind not in REEDS:
		drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drawn)
	_around.append(drawn)
