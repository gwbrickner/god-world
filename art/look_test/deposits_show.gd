extends Node3D
## What people build on the big deposits, with somebody at work in each: the crane in the quarry,
## the clay mill, and the mine. Esc ends it.
##   godot --path art/look_test res://deposits.tscn -- --shots
## saves shots/deposits_1.jpg to _4.jpg, a few steps apart, and quits.

const SHOTS_ARG := "--shots"
## The deposit, what stands on it, how much is left of it, and where.
const PLACES := [
	["quarry_1", "quarry_crane", "half", Vector3(-9.5, 0.0, 0.0)],
	["clay_pit", "clay_works", "full", Vector3(0.6, 0.0, 1.0)],
	["ore_outcrop", "mine", "full", Vector3(8.2, 0.0, 1.0)],
]
const WHO := [
	{"hair": "hair_1", "clothes": "clothes_warm"},
	{"hair": "hair_2", "clothes": "clothes_cool"},
	{"hair": "hair_3", "clothes": "green"},
]
const STATES: Array[String] = ["full", "half", "low"]
const BODY := "adult"
const VIEW := [Vector3(-1.0, 9.5, 20.0), Vector3(-1.0, 0.6, 0.0), 44.0]
## How far they've walked in each picture.
const PICTURES: Array[float] = [1.2, 5.0, 9.4, 14.6]

var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _models := ModelSet.new(_paints)
var _people := People.new(_models, _palette)
var _mood := Mood.new()
var _works: Array[DepositWorks] = []
var _workers: Array[Node3D] = []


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
	var camera := Camera3D.new()
	add_child(camera)
	camera.fov = VIEW[2]
	camera.look_at_from_position(VIEW[0], VIEW[1])
	_mood.change("summer", "clear", "noon", true)
	for i in PLACES.size():
		_build(PLACES[i], WHO[i])
	_go(0.0)
	print("deposits: ready")
	if SHOTS_ARG in OS.get_cmdline_user_args():
		_take()


func _process(delta: float) -> void:
	if SHOTS_ARG not in OS.get_cmdline_user_args():
		_go(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if (event as InputEventKey).keycode == KEY_ESCAPE:
		get_tree().quit()


func _build(place: Array, who: Dictionary) -> void:
	var deposit := _models.place(self, place[0], place[3])
	for mesh: MeshInstance3D in ModelSet.meshes(deposit):
		var part := mesh.name.left(-"_lod0".length())
		mesh.visible = part not in STATES or part == place[2]
	var building := _models.place(self, place[1], place[3])
	var works := DepositWorks.new(building)
	_works.append(works)
	var one := who.duplicate()
	one["doing"] = works.doing()
	_workers.append(_people.place(building, one, Vector3.ZERO))


## Each walks at their own pace for so many seconds, and what they move goes with them.
func _go(seconds: float) -> void:
	for i in _works.size():
		var doing := _works[i].doing()
		var worker := _workers[i]
		var ahead := _people.moves.metres(worker, doing, BODY)
		_works[i].go(ahead / float(_people.moves.data[doing]["seconds"]) * seconds)
		_people.moves.play(worker, _works[i].doing(), BODY)
		worker.transform = _works[i].stand()


func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_paints.recolor()


func _take() -> void:
	DirAccess.make_dir_recursive_absolute("res://shots")
	var before := 0.0
	for i in PICTURES.size():
		for step in 30:
			_go((PICTURES[i] - before) / 30.0)
			await get_tree().process_frame
		before = PICTURES[i]
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(
			"res://shots/deposits_%d.jpg" % (i + 1), 0.9
		)
	get_tree().quit()
