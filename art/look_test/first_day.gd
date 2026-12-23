class_name FirstDay
extends Node3D
## The first day of the world: the morning after the storm. The ship lies broken on the beach
## and the first families are carrying ashore what's left.
##
## `godot --path art/look_test res://first_day.tscn -- --shots` saves its pictures and quits.
## With `--night` it's the evening of that day: the first night, round a fire by the wreck.

const FILE := "res://first_day.json"
const SHOTS_ARG := "--shots"
const NIGHT_ARG := "--night"
const SHOT_SIZE := Vector2i(1920, 1080)
## Where the camera stands, what it looks at, and how wide it sees.
const VIEWS := {
	"first_day": [Vector3(7.4, 4.5, 15.6), Vector3(-0.1, 1.5, -0.2), 37.0],
	"first_day_people": [Vector3(3.9, 2.1, 9.8), Vector3(-0.95, 0.85, 1.7), 36.0],
	"first_night": [Vector3(3.6, 2.7, 10.6), Vector3(0.1, 0.9, 1.6), 38.0],
}
## The dark oval under things that stand on the sand: how wide and deep.
const SHADE := {
	"wreck": Vector2(9.6, 4.2),
	"boat": Vector2(3.3, 1.7),
	"crate": Vector2(1.05, 1.05),
	"crate_02": Vector2(1.05, 1.05),
	"barrel": Vector2(1.1, 1.1),
}
const STEP := 0.29

var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _models := ModelSet.new(_paints)
var _people := People.new(_models, _palette)
var _animals := Animals.new(_models, _palette)
var _mood := Mood.new()
var _random := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_random.seed = 31
	_noise.seed = 9
	_noise.frequency = 0.02
	add_child(_mood)
	var night := NIGHT_ARG in OS.get_cmdline_user_args()
	if night:
		_mood.change("spring", "clear", "night", true)
	else:
		_mood.show_only(Mood.after_the_storm())
	_add_land()
	_add_sea()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if night:
		data["people"] = data["night"]["people"]
		data["animals"] = data["night"]["animals"]
	for thing: Array in data["things"]:
		var at := Vector2(thing[1][0], thing[1][1])
		var model := _models.place(self, thing[0], _on_ground(at), thing[2])
		if thing[0] == "wreck":
			# The lantern under the sail burns at night, and the store is what lies on the sand.
			for mesh: MeshInstance3D in ModelSet.meshes(model):
				mesh.set_instance_shader_parameter("lit", float(night))
				mesh.visible = mesh.visible and not mesh.name.begins_with("goods")
		if SHADE.has(thing[0]):
			_add_marks([[at, thing[2], SHADE[thing[0]]]], Color(0.66, 0.64, 0.72), 0.75)
	if night:
		_add_fire(data["night"]["fire"])
	for one: Dictionary in data["people"]:
		var at := Vector2(one["at"][0], one["at"][1])
		_people.place(self, one["who"], _on_ground(at, one.get("up", 0.0)), one["turn"])
		if not one.has("up"):
			_add_marks([[at, 0.0, Vector2(0.75, 0.62)]], Color(0.66, 0.64, 0.72), 0.8)
	for one: Dictionary in data["animals"]:
		var at := Vector2(one["at"][0], one["at"][1])
		_animals.place(self, one["animal"], _on_ground(at), one["turn"])
	for walk: Dictionary in data["walks"]:
		_add_footprints(walk["points"], walk.get("foot", 1.0))
	_add_growth()
	if SHOTS_ARG in OS.get_cmdline_user_args():
		_take_shots(["first_night"] if night else ["first_day", "first_day_people"])
	else:
		_add_camera("first_night" if night else "first_day")
	print("first-day: scene ready")


## The same as coast() and sand() in coast.gdshaderinc.
static func coast(x: float) -> float:
	var left := minf(x + 8.0, 0.0)
	var right := maxf(x - 12.0, 0.0)
	var bay := -0.0075 * left * left - 0.004 * right * right
	return -3.0 + 0.7 * sin(x * 0.21 + 0.6) + 0.3 * sin(x * 0.63 + 2.0) + bay


func _height_at(at: Vector2) -> float:
	var inland := at.y - coast(at.x)
	if inland < 0.0:
		return maxf(inland * 0.10, -4.0)
	var lumps := _noise.get_noise_2d(at.x * 6.0, at.y * 6.0)
	var dune := smoothstep(7.5, 12.5, inland) * (0.34 + 0.55 * lumps)
	var hills := smoothstep(26.0, 95.0, inland) * (8.0 + 9.0 * _noise.get_noise_2d(at.x, at.y))
	return 0.042 * minf(inland, 14.0) + dune + hills


func _on_ground(at: Vector2, up := 0.0) -> Vector3:
	return Vector3(at.x, _height_at(at) + up, at.y)


func _add_land() -> void:
	var land := ShaderMaterial.new()
	land.shader = load("res://shaders/beach.gdshader")
	for key: String in ["grass", "near_hills", "far_hills"]:
		land.set_shader_parameter(key, _palette.color(key))
	land.set_shader_parameter("meadow", _palette.color("grass").lerp(_palette.color("green"), 0.42))
	land.set_shader_parameter("sand_color", _palette.color("path-light"))
	land.set_shader_parameter("wet_sand", _wet_sand())
	land.set_shader_parameter("weed", _palette.color("leaves-deep"))
	_add(Shapes.terrain(330.0, _height_at), land, Vector3.ZERO)


func _wet_sand() -> Color:
	return _palette.color("path").lerp(_palette.color("timber"), 0.34)


func _add_sea() -> void:
	var sea := ShaderMaterial.new()
	sea.shader = load("res://shaders/sea.gdshader")
	sea.set_shader_parameter("shallow", _palette.color("clothes_cool-light"))
	sea.set_shader_parameter("deep", _palette.color("clothes_cool").darkened(0.06))
	sea.set_shader_parameter("wet_sand", _wet_sand())
	sea.set_shader_parameter("foam", _palette.color("snow"))
	sea.set_shader_parameter("glint", _palette.color("lamplight-light"))
	sea.set_shader_parameter("to_sun", _mood.toward_sun())
	var near := PlaneMesh.new()
	near.size = Vector2(1400.0, 1400.0)
	near.subdivide_width = 200
	_add(near, sea, Vector3.ZERO)


func _add(mesh: Mesh, material: Material, at: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	add_child(instance)


## Dark ovals that lie on the sand: where, how far turned, and how wide and long.
func _add_marks(marks: Array, dark: Color, soft: float) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/mark.gdshader")
	paint.set_shader_parameter("dark", Vector3(dark.r, dark.g, dark.b))
	paint.set_shader_parameter("soft", soft)
	var oval := PlaneMesh.new()
	oval.size = Vector2.ONE
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = oval
	many.instance_count = marks.size()
	for i in marks.size():
		var at: Vector2 = marks[i][0]
		var size: Vector2 = marks[i][2]
		var lies := Basis(Vector3.UP, deg_to_rad(marks[i][1]))
		# It follows the slope of the beach.
		var slope := (_height_at(at + Vector2(0.0, 0.1)) - _height_at(at - Vector2(0.0, 0.1))) / 0.2
		lies = (
			Basis(Vector3.RIGHT, -atan(slope))
			* lies
			* Basis.from_scale(Vector3(size.x, 1.0, size.y))
		)
		many.set_instance_transform(i, Transform3D(lies, _on_ground(at, 0.012)))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	instance.material_override = paint
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Left, right, left, right along these places. A child's feet are smaller.
func _add_footprints(places: Array, foot: float) -> void:
	var curve := Curve2D.new()
	for i in places.size():
		var ahead: Array = places[mini(i + 1, places.size() - 1)]
		var behind: Array = places[maxi(i - 1, 0)]
		var bend := Vector2(ahead[0] - behind[0], ahead[1] - behind[1]) * 0.18
		curve.add_point(Vector2(places[i][0], places[i][1]), -bend, bend)
	var prints := []
	var count := int(curve.get_baked_length() / (STEP * foot))
	for i in count:
		var here := curve.sample_baked(i * STEP * foot)
		var way := (curve.sample_baked(i * STEP * foot + 0.05) - here).normalized()
		var side := way.orthogonal() * (0.085 if i % 2 else -0.085) * foot
		var turn := rad_to_deg(atan2(way.x, way.y)) + _random.randf_range(-8.0, 8.0)
		prints.append([here + side, turn, Vector2(0.115, 0.205) * foot])
	_add_marks(prints, Color(0.71, 0.66, 0.68), 0.45)


## Dune grass where the meadow thins out, and at the tide line what the storm brought.
func _add_growth() -> void:
	var tufts: Array[Transform3D] = []
	var blades: Array[Transform3D] = []
	var weed: Array[Transform3D] = []
	var shells: Array[Transform3D] = []
	for i in 900:
		var x := _random.randf_range(-34.0, 30.0)
		var off := 8.0 + absf(_random.randfn(0.0, 3.4))
		var at := Vector2(x, coast(x) + off)
		var grown := _noise.get_noise_2d(at.x * 9.0 + 70.0, at.y * 9.0)
		if grown < 0.12 - (off - 8.0) * 0.05 or at.distance_to(Vector2(5.6, 12.4)) < 4.4:
			continue
		for n in 3 if grown > 0.2 else 1:
			var beside := at + Vector2(_random.randfn(0.0, 0.3), _random.randfn(0.0, 0.24))
			(tufts if off < 12.5 else blades).append(_somewhere(beside, 0.65, 1.25))
	for i in 150:
		var x := _random.randf_range(-24.0, 22.0)
		var reach := 1.6 + 0.55 * sin(x * 0.83 + 1.0) + _random.randfn(0.0, 0.22)
		var spot := _somewhere(Vector2(x, coast(x) + reach), 0.7, 1.3)
		(weed if i % 5 < 2 else shells).append(spot)
	for kind: Array in [
		["dune_grass", tufts], ["tall_grass", blades], ["seaweed", weed], ["shell", shells]
	]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _models.shared_mesh(kind[0])
		many.instance_count = kind[1].size()
		for i in many.instance_count:
			many.set_instance_transform(i, kind[1][i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = many
		instance.set_instance_shader_parameter("sways", ModelSet.sway(kind[0]))
		add_child(instance)


func _somewhere(at: Vector2, small: float, large: float) -> Transform3D:
	var turned := Basis(Vector3.UP, _random.randf() * TAU)
	return Transform3D(
		turned.scaled(Vector3.ONE * _random.randf_range(small, large)), _on_ground(at)
	)


func _add_fire(place: Array) -> void:
	var at := Vector2(place[0], place[1])
	var model := _models.place(self, "open_fire", _on_ground(at), 25.0)
	var fire := Fire.new(_palette)
	fire.bright = 2.2
	model.add_child(fire)
	for spot in find_children("light*", "Node3D", true, false):
		if not spot is MeshInstance3D and not model.is_ancestor_of(spot):
			var lamp := OmniLight3D.new()
			lamp.light_color = _palette.color("lamplight")
			lamp.omni_range = 3.0
			spot.add_child(lamp)


func _add_camera(view: String) -> void:
	var camera := Camera3D.new()
	add_child(camera)
	_look(camera, view)


func _look(camera: Camera3D, view: String) -> void:
	camera.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
	camera.fov = VIEWS[view][2]
	camera.far = 1200.0


func _take_shots(views: Array) -> void:
	var viewport := SubViewport.new()
	viewport.size = SHOT_SIZE * 2
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	get_viewport().disable_3d = true
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.make_current()
	for view: String in views:
		_look(camera, view)
		for i in 14:
			await RenderingServer.frame_post_draw
		var picture := viewport.get_texture().get_image()
		picture.resize(SHOT_SIZE.x, SHOT_SIZE.y, Image.INTERPOLATE_LANCZOS)
		picture.save_jpg(ProjectSettings.globalize_path("res://shots/%s.jpg" % view), 0.85)
	get_tree().quit()
