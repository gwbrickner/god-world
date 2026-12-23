extends Node3D
## A small island with two streams that meet, and low land that floods.
##   godot --path art/look_test res://inland.tscn   # F flood, B new stream, N next hour, W winter
## Without a window it checks that streams run down to the sea in their own cells, that their beds
## hold the water, and that a flood rises and goes again.

const RADIUS := 26.0
const SEA_LEVEL := -0.6
const CELL := 2.0
const HOURS := ["noon", "dusk", "night"]
## The cells of the streams, as the sim sends them: in no order.
const STREAMS: Array[Vector2] = [
	Vector2(23, 11),
	Vector2(-5, -5),
	Vector2(-3, -5),
	Vector2(-1, -3),
	Vector2(1, -1),
	Vector2(3, -1),
	Vector2(5, 1),
	Vector2(7, 3),
	Vector2(9, 5),
	Vector2(11, 5),
	Vector2(13, 7),
	Vector2(15, 7),
	Vector2(17, 9),
	Vector2(19, 9),
	Vector2(21, 11),
	Vector2(9, -9),
	Vector2(9, -7),
	Vector2(9, -5),
	Vector2(11, -3),
	Vector2(11, -1),
	Vector2(11, 1),
	Vector2(11, 3)
]
const FLOODS_BELOW := 0.9
## Minutes of the game for each real second, to look at a flood.
const PACE := 40.0
## The streams run at most this far from the middle of a cell.
const STAYS_WITHIN := 1.5

const WALK_AROUND := Vector2(-1, 3)
const WALK := 7.0
const WALKS := 0.6
## Nobody has trodden a path here.
const NOWHERE := Vector2(9000, 9000)

var _palette := Palette.new("summer")
var _models := ModelSet.new(Paints.new(_palette))
var _people := People.new(_models, _palette)
var _mood := Mood.new()
var _sea := Water.new(_palette)
var _streams := Streams.new(STREAMS, CELL, _natural, RADIUS)
var _stream_water := StreamWater.new(_palette, _models)
var _flood := FloodWater.new(_palette, _models)
var _ground := ShaderMaterial.new()
var _season := "summer"
var _hour := 0
var _is_flooded := true
var _time := 0.0
var _walker: Node3D
var _keys := {}


func _ready() -> void:
	add_child(_mood)
	_mood.changed.connect(_on_mood_changed)
	_ground.shader = load("res://shaders/ground.gdshader")
	var path := PackedVector2Array()
	path.resize(24)
	path.fill(NOWHERE)
	_ground.set_shader_parameter("path_points", path)
	_ground.set_shader_parameter("house_half", -NOWHERE)
	var land := MeshInstance3D.new()
	land.mesh = _land()
	land.material_override = _ground
	add_child(land)
	var sea := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * 900.0
	sea.mesh = disc
	sea.position.y = SEA_LEVEL
	sea.material_override = _sea.sea()
	add_child(sea)
	add_child(_stream_water)
	_stream_water.show_streams(_streams, _height)
	add_child(_flood)
	_flood.show_flood(_low_cells(), CELL, _height, true)
	for i in 180:
		var at := Vector2.from_angle(i * 2.4) * sqrt(i + 1.0) * 1.75
		if _streams.off(at) > 0.6:
			var kind: String = ["grass", "daisy", "grass", "bush", "poppy", "grass"][i % 6]
			_models.place(self, kind, Vector3(at.x, _height(at.x, at.y), at.y), i * 50.0)
	var random := RandomNumberGenerator.new()
	random.seed = 4
	var who := _people.someone(random)
	who["body"] = "adult"
	_walker = _people.place(self, who, Vector3.ZERO)
	_people.moves.play(_walker, "walk", "adult")
	var camera := Camera3D.new()
	camera.fov = 42.0
	add_child(camera)
	camera.look_at_from_position(Vector3(1, 13, 25), Vector3(2, 0, 1))
	_change()
	if DisplayServer.get_name() == "headless":
		_check_streams()
		_check_odd_streams()
		_check_flood()
		print("inland: ready")


func _process(delta: float) -> void:
	_flood.pass_time(PACE * delta, delta)
	_time += delta
	_walk()
	if _was_pressed(KEY_F):
		_is_flooded = not _is_flooded
		var cells: Array[Vector2] = []
		_flood.show_flood(_low_cells() if _is_flooded else cells, CELL, _height)
	if _was_pressed(KEY_B):
		_stream_water.run()
	if _was_pressed(KEY_N):
		_hour = (_hour + 1) % HOURS.size()
		_change()
	if _was_pressed(KEY_W):
		_season = "winter" if _season == "summer" else "summer"
		_change()


## Round and round, through the flood and over the stream.
func _walk() -> void:
	var angle := _time * WALKS / WALK
	var at := WALK_AROUND + Vector2(sin(angle), cos(angle)) * WALK
	_walker.position = Vector3(at.x, _height(at.x, at.y), at.y)
	_walker.rotation.y = angle + PI / 2.0


func _change() -> void:
	_mood.change(_season, "clear", HOURS[_hour])
	var bright := float(HOURS[_hour] != "night")
	_sea.shine(Vector3(0.6, 0.5, -0.6), bright)
	_stream_water.shine(bright)


func _was_pressed(key: Key) -> bool:
	var is_down := Input.is_physical_key_pressed(key)
	var is_new: bool = is_down and not _keys.get(key, false)
	_keys[key] = is_down
	return is_new


func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_models._paints.recolor()
	_sea.recolor()
	_stream_water.recolor()
	_flood.recolor()
	for paint: String in ["grass", "near_hills", "far_hills"]:
		_ground.set_shader_parameter(paint, _palette.color(paint))
	_ground.set_shader_parameter("meadow", _palette.color("near_hills"))
	_ground.set_shader_parameter("path_color", _palette.color("path"))


## The land without the beds: high in the north, with a hollow in the south.
func _natural(x: float, z: float) -> float:
	var at := Vector2(x, z)
	var hollow := 1.3 * (1.0 - smoothstep(3.0, 9.0, at.distance_to(Vector2(-8, 9))))
	var up := 1.9 - z * 0.045 + sin(x * 0.35) * 0.18 - hollow
	var inland := smoothstep(RADIUS + 1.0, RADIUS - 7.0, at.length())
	return lerpf(0.2, up, inland) - maxf(at.length() - RADIUS, 0.0) * 0.2


func _height(x: float, z: float) -> float:
	return _streams.dug(Vector2(x, z), _natural(x, z))


func _low_cells() -> Array[Vector2]:
	var found: Array[Vector2] = []
	for z in range(-25, 26, 2):
		for x in range(-25, 26, 2):
			var at := Vector2(x, z)
			if at.length() < RADIUS and at not in STREAMS and _natural(x, z) < FLOODS_BELOW:
				found.append(at)
	return found


## A point for every metre, as in the game.
func _land() -> Mesh:
	var half := 45
	var side := half * 2 + 1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(-half, half + 1):
		for x in range(-half, half + 1):
			tool.add_vertex(Vector3(x, _height(x, z), z))
	for z in side - 1:
		for x in side - 1:
			var i := z * side + x
			for corner: int in [0, 1, side, 1, side + 1, side]:
				tool.add_index(i + corner)
	tool.generate_normals()
	return tool.commit()


func _check_streams() -> void:
	if _streams.lines.size() != 2 or _streams.lines[1].into != _streams.lines[0]:
		push_error("there have to be two streams, one running into the other")
		return
	if not _streams.lines[0].ends_in_sea or _streams.lines[1].ends_in_sea:
		push_error("only the longer stream runs into the sea")
	for line in _streams.lines:
		for i in line.points.size():
			var at := Vector2(line.points[i].x, line.points[i].z)
			if i > 0 and not line.into and line.points[i].y > line.points[i - 1].y:
				push_error("a stream runs uphill at %s" % at)
			if at.length() > RADIUS:
				continue
			var closest := INF
			for cell in STREAMS:
				closest = minf(closest, cell.distance_to(at))
			if closest > STAYS_WITHIN:
				push_error("a stream leaves its cells at %s, by %.2f m" % [at, closest])
			if _height(at.x, at.y) > line.points[i].y - 0.1:
				push_error("the bed of a stream isn't below its water at %s" % at)
			if _streams.off(at) > 0.0:
				push_error("the middle of a stream isn't in the water at %s" % at)
	var end := _streams.lines[1].points[-1]
	if _streams.lines[0].off(Vector2(end.x, end.z)) > 0.0:
		push_error("the side stream doesn't reach the other one")
	var dry := Vector2(-14, 2)
	if _streams.off(dry) < 0.6 or _height(dry.x, dry.y) != _natural(dry.x, dry.y):
		push_error("a stream changes the land far away from it")


## Nothing the god can carve, or a hill can leave of it, may break the lines.
func _check_odd_streams() -> void:
	var cases := {
		"none": [],
		"one cell": [Vector2(1, 1)],
		"one cell by the sea": [Vector2(25, 1)],
		"a block": [Vector2(1, 1), Vector2(3, 1), Vector2(1, 3), Vector2(3, 3), Vector2(5, 5)],
		"along the shore": [Vector2(21, 9), Vector2(23, 11), Vector2(21, 13), Vector2(19, 15)],
		"cut in two": [Vector2(1, 1), Vector2(3, 1), Vector2(9, 1), Vector2(11, 1)],
	}
	for name: String in cases:
		var cells: Array[Vector2] = []
		cells.assign(cases[name])
		var streams := Streams.new(cells, CELL, _natural, RADIUS)
		# One cell that a hill has left over isn't drawn.
		if streams.lines.is_empty() != (name in ["none", "one cell"]):
			push_error("%s: %d streams" % [name, streams.lines.size()])
		var drawn := StreamWater.new(_palette, _models)
		add_child(drawn)
		drawn.show_streams(streams, _natural)
		for line in streams.lines:
			for point in line.points:
				if not point.is_finite():
					push_error("%s: a stream goes nowhere" % name)
		drawn.free()


## It takes its hours, never less than some seconds, and nothing is left of it.
func _check_flood() -> void:
	if _low_cells().size() < 20 or _flood.risen() != 1.0:
		push_error("somebody who has just come has to find the whole flood")
	var dry: Array[Vector2] = []
	_flood.show_flood(dry, CELL, _height)
	if _flood.risen() != 1.0:
		push_error("a flood may not be gone at once")
	var minutes := 0.0
	while _flood.visible and minutes < 1000.0:
		_flood.pass_time(1.0, 5.0)
		minutes += 1.0
	if absf(minutes - FloodWater.FALLS_IN) > 2.0:
		push_error("a flood fell in %d minutes" % minutes)
	_flood.show_flood(_low_cells(), CELL, _height)
	var seconds := 0.0
	while _flood.risen() < 1.0 and seconds < 100.0:
		_flood.pass_time(500.0, 0.1)  # days fly by
		seconds += 0.1
	if absf(seconds - FloodWater.LEAST_SECONDS) > 0.3:
		push_error("a flood rose in %.1f seconds" % seconds)
