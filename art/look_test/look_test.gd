extends Node3D
## The look test (#323): one small scene that shows what god-world looks like.
##
## Keys 1 to 4 change the view, S the season, W the weather and T the time of day.
## Space steps through all of them. `-- --shots` saves the pictures in shots/ and
## prints the frame times, then quits. `--shots=people,winter` makes only those.

const SHOTS_ARG := "--shots"
## The season, weather and time of day to start with, like `--look=winter,storm,night`.
const LOOK_ARG := "--look="
## Which cottage in models/ to show.
const COTTAGE_ARG := "--cottage="
## Everything in one grey, to judge the shapes alone.
const CLAY_ARG := "--clay"
const SHOT_SIZE := Vector2i(1920, 1080)
const PATH_POINTS := 24
const FOOTPRINTS := 32
const SMOKE_PUFFS := 18
const CHIMNEY := Vector3(1.75, 5.62, -1.2)
const TIMED_FRAMES := 400

## Where the camera stands, what it looks at, and how wide it sees.
const VIEWS := {
	"close": [Vector3(7.3, 2.9, 12.6), Vector3(0.1, 1.95, 0.6), 35.0],
	"above": [Vector3(-15.0, 25.0, 38.0), Vector3(0.0, 0.0, -1.0), 34.0],
	"low": [Vector3(3.9, 0.5, 10.4), Vector3(-0.3, 2.1, 0.0), 47.0],
	"people": [Vector3(1.5, 1.25, 10.6), Vector3(0.05, 0.95, 3.5), 34.0],
}

const PEOPLE: Array[String] = ["grower", "woodcutter"]
const GROWER := Vector2(2.35, 4.5)
const WOODCUTTER := Vector2(-2.35, 4.35)
## The old tree that shades the front of the roof.
const BIG_TREE := Vector2(10.3, 4.9)
const NEAR_TREES: Array[Vector2] = [Vector2(-4.6, 0.6), BIG_TREE]

## Pictures put together on one page: how many across, and each one's view and look.
const SHEETS := {
	"seasons":
	[
		2,
		[
			["close", "spring,clear,noon"],
			["close", "summer,clear,noon"],
			["close", "autumn,clear,noon"],
			["close", "winter,clear,noon"],
		]
	],
	"weather":
	[
		2,
		[
			["close", "summer,rain,noon"],
			["close", "summer,storm,noon"],
			["close", "winter,storm,dusk"],
			["close", "autumn,rain,night"],
		]
	],
	"summer":
	[
		3,
		[
			["close", "summer,clear,noon"],
			["close", "summer,clear,dusk"],
			["close", "summer,clear,night"],
			["above", "summer,clear,noon"],
			["above", "summer,clear,dusk"],
			["above", "summer,clear,night"],
			["low", "summer,clear,noon"],
			["low", "summer,clear,dusk"],
			["low", "summer,clear,night"],
		]
	],
	"winter":
	[
		3,
		[
			["close", "winter,clear,noon"],
			["close", "winter,clear,dusk"],
			["close", "winter,clear,night"],
			["above", "winter,clear,noon"],
			["above", "winter,clear,dusk"],
			["above", "winter,clear,night"],
			["low", "winter,clear,noon"],
			["low", "winter,clear,dusk"],
			["low", "winter,clear,night"],
		]
	],
}

## What stands in the yard: model, place, turn and size.
const YARD := [
	["grower", GROWER, 18.0, 1.0],
	["woodcutter", WOODCUTTER, 30.0, 1.0],
	["woodpile", Vector2(-3.25, 2.55), 62.0, 1.0],
	["chopping_block", Vector2(-3.55, 4.75), 20.0, 1.0],
	["barrel", Vector2(2.78, 2.95), 0.0, 1.0],
	["vegetables", Vector2(6.35, 0.45), 90.0, 1.25],
	["washing", Vector2(5.9, -4.3), 14.0, 1.0],
	["bush", Vector2(-2.75, 3.5), 0.0, 1.0],
	["bush", Vector2(2.75, -2.9), 80.0, 1.3],
	["bush", Vector2(-6.1, -0.6), 140.0, 1.5],
	["bush", Vector2(-5.6, 2.2), 200.0, 1.1],
	["bush", Vector2(8.7, -2.2), 30.0, 1.4],
]
## The garden's fence: the middle of each two metre piece, and its turn.
const FENCES := [
	[Vector2(5.35, 2.55), 0.0],
	[Vector2(7.35, 2.55), 0.0],
	[Vector2(5.35, -1.65), 180.0],
	[Vector2(7.35, -1.65), 180.0],
	[Vector2(8.35, 1.5), 90.0],
	[Vector2(8.35, -0.6), 90.0],
	[Vector2(4.35, -0.6), 270.0],
]
const BEDS: Array[Rect2] = [Rect2(4.9, -1.1, 2.9, 3.2)]

## Where the lamps are, how far they reach, and how bright.
const LAMPS := [
	[Vector3(0.95, 1.45, 3.15), 6.5, 1.9],
	[Vector3(2.75, 1.05, 1.15), 4.5, 1.4],
	[Vector3(2.75, 1.3, -1.05), 3.5, 0.7],
]

var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _mood := Mood.new()
var _fall := WeatherFall.new()
var _ground := ShaderMaterial.new()
## Each kind of ground cover, and which number of the mood says how much of it shows.
var _cover := {}
var _lamps: Array[OmniLight3D] = []
var _sign := Label.new()
var _smoke: Array[MeshInstance3D] = []
var _camera := Camera3D.new()
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = 7
	_noise.frequency = 0.012
	_noise.fractal_octaves = 2
	_paints.clay = CLAY_ARG in OS.get_cmdline_user_args()
	_add_ground()
	_add_house()
	for tree in NEAR_TREES:
		_add_tree(tree, 1.5 if tree == BIG_TREE else 1.0, 40.0)
	for spot: Array in _far_trees():
		_add_tree(spot[0], spot[1], spot[2])
	for thing: Array in YARD:
		_add_model("res://models/%s.glb" % thing[0], thing[1], thing[2], thing[3])
	for fence: Array in FENCES:
		_add_model("res://models/fence.glb", fence[0], fence[1])
	_add_cover()
	_add_smoke()
	_add_lamps()
	add_child(_fall)
	add_child(_mood)
	_mood.changed.connect(_on_mood_changed)
	var look := _argument(LOOK_ARG, "summer,clear,noon").split(",")
	_mood.change(look[0], look[1], look[2], true)
	add_child(_camera)
	_sign.position = Vector2(24.0, 18.0)
	_sign.add_theme_font_size_override("font_size", 26)
	_sign.add_theme_constant_override("outline_size", 8)
	_sign.add_theme_color_override("font_outline_color", _palette.color("eyes"))
	add_child(_sign)
	_show_view("close")
	print("look-test: scene ready")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(SHOTS_ARG):
			_take_shots(
				_argument(SHOTS_ARG + "=", ",".join(VIEWS.keys() + SHEETS.keys())).split(",")
			)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var index := key.keycode - KEY_1
	if not key.pressed or key.echo:
		return
	if index >= 0 and index < VIEWS.size():
		_show_view(VIEWS.keys()[index])
	var season := _mood.season
	var weather := _mood.weather
	var time := _mood.time
	match key.keycode:
		KEY_S:
			season = _after(Mood.SEASONS, season)
		KEY_W:
			weather = _after(Mood.WEATHERS, weather)
		KEY_T:
			time = _after(Mood.TIMES, time)
		KEY_SPACE:
			time = _after(Mood.TIMES, time)
			if time == Mood.TIMES[0]:
				weather = _after(Mood.WEATHERS, weather)
				if weather == Mood.WEATHERS[0]:
					season = _after(Mood.SEASONS, season)
		_:
			return
	_mood.change(season, weather, time)


func _after(all: Array[String], one: String) -> String:
	return all[(all.find(one) + 1) % all.size()]


## Recolours what the season changes, and shows the right plants, lamps and weather.
func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_paints.recolor()
	for key: String in ["grass", "near_hills", "far_hills"]:
		_ground.set_shader_parameter(key, _palette.color(key))
	for kind: String in _cover:
		var share: float = {"grass": now["tufts"], "fallen_leaf": now["litter"]}.get(
			kind, now["flowers"]
		)
		if kind in ["pebbles", "path_stone"]:
			share = 1.0
		for many: MultiMesh in _cover[kind]:
			many.visible_instance_count = roundi(many.instance_count * share)
	for lamp in _lamps:
		lamp.light_energy = float(lamp.get_meta("bright")) * float(now["lamps"])
		lamp.visible = lamp.light_energy > 0.01
	_fall.show_look(now, _palette)
	_sign.text = "%s, %s, %s" % [_mood.season, _mood.weather, _mood.time]


func _show_view(view: String) -> void:
	_camera.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
	_camera.fov = VIEWS[view][2]
	_camera.far = 900.0


## Level round the house, rolling farther out, then two rings of hills.
func _height_at(at: Vector2) -> float:
	var r := at.length()
	var roll := _noise.get_noise_2d(at.x * 2.0, at.y * 2.0) * 2.6 * smoothstep(9.0, 34.0, r)
	var bumps := _noise.get_noise_2d(at.x * 9.0, at.y * 9.0) * 0.12 * smoothstep(4.0, 9.0, r)
	var near_lumps := 0.6 + _noise.get_noise_2d(at.x * 1.2 + 400.0, at.y * 1.2) * 1.2
	var far_lumps := 0.7 + _noise.get_noise_2d(at.x * 0.45 - 900.0, at.y * 0.45) * 1.3
	var near := smoothstep(34.0, 90.0, r) * (1.0 - smoothstep(95.0, 160.0, r)) * 10.0
	var far := smoothstep(110.0, 260.0, r) * 30.0
	return roll + bumps + near * near_lumps + far * far_lumps


func _add_ground() -> void:
	_ground.shader = load("res://shaders/ground.gdshader")
	_ground.set_shader_parameter("path_color", _palette.color("path"))
	_ground.set_shader_parameter("path_points", _path())
	_ground.set_shader_parameter("footprints", _footprints())
	_add(self, Shapes.terrain(330.0, _height_at), _ground, Vector3.ZERO)


## Where the ground gets a soft dark patch: x, z and radius.
func _footprints() -> PackedVector3Array:
	var prints := PackedVector3Array()
	for thing: Array in YARD:
		var at: Vector2 = thing[1]
		if thing[0] not in ["vegetables", "washing"]:
			prints.append(Vector3(at.x, at.y, 0.55 * float(thing[3])))
	for at in NEAR_TREES:
		prints.append(Vector3(at.x, at.y, 1.3))
	for spot: Array in _far_trees():
		var at: Vector2 = spot[0]
		prints.append(Vector3(at.x, at.y, 1.3 * float(spot[1])))
	prints.resize(FOOTPRINTS)
	return prints


## From the door, past the camera, and away over the first rise.
func _path() -> PackedVector2Array:
	var curve := Curve2D.new()
	curve.add_point(Vector2(0.0, 2.4), Vector2.ZERO, Vector2(0.0, 1.8))
	curve.add_point(Vector2(1.6, 7.6), Vector2(-1.2, -1.6), Vector2(1.4, 1.9))
	curve.add_point(Vector2(0.4, 17.0), Vector2(2.4, -3.4), Vector2(-3.4, 5.0))
	curve.add_point(Vector2(-15.0, 27.0), Vector2(6.0, -1.0), Vector2(-9.0, 1.6))
	curve.add_point(Vector2(-40.0, 22.0), Vector2(9.0, 5.0))
	var points := PackedVector2Array()
	for i in PATH_POINTS:
		# Closer together near the house, where it's seen up close.
		var along := pow(float(i) / (PATH_POINTS - 1), 1.4)
		points.append(curve.sample_baked(curve.get_baked_length() * along, true))
	return points


func _add_house() -> void:
	_add_model("res://models/%s.glb" % _argument(COTTAGE_ARG, "cottage"))


## A model from Blender. Each of its materials is named after a palette colour, and
## gets the painted look here.
func _add_model(path: String, at := Vector2.ZERO, turn := 0.0, size := 1.0) -> Node3D:
	var model: Node3D = (load(path) as PackedScene).instantiate()
	model.position = Vector3(at.x, _height_at(at), at.y)
	model.rotation_degrees.y = turn
	model.scale = Vector3.ONE * size
	add_child(model)
	for node in model.find_children("*", "MeshInstance3D"):
		var part := node as MeshInstance3D
		if path.get_file().get_basename() in PEOPLE:
			part.set_instance_shader_parameter("person", 1.0)
		for surface in part.mesh.get_surface_count():
			var key := part.mesh.surface_get_material(surface).resource_name
			part.set_surface_override_material(surface, _paints.paint(key))
	return model


## The value of a `--name=value` argument.
func _argument(name_part: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(name_part):
			return argument.trim_prefix(name_part)
	return fallback


func _add_tree(at: Vector2, size: float, turn: float) -> void:
	_add_model("res://models/tree.glb", at, rad_to_deg(turn), size)


## Grass, flowers and stones: thousands of small things, drawn a kind at a time.
func _add_cover() -> void:
	var fences: Array[Vector2] = []
	for fence: Array in FENCES:
		fences.append(fence[0])
	var scatter := Scatter.new(_path(), _height_at, BEDS)
	scatter.fill(NEAR_TREES, fences)
	for kind: String in scatter.spots:
		var places: Array = scatter.spots[kind]
		var scene: Node = (load("res://models/%s.glb" % kind) as PackedScene).instantiate()
		var part := scene.find_children("*", "MeshInstance3D")[0] as MeshInstance3D
		var mesh := part.mesh.duplicate() as Mesh
		scene.free()
		for surface in mesh.get_surface_count():
			var key := mesh.surface_get_material(surface).resource_name
			mesh.surface_set_material(surface, _paints.paint(key))
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = places.size()
		for i in places.size():
			many.set_instance_transform(i, places[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = many
		if kind == "grass" or kind == "clover":
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.set_instance_shader_parameter("catches_snow", 0.5 if kind == "path_stone" else 1.0)
		add_child(instance)
		_cover[kind] = [many]


## Warm light from the lantern by the door and from the windows.
func _add_lamps() -> void:
	for spot: Array in LAMPS:
		var lamp := OmniLight3D.new()
		lamp.position = spot[0]
		lamp.omni_range = spot[1]
		lamp.omni_attenuation = 1.2
		lamp.light_color = _palette.color("lamplight").lerp(_palette.color("dusk"), 0.25)
		lamp.set_meta("bright", spot[2])
		add_child(lamp)
		_lamps.append(lamp)


## Soft puffs that rise from the chimney, grow, drift and thin out.
func _add_smoke() -> void:
	var smoke := ShaderMaterial.new()
	smoke.shader = load("res://shaders/smoke.gdshader")
	smoke.set_shader_parameter(
		"smoke_color", _palette.color("snow").lerp(_palette.color("wall_shaded"), 0.24)
	)
	for i in SMOKE_PUFFS:
		var ball := SphereMesh.new()
		ball.radius = 0.2
		ball.height = 0.36
		_smoke.append(_add(self, ball, smoke, CHIMNEY))
		_smoke[i].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_move_smoke(0.0)


func _process(_delta: float) -> void:
	_move_smoke(Time.get_ticks_msec() / 1000.0)


func _move_smoke(seconds: float) -> void:
	for i in _smoke.size():
		var age := fposmod(seconds * 0.09 + float(i) / _smoke.size(), 1.0)
		var drift := Vector3(-age * age * 2.6 + 0.10 * sin(age * 9.0 + i), age * 3.0, -age * 0.6)
		_smoke[i].position = CHIMNEY + drift
		_smoke[i].scale = (Vector3.ONE * (0.6 + age * 3.0 + 0.2 * sin(i * 2.4)))
		var thickness := 0.62 * pow(1.0 - age, 1.3) * smoothstep(0.0, 0.05, age)
		_smoke[i].set_instance_shader_parameter("thickness", thickness)


func _far_trees() -> Array:
	return [
		[Vector2(-15.0, -12.0), 1.05, 1.0],
		[Vector2(-18.5, -9.5), 0.85, 2.0],
		[Vector2(-13.0, -17.0), 0.9, 3.1],
		[Vector2(13.0, -20.0), 1.1, 4.0],
		[Vector2(17.0, -17.0), 0.8, 5.0],
		[Vector2(24.0, -3.0), 0.95, 0.3],
		[Vector2(-27.0, 8.0), 1.0, 1.7],
		[Vector2(-30.0, 3.0), 0.8, 2.6],
		[Vector2(4.0, -38.0), 1.1, 3.6],
		[Vector2(-34.0, -30.0), 1.1, 4.4],
		[Vector2(36.0, -34.0), 1.0, 5.5],
		[Vector2(41.0, -30.0), 0.85, 0.9],
	]


func _add(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


## Draws into a viewport of its own, so the pictures are the same size on any screen.
func _take_shots(wanted: PackedStringArray) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := SubViewport.new()
	viewport.size = SHOT_SIZE
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	_camera.reparent(viewport)
	get_viewport().disable_3d = true
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	_camera.make_current()
	for view: String in VIEWS:
		if view not in wanted:
			continue
		await _shoot(view, "summer,clear,noon")
		_save(viewport.get_texture().get_image(), view)
		await _time(viewport, view)
	for sheet: String in SHEETS:
		if sheet not in wanted:
			continue
		var columns: int = SHEETS[sheet][0]
		var pictures: Array = SHEETS[sheet][1]
		var small := SHOT_SIZE / 2
		var rows := ceili(float(pictures.size()) / columns)
		var page := Image.create_empty(small.x * columns, small.y * rows, false, Image.FORMAT_RGB8)
		for i in pictures.size():
			await _shoot(pictures[i][0], pictures[i][1])
			var picture := viewport.get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			picture.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
			var place := Vector2i(i % columns, i / columns) * small
			page.blit_rect(picture, Rect2i(Vector2i.ZERO, small), place)
		_save(page, sheet)
	get_tree().quit()


func _shoot(view: String, look: String) -> void:
	var parts := look.split(",")
	_mood.change(parts[0], parts[1], parts[2], true)
	_show_view(view)
	for i in 14:
		await RenderingServer.frame_post_draw


func _save(picture: Image, name_of_file: String) -> void:
	picture.save_jpg(ProjectSettings.globalize_path("res://shots/%s.jpg" % name_of_file), 0.85)


func _time(viewport: SubViewport, view: String) -> void:
	var gpu := 0.0
	var started := Time.get_ticks_usec()
	for i in TIMED_FRAMES:
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport.get_viewport_rid())
	var frame := (Time.get_ticks_usec() - started) / 1000.0 / TIMED_FRAMES
	var triangles := viewport.get_render_info(
		Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	var numbers := [view, frame, gpu / TIMED_FRAMES, triangles / 1000]
	print("%s: %.2f ms a frame, %.2f ms on the GPU, %dk triangles" % numbers)
