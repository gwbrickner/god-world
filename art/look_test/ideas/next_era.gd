extends SceneTree
## Today's village next to a first idea of the next era. Only for a picture.
##   godot --path art/look_test -s ideas/next_era.gd
## saves shots/next_era.jpg, next_era_street.jpg and next_era_people.jpg.

const SIZE := Vector2i(1920, 1080)
## Where the camera stands and looks, and its lens.
const VIEWS := {
	"next_era": [Vector3(1.0, 3.6, 21.6), Vector3(1.0, 2.2, 0), 40.0],
	"next_era_street": [Vector3(6.6, 1.7, 11.2), Vector3(8.7, 2.45, 0.0), 47.0],
	"next_era_people": [Vector3(0.1, 1.15, 9.3), Vector3(0.0, 0.62, 5.2), 34.0],
}

var _view := SubViewport.new()
var _world := Node3D.new()
var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _models := ModelSet.new(_paints)
var _people := People.new(_models, _palette)
var _mood := Mood.new()


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	_view.size = SIZE
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_view.add_child(_world)
	_view.add_child(_mood)
	_add_ground()
	_mood.changed.connect(_on_mood_changed)
	_mood.change("summer", "clear", "noon", true)
	_today()
	_later()
	_green()
	var camera := Camera3D.new()
	_view.add_child(camera)
	camera.make_current()
	for name: String in VIEWS:
		camera.fov = VIEWS[name][2]
		camera.look_at_from_position(VIEWS[name][0], VIEWS[name][1])
		for i in 24:
			await process_frame
		await RenderingServer.frame_post_draw
		_view.get_texture().get_image().save_jpg("res://shots/%s.jpg" % name, 0.88)
	print("next era: ready")
	quit()


func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_paints.recolor()


func _add_ground() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/ground.gdshader")
	var path := PackedVector2Array()
	for i in 24:
		path.append(Vector2(-22.0 + i * 1.95, 5.3 + sin(i * 0.7) * 0.35))
	paint.set_shader_parameter("path_points", path)
	paint.set_shader_parameter("path_color", _palette.color("path"))
	paint.set_shader_parameter("house_half", Vector2(-9.0, -9.0))
	for key: String in ["grass", "near_hills", "far_hills"]:
		paint.set_shader_parameter(key, _palette.color(key))
	paint.set_shader_parameter("meadow", _palette.color("grass"))
	var ground := MeshInstance3D.new()
	ground.mesh = Shapes.terrain(330.0, func(_at: Vector2) -> float: return 0.0)
	ground.material_override = paint
	_view.add_child(ground)


func _stage(name: String, at: Vector2, turn := 0.0) -> Node3D:
	var model := _models.place(_world, name, Vector3(at.x, 0.0, at.y), turn)
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		mesh.set_instance_shader_parameter("lit", 0.0)  # it's noon
	return model


func _today() -> void:
	_stage("house", Vector2(-9.1, 0.3), 14.0)
	var shop := _stage("workshop", Vector2(-3.3, -0.4), 3.0)
	for thing: Array in [
		["anvil", Vector3(0.10, 0.2, 0.35)], ["workbench", Vector3(1.5, 0.2, -0.95)]
	]:
		_models.place(shop, thing[0], thing[1])
	var she := {
		"size": "adult", "trade": "farmer", "skin": 2, "doing": "wave", "hair_colour": "hair_3"
	}
	she["doing"] = "stand"
	_people.place(_world, she, Vector3(-0.62, 0.0, 5.4), 14.0)
	_people.place(
		_world, {"trade": "toolmaker", "skin": 4, "doing": "carry"}, Vector3(-6.2, 0, 4.4), 50.0
	)


func _later() -> void:
	_stage("../ideas/workshop", Vector2(3.7, -0.4), -3.0)
	_stage("../ideas/house", Vector2(11.1, 0.3), -14.0)
	_person(Vector3(0.62, 0.0, 5.4), -14.0, ["clothes_cool", "clothes_warm", "path"], 2, "stand")
	_person(Vector3(4.35, 0.2, 0.55), 215.0, ["green", "lamplight", "path"], 4, "craft")
	_person(Vector3(8.5, 0.0, 3.9), 60.0, ["clothes_warm", "clothes_cool", "path"], 3, "talk")
	_person(Vector3(9.4, 0.0, 4.2), 250.0, ["clothes_warm", "path", "path"], 1, "talk")


## What's under these clothes is today's body, so today's movements fit.
func _person(at: Vector3, turn: float, colours: Array, skin: int, doing: String) -> void:
	var model := _models.place(_world, "../ideas/adult", at, turn)
	var order := _palette.order
	var own := Vector4i(
		order.find("skin_%d" % skin),
		order.find("hair_%d" % (skin % 4 + 1)),
		order.find(colours[0]),
		order.find(colours[2])
	)
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		mesh.visible = not mesh.name.begins_with("lids")
		mesh.set_instance_shader_parameter("person", 1.0)
		mesh.set_instance_shader_parameter("own", own)
		mesh.set_instance_shader_parameter("own_accent", order.find(colours[1]))
		mesh.visibility_range_end = 0.0
	_people.moves.play(model, doing, "adult", fposmod(at.x * 0.37, 1.0))


func _green() -> void:
	var draw := RandomNumberGenerator.new()
	draw.seed = 5
	for i in 16:
		_stage(
			"tree",
			Vector2(-27.0 + i * 3.6 + draw.randf(), -10.5 - draw.randf() * 9.0),
			draw.randf() * 360.0
		)
	for i in 900:
		var at := Vector2(draw.randf_range(-19, 19), draw.randf_range(-7, 14))
		var is_free := absf(at.y - 5.3) > 1.3
		for middle: Vector2 in [
			Vector2(-8.7, 0), Vector2(-3.3, -0.4), Vector2(3.7, -0.4), Vector2(11.1, 0)
		]:
			is_free = is_free and at.distance_to(middle) > 3.7
		if is_free:
			var kinds := ["grass", "grass", "grass", "tall_grass", "daisy", "buttercup", "poppy"]
			_stage(kinds[draw.randi() % kinds.size()], at, draw.randf() * 360.0)
