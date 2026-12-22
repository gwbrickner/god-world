extends Node3D
## The look test (#323): one small scene that shows what god-world looks like.
##
## Keys 1, 2 and 3 change the view. `-- --shots` saves a picture of each view to
## shots/ and prints the frame time, then quits.

const SHOTS_ARG := "--shots"
const SHOT_SIZE := Vector2i(1920, 1080)
const PATH_POINTS := 24
const FOOTPRINTS := 16
const TIMED_FRAMES := 400

## Where the camera stands, what it looks at, and how wide it sees.
const VIEWS := {
	"close": [Vector3(6.6, 2.6, 11.2), Vector3(0.1, 1.75, 0.6), 34.0],
	"above": [Vector3(26.0, 27.0, 36.0), Vector3(0.0, 0.0, -1.0), 34.0],
	"low": [Vector3(3.6, 0.5, 9.2), Vector3(-0.3, 1.9, 0.0), 46.0],
}

const SUN_ANGLES := Vector2(25.0, 66.0)

var _palette := Palette.new("summer")
var _camera := Camera3D.new()
var _noise := FastNoiseLite.new()
var _sun_direction := Vector3.UP


func _ready() -> void:
	_noise.seed = 7
	_noise.frequency = 0.012
	_noise.fractal_octaves = 2
	_add_light()
	_add_ground()
	_add_house()
	_add_tree(Vector2(-4.6, 0.6), 1.0, 0.4)
	# Out of sight close up, but its shadow falls across the grass in front.
	_add_tree(Vector2(10.8, 10.2), 1.15, 2.2)
	for spot: Array in _far_trees():
		_add_tree(spot[0], spot[1], spot[2])
	_add_villager(Vector2(1.75, 4.2))
	add_child(_camera)
	_show_view("close")
	print("look-test: scene ready")
	if SHOTS_ARG in OS.get_cmdline_user_args():
		_take_shots()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var index := key.keycode - KEY_1
	if key.pressed and index >= 0 and index < VIEWS.size():
		_show_view(VIEWS.keys()[index])


func _show_view(view: String) -> void:
	_camera.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
	_camera.fov = VIEWS[view][2]
	_camera.far = 900.0


func _add_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-SUN_ANGLES.x, SUN_ANGLES.y, 0.0)
	_sun_direction = sun.basis.z
	sun.light_color = _palette.color("sun")
	sun.light_energy = 0.72
	sun.light_angular_distance = 1.6
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.92
	sun.shadow_blur = 1.4
	sun.directional_shadow_max_distance = 170.0
	sun.shadow_normal_bias = 2.6
	sun.shadow_bias = 0.12
	sun.directional_shadow_blend_splits = true
	add_child(sun)

	var sky_material := ShaderMaterial.new()
	sky_material.shader = load("res://shaders/sky.gdshader")
	sky_material.set_shader_parameter("sky_color", _palette.color("sky"))
	sky_material.set_shader_parameter("glow_color", _palette.color("sun_glow"))
	sky_material.set_shader_parameter("cloud_color", _palette.color("snow"))
	sky_material.set_shader_parameter("shade_from_above", _palette.color("shade_from_above"))
	sky_material.set_shader_parameter("shade_from_below", _palette.color("shade_from_below"))
	sky_material.set_shader_parameter("sun_direction", _sun_direction)
	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.92
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.ssao_enabled = true
	environment.ssao_radius = 1.1
	environment.ssao_intensity = 3.0
	environment.ssao_power = 1.4
	environment.ssao_light_affect = 0.4
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = _palette.color("sky")
	environment.fog_density = 0.86
	environment.fog_depth_begin = 40.0
	environment.fog_depth_end = 420.0
	environment.fog_depth_curve = 0.8
	environment.fog_sky_affect = 0.0
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)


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
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/ground.gdshader")
	for key: String in ["grass", "near_hills", "far_hills"]:
		material.set_shader_parameter(key, _palette.color(key))
	material.set_shader_parameter("path_color", _palette.color("path"))
	material.set_shader_parameter("path_points", _path())
	material.set_shader_parameter("footprints", _footprints())
	_add(self, Shapes.terrain(330.0, _height_at), material, Vector3.ZERO)


## Where the ground gets a soft dark patch: x, z and radius.
func _footprints() -> PackedVector3Array:
	var prints := PackedVector3Array([Vector3(1.75, 4.2, 0.55)])
	for at: Vector2 in [Vector2(-4.6, 0.6), Vector2(10.8, 10.2)]:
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
	var house := Node3D.new()
	add_child(house)
	var wall := _paint("wall_lit", "wall_shaded", 0.0, 1.2)
	wall.set_shader_parameter("foot_strength", 0.2)
	wall.set_shader_parameter("stroke_strength", 0.06)
	var roof := _paint("roof", "roof_edge", -1.6, 1.6)
	var timber := _paint("timber", "dark_wood", 0.0, 2.2)
	var stone := _paint("stone", "stone", 0.0, 1.0)

	_add(house, Shapes.rounded_box(Vector3(4.2, 0.32, 5.2), 0.12), stone, Vector3(0, -0.06, 0))
	_add(house, Shapes.rounded_box(Vector3(4.0, 2.2, 5.0), 0.16), wall, Vector3(0, 0.1, 0))
	_add(house, Shapes.gable(3.9, 1.95, 4.8), wall, Vector3(0, 3.2, 0))
	for side: float in [-1.0, 1.0]:
		var slab := _add(
			house,
			Shapes.rounded_box(Vector3(3.75, 0.34, 5.9), 0.16),
			roof,
			Vector3(side * 1.27, 2.86, 0.0)
		)
		slab.rotation_degrees.z = -45.0 * side
	_add(
		house,
		Shapes.rounded_box(Vector3(0.52, 0.42, 6.05), 0.2),
		_paint("roof_edge", "roof_edge", 0.0, 1.0),
		Vector3(0, 4.12, 0)
	)
	_add(house, Shapes.rounded_box(Vector3(4.1, 0.24, 0.2), 0.08), timber, Vector3(0, 2.14, 2.45))
	_add(house, Shapes.rounded_box(Vector3(0.66, 2.0, 0.66), 0.12), stone, Vector3(1.05, 2.9, -1.2))
	_add(house, Shapes.rounded_box(Vector3(1.04, 1.72, 0.16), 0.07), timber, Vector3(0, 0.1, 2.47))
	_add(
		house,
		Shapes.rounded_box(Vector3(0.8, 1.5, 0.2), 0.08),
		_paint("clothes_cool", "clothes_cool", 0.0, 1.5),
		Vector3(0, 0.12, 2.49)
	)
	for z: float in [-1.1, 1.1]:
		var frame := Vector3(0.16, 0.92, 0.92)
		_add(house, Shapes.rounded_box(frame, 0.07), timber, Vector3(1.98, 0.62, z))
		var pane := Vector3(0.2, 0.64, 0.64)
		_add(
			house,
			Shapes.rounded_box(pane, 0.06),
			_paint("lamplight", "lamplight", 0.0, 1.0),
			Vector3(1.99, 0.76, z)
		)


func _add_tree(at: Vector2, size: float, turn: float) -> void:
	var tree := Node3D.new()
	tree.position = Vector3(at.x, _height_at(at), at.y)
	tree.rotation.y = turn
	tree.scale = Vector3.ONE * size
	add_child(tree)
	var trunk := Shapes.turned(PackedFloat32Array([0.36, 0.24, 0.2, 0.19, 0.17]), 2.2)
	_add(tree, trunk, _paint("timber", "dark_wood", 0.0, 1.4), Vector3(0, -0.08, 0))
	var crowns := [
		[Vector3(0.0, 1.45, 0.0), 1.3, "leaves"],
		[Vector3(0.75, 1.75, 0.35), 0.92, "second_leaf"],
		[Vector3(-0.8, 1.9, 0.15), 0.9, "leaves"],
		[Vector3(0.1, 2.55, -0.1), 0.95, "second_leaf"],
	]
	for crown: Array in crowns:
		var r: float = crown[1]
		var ball := SphereMesh.new()
		ball.radius = r
		ball.height = r * 1.75
		ball.radial_segments = 40
		ball.rings = 20
		var key: String = crown[2]
		var leaves := _paint(key, "leaves", -r, r)
		_add(tree, ball, leaves, crown[0] + Vector3.UP * r * 0.875)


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


func _add_villager(at: Vector2) -> void:
	var villager := Node3D.new()
	villager.position = Vector3(at.x, _height_at(at), at.y)
	villager.rotation_degrees.y = 28.0
	add_child(villager)
	var body := Shapes.turned(PackedFloat32Array([0.25, 0.265, 0.235, 0.19, 0.14, 0.06]), 0.78)
	_add(villager, body, _paint("clothes_warm", "clothes_warm", 0.0, 0.7), Vector3.ZERO)
	var head := SphereMesh.new()
	head.radius = 0.215
	head.height = 0.41
	_add(villager, head, _paint("path", "path", -0.2, 0.2), Vector3(0, 0.88, 0))
	var hair := SphereMesh.new()
	hair.radius = 0.228
	hair.height = 0.4
	_add(villager, hair, _paint("timber", "timber", -0.2, 0.2), Vector3(0, 0.93, -0.045))
	for side: float in [-1.0, 1.0]:
		var eye := SphereMesh.new()
		eye.radius = 0.024
		eye.height = 0.056
		var place := Vector3(side * 0.075, 0.87, 0.2)
		_add(villager, eye, _paint("dark_wood", "dark_wood", -1.0, 1.0), place)


func _paint(key: String, foot_key: String, foot_y: float, top_y: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/painted.gdshader")
	material.set_shader_parameter("base_color", _palette.color(key))
	material.set_shader_parameter("foot_color", _palette.color(foot_key))
	material.set_shader_parameter("foot_y", foot_y)
	material.set_shader_parameter("top_y", top_y)
	return material


func _add(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


## Draws into a viewport of its own, so the pictures are the same size on any screen.
func _take_shots() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := SubViewport.new()
	viewport.size = SHOT_SIZE
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	_camera.reparent(viewport)
	get_viewport().disable_3d = true
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	for view: String in VIEWS:
		_show_view(view)
		_camera.make_current()
		for i in 20:
			await RenderingServer.frame_post_draw
		var file := ProjectSettings.globalize_path("res://shots/%s.jpg" % view)
		viewport.get_texture().get_image().save_jpg(file, 0.85)
		var gpu := 0.0
		var started := Time.get_ticks_usec()
		for i in TIMED_FRAMES:
			await RenderingServer.frame_post_draw
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(
				viewport.get_viewport_rid()
			)
		var frame := (Time.get_ticks_usec() - started) / 1000.0 / TIMED_FRAMES
		print("%s: %.2f ms a frame, %.2f ms on the GPU" % [view, frame, gpu / TIMED_FRAMES])
	get_tree().quit()
