extends Node3D
## One animal, moving (#630). It's told where to go and what to do there, and it walks or runs
## there on legs that don't slide. The look is the artist's (look/animals.gd).

const AnimalMoves := preload("res://client/look/animal_moves.gd")
const Animals := preload("res://client/look/animals.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const People := preload("res://client/look/people.gd")

const WALK := "walk"
const RUN := "run"
const TURNS_PER_SECOND := 6.0
## Closer than the first, in metres, an animal moves on every frame. Then on every second one,
## and beyond the second only on every sixth, with no shadow.
const NEAR := 18.0
const FAR := 45.0
const FRAMES := {0: 1, 1: 2, 2: 6}
## Farther away than this it isn't drawn at all: it'd be a dot.
const GONE := {"chicken": 90.0, "chick": 60.0, "cat": 90.0}
const GONE_OTHERWISE := 160.0

var kind := ""
var at := Vector2.ZERO
## Where it still has to go through, the last one is where it's going to be.
var route: Array[Vector2] = []
var facing := 0.0
var speed := 0.5  # while it goes, in metres a second
var doing := AnimalMoves.QUIET  # once it's there
## Which way it looks once it's there, or NAN for wherever it came from.
var looks := NAN

var _animals: Animals
var _model: Node3D
var _player: AnimationPlayer
var _bones: Skeleton3D
var _meshes: Array[Node]
var _word := ""
var _detail := -1
var _frame := 0
var _waiting := 0.0
var _feet := Vector3.ZERO
var _stood := []  # where it stood on the ground last


## `which` is as in Animals.place(), and `id` makes it a little different from the others.
func _init(animals: Animals, which: Dictionary, id: String) -> void:
	_animals = animals
	kind = which["kind"]
	var luck := absi(id.hash())
	_model = animals.place(self, which.merged({"start": luck % 100 / 100.0}), Vector3.ZERO)
	_player = _model.get_node(AnimalMoves.PLAYER)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_bones = People.skeleton(_model)
	_bones.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_meshes = _model.find_children("*", "MeshInstance3D", true, false)
	_word = AnimalMoves.QUIET
	_frame = luck % 6  # so that they don't all move on the same frame


## Puts it somewhere at once.
func put(where: Vector2, turned: float) -> void:
	at = where
	facing = turned
	route.clear()


func is_there() -> bool:
	return route.is_empty()


## Where it's going to be, or where it is.
func goal() -> Vector2:
	return at if route.is_empty() else route[-1]


## Where it stands on the ground.
func feet() -> Vector3:
	return _feet


## The artist's model of it, for a rope around its neck.
func model() -> Node3D:
	return _model


## What it does right now, for tests.
func word() -> String:
	return _word


## Once a frame. `ground` gives the height at x and z.
func go(delta: float, ground: Callable, camera: Camera3D) -> void:
	var length := speed * delta
	while length > 0.0 and not route.is_empty():
		var step := at.distance_to(route[0])
		if step > 0.001:
			var way := route[0] - at
			facing = lerp_angle(facing, atan2(way.x, way.y), 1.0 - exp(-TURNS_PER_SECOND * delta))
		at = at.move_toward(route[0], length)
		length -= step
		if length >= 0.0:
			route.pop_front()
	if route.is_empty() and not is_nan(looks):
		facing = lerp_angle(facing, looks, 1.0 - exp(-TURNS_PER_SECOND * delta))
	_move_legs()
	var there := Vector3(at.x, 0.0, at.y)
	there.y = ground.call(at.x, at.y)
	_feet = there
	_show(delta, there, ground, camera)


func _move_legs() -> void:
	var now := doing
	if not route.is_empty():
		now = RUN if speed > 1.0 else WALK
	if now != _word:
		_word = now
		if now in [WALK, RUN]:
			_animals.moves.pace(_model, kind, now, speed)
		else:
			_animals.moves.play(_model, kind, now)


func _show(delta: float, there: Vector3, ground: Callable, camera: Camera3D) -> void:
	_waiting += delta
	var far := camera.global_position.distance_to(there)
	visible = far < GONE.get(kind, GONE_OTHERWISE)
	if not visible or far > 4.0 and not camera.is_position_in_frustum(there + Vector3.UP * 0.3):
		return
	_set_detail(0 if far < NEAR else 1 if far < FAR else 2)
	var now := [there, facing]
	if now != _stood:
		_stood = now
		_model.position = there
		_animals.stand_on(_model, kind, ground, rad_to_deg(facing))
	_frame += 1
	if _frame % FRAMES[_detail] == 0:
		_player.advance(_waiting)
		_bones.advance(_waiting)
		_waiting = 0.0


func _set_detail(detail: int) -> void:
	if detail == _detail:
		return
	_detail = detail
	var casts := (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if detail < 2
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for mesh: MeshInstance3D in _meshes:
		mesh.cast_shadow = casts
