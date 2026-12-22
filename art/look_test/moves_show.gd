extends Node3D
## Everything villagers do, all at once: one of them for each movement in moves.json, and
## some who walk round the others. moves.cmd starts it, Esc ends it.
##   godot --path art/look_test res://moves.tscn -- --shots
## saves shots/moves.jpg and quits, and says how long a frame takes with and without movement.

const SHOTS_ARG := "--shots"
const SHEET := "res://sheet_moves.json"
const BODIES: Array[String] = ["adult", "elder", "child", "small_child"]
const ACROSS := 5
const APART := Vector2(2.3, 2.9)
## What stands by them: model, place, turn, height and the parts to show.
const THINGS := {
	"chop": [["chopping_block", Vector2(0.0, 0.48), 0.0, []]],
	"dig": [["rock", Vector2(0.1, 0.75), 30.0, []]],
	"gather": [["bush", Vector2(-0.35, 0.95), 0.0, []]],
	"craft": [["anvil", Vector2(0.0, 0.5), 90.0, []]],
	"plant": [["vegetables", Vector2(0.0, 0.75), 0.0, []]],
	"harvest": [["vegetables", Vector2(0.0, 0.65), 0.0, []]],
	"sit": [["bench", Vector2(0.0, 0.0), 0.0, []]],
	"eat": [["bench", Vector2(0.0, 0.0), 0.0, []]],
	"mourn": [["grave", Vector2(0.0, 0.85), 180.0, []]],
}
const SEAT := 0.42
## Who walks round the others: what they do, and who does it on the sheet.
const WALKERS := [
	["walk", "fish", "adult"],
	["carry", "build", "adult"],
	["walk", "sit", "elder"],
	["walk", "gather", "adult"],
	["walk", "play", "child"],
	["carry", "carry", "adult"],
	["walk", "talk", "adult"],
	["walk", "play", "small_child"],
]
const ROUND := Vector2(6.9, 6.6)
const FRAMES := 300
const PICTURE := Vector2i(1920, 1080)

var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _models := ModelSet.new(_paints)
var _people := People.new(_models, _palette)
var _mood := Mood.new()
var _camera := Camera3D.new()
var _walkers: Array[Node3D] = []
var _speeds: Array[float] = []
var _ways: Array[float] = []
var _time := 0.0


func _ready() -> void:
	add_child(_mood)
	_mood.changed.connect(_on_mood_changed)
	var ground := MeshInstance3D.new()
	ground.mesh = Shapes.terrain(330.0, func(_at: Vector2) -> float: return 0.0)
	var grass := StandardMaterial3D.new()
	grass.albedo_color = _palette.color("grass")
	grass.roughness = 1.0
	ground.material_override = grass
	add_child(ground)
	add_child(_camera)
	_mood.change("summer", "clear", "noon", true)
	var who := _who()
	var place := 0
	for doing: String in _people.moves.data:
		_show(doing, who[doing], place)
		place += 1
	for i in WALKERS.size():
		_send(WALKERS[i], who, float(i) / WALKERS.size())
	_look()
	if DisplayServer.get_name() == "headless":
		_check()
		print("moves: ready")
	elif SHOTS_ARG in OS.get_cmdline_user_args():
		_take()


func _process(delta: float) -> void:
	_time += delta
	for i in _walkers.size():
		var way := _ways[i]
		# An even pace on an oval: the farther round a stretch is, the longer it takes.
		var stretch := Vector2(-sin(way) * ROUND.x, cos(way) * ROUND.y)
		_ways[i] = way + _speeds[i] * delta / stretch.length()
		_walkers[i].position = Vector3(cos(way) * ROUND.x, 0.0, sin(way) * ROUND.y)
		_walkers[i].rotation.y = atan2(stretch.x, stretch.y)
	_look()


func _unhandled_key_input(event: InputEvent) -> void:
	if (event as InputEventKey).keycode == KEY_ESCAPE:
		get_tree().quit()


func _look() -> void:
	var turn := sin(_time * 0.12) * 0.35
	var middle := Vector3(0.0, 0.2, 0.5)
	_camera.fov = 32.0
	_camera.look_at_from_position(middle + Vector3(sin(turn) * 16.0, 9.5, cos(turn) * 16.0), middle)


func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_paints.recolor()


## Who does what, from the contact sheet.
func _who() -> Dictionary:
	var found := {}
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHEET))
	for tile: Array in sheet["moves"][1]:
		found[tile[0]] = tile[3][0]["who"].duplicate()
		found[tile[0]].erase("still")
	return found


func _show(doing: String, who: Dictionary, place: int) -> void:
	var rows := ceili(float(_people.moves.data.size()) / ACROSS)
	var at := Vector3(
		(place % ACROSS - (ACROSS - 1) * 0.5) * APART.x,
		0.0,
		(place / ACROSS - (rows - 1) * 0.5) * APART.y
	)
	var spot := Node3D.new()
	add_child(spot)
	spot.position = at
	var seated := doing in ["sit", "eat"]
	_people.place(spot, who, Vector3(0.0, SEAT if seated else 0.0, 0.0))
	for thing: Array in THINGS.get(doing, []):
		_models.place(spot, thing[0], Vector3(thing[1].x, 0.0, thing[1].y), thing[2])
	var name_tag := Label3D.new()
	name_tag.text = doing
	name_tag.font_size = 44
	name_tag.outline_size = 14
	name_tag.outline_modulate = _palette.color("eyes")
	name_tag.pixel_size = 0.004
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.position = Vector3(0.0, 1.35, 0.0)
	spot.add_child(name_tag)


func _send(walker: Array, who: Dictionary, begins: float) -> void:
	var one: Dictionary = who[walker[1]].duplicate()
	one.merge({"doing": walker[0], "size": walker[2], "start": begins}, true)
	var model := _people.place(self, one, Vector3.ZERO)
	var ahead := _people.moves.metres(model, walker[0], walker[2])
	_walkers.append(model)
	_ways.append(begins * TAU)
	_speeds.append(ahead / float(_people.moves.data[walker[0]]["seconds"]))


## Every movement for every size of body, and what's wrong with it.
func _check() -> void:
	for body in BODIES:
		var model := _people.place(self, {"size": body}, Vector3.ZERO)
		for doing: String in _people.moves.data:
			for problem in _people.moves.problems(model, doing, body):
				push_error("%s, %s: %s" % [doing, body, problem])
		for doing: String in ["walk", "carry"]:
			var speed: float = (
				_people.moves.metres(model, doing, body) / _people.moves.data[doing]["seconds"]
			)
			print("moves: %s %s goes %.2f metres a second" % [body, doing, speed])
		model.free()


func _take() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var moving := await _frame_time()
	var players := find_children(Moves.PLAYER, "AnimationPlayer", true, false)
	for player: AnimationPlayer in players:
		player.pause()
	var still := await _frame_time()
	for player: AnimationPlayer in players:
		player.play()
	print(
		(
			"moves: %d people, %.2f ms a frame, %.2f when they stand still"
			% [players.size(), moving, still]
		)
	)
	var viewport := SubViewport.new()
	viewport.size = PICTURE
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	_camera.reparent(viewport)
	_camera.make_current()
	for frame in 30:
		await RenderingServer.frame_post_draw
	var picture := viewport.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	picture.save_jpg(ProjectSettings.globalize_path("res://shots/moves.jpg"), 0.85)
	get_tree().quit()


func _frame_time() -> float:
	for frame in 60:
		await get_tree().process_frame
	var began := Time.get_ticks_usec()
	for frame in FRAMES:
		await get_tree().process_frame
	return (Time.get_ticks_usec() - began) / 1000.0 / FRAMES
