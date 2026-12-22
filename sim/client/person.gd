extends Node3D
## One villager as the artist made them (look/people.gd), moving. They're told what to do and
## how fast they go, and this picks the movement, what's in their hands, and how much of it is
## worth working out for somebody that far away.

const Moves := preload("res://client/look/moves.gd")
const People := preload("res://client/look/people.gd")
const Poser := preload("res://client/look/poser.gd")

## Movements that only make sense while somebody gets ahead.
const TRAVELS: Array[String] = ["walk", "carry", "run", "lead_animal"]
const WALK := "walk"
const CARRY := "carry"
## Standing with something in both arms: the quiet `stand`, with the arms of `carry`.
const HOLD := "hold_still"

## What an item looks like in somebody's arms. The sim doesn't say which food it is.
const FOOD := {"model": "food", "parts": ["basket", "crops"]}
const ITEM_MODELS := {"lamp_oil": {"model": "oil"}, "food": FOOD}

const HEIGHT := 1.1

## Setting the pace costs more than a step that's this much too long or short.
const SAME_PACE := 0.05

## Closer than the first, everything moves on every frame and feet find the ground. Closer than
## the second, bodies move on every second frame, and beyond it on every fourth, with no shadow.
const NEAR := 25.0
const FAR := 60.0
const FRAMES := {0: 1, 1: 2, 2: 4}

## Gestures that take two.
const FOR_TWO: Array[String] = ["argue", "hug", "hold_hands", "propose", "kiss"]

## Who they are, as in Looks.of().
var who: Dictionary
var is_seated := false

var _people: People
var _body: Node3D
var _bones: Skeleton3D
var _player: AnimationPlayer
var _meshes: Array[Node]
var _start: float
var _word := ""
var _item := ""
var _hook: Node3D  # holds the item in their arms
var _gesture := ""
var _seen_gesture := ""
var _gesture_left := 0.0
var _paced := 0.0  # the speed that their steps are set to
var _changed_for := 0.0  # seconds since the last new movement
var _ground := Callable()
var _is_on_ground := false
var _detail := 0
var _waiting := 0.0
var _frame := 0


func _init(id: String, looks: Dictionary, people: People) -> void:
	who = looks
	_people = people
	var moves := people.moves
	if HOLD not in moves.data:
		moves.data[HOLD] = moves.data[Moves.QUIET].merged({"based": CARRY, "with": "load"}, true)
	_start = id.hash() % 100 / 100.0
	# With every part they may ever show, so that a new tool is no new body.
	var all := {}
	for word: String in moves.data:
		for part in _parts_for(word):
			all[part] = true
	var wears := {"wears": all.keys(), "doing": Moves.QUIET, "start": _start}
	_body = people.place(self, who.merged(wears, true), Vector3.ZERO)
	_bones = People.skeleton(_body)
	_player = _body.get_node(Moves.PLAYER)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_bones.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_meshes = _body.find_children("*", "MeshInstance3D", true, false)
	_frame = id.hash() % 4  # so that far people don't all move on the same frame
	_play(Moves.QUIET, "")


## `doing` and `carrying` are the sim's words, "" for none, and `speed` is in metres a second.
func act(doing: String, carrying: String, speed: float) -> void:
	var is_moving := speed > 0.0
	var has_load := not carrying.is_empty() or doing == CARRY
	var word := doing
	if is_moving:
		var is_travel := doing in TRAVELS and doing in _people.moves.data
		word = CARRY if has_load else doing if is_travel else WALK
	elif doing.is_empty() or doing in TRAVELS:
		word = HOLD if has_load else Moves.QUIET
	elif not _gesture.is_empty():
		word = _gesture
	if is_moving:
		stop_gesture()
	word = _people.moves.known(word)
	var item := carrying if word in [CARRY, HOLD] else ""
	if word != _word or item != _item:
		_play(word, item)
		_paced = 0.0
	if is_moving and absf(speed - _paced) > _paced * SAME_PACE:
		_paced = speed
		_people.moves.pace(_body, word, who["size"], speed)


## The sim's `gesture`, which it sends for a while: it's played once. It has to wait for free
## hands and standing feet, and one without a movement is left out.
func gesture(word: String) -> void:
	if word == _seen_gesture:
		return
	if word.is_empty() or word not in _people.moves.data:
		if not word.is_empty():
			_people.moves.known(word)  # says so in the log
		_seen_gesture = word
		stop_gesture()
	elif _word not in [WALK, CARRY, HOLD] and _people.moves.data[_word].get("stands", true):
		_seen_gesture = word
		_gesture = word
		_gesture_left = _people.moves.data[word]["seconds"]


func stop_gesture() -> void:
	_gesture = ""


func needs_partner() -> bool:
	return _gesture in FOR_TWO


## The movement they're in, and what's in their hands, for tests.
func word() -> String:
	return _word


func item() -> String:
	return _item


func is_showing(part: String) -> bool:
	return _meshes.any(
		func(mesh: MeshInstance3D) -> bool: return mesh.visible and mesh.name.left(-5) == part
	)


## How far from the middle of what they work at they stand, or -1 for a movement that isn't
## work at something.
func away(doing: String) -> float:
	return _people.moves.data.get(doing, {}).get("away", -1.0) * Poser.size_of(_bones)


## A function that gives the ground's height at x and z.
func stand_on(ground: Callable) -> void:
	if ground != _ground:
		_ground = ground
		_is_on_ground = false


## `distance` is how far the camera is, and INF for somebody it can't see.
func advance(delta: float, distance: float) -> void:
	_changed_for += delta
	_gesture_left -= delta
	if _gesture_left <= 0.0:
		stop_gesture()
	_waiting += delta
	if distance == INF:
		return
	_set_detail(0 if distance < NEAR else 1 if distance < FAR else 2)
	_find_ground()
	_frame += 1
	if _frame % FRAMES[_detail] == 0:
		_player.advance(_waiting)
		_bones.advance(_waiting)
		_waiting = 0.0


func _play(word: String, item: String) -> void:
	if word != _word:
		_changed_for = 0.0
		_is_on_ground = false
		is_seated = _people.moves.data[word]["based"] == "sit"
		_people.moves.play(_body, word, who["size"], _start, false, 0.0)
	_word = word
	_item = item
	var shown := _parts_for(word, item)
	for mesh: MeshInstance3D in _meshes:
		mesh.visible = mesh.name.left(-5) in shown
	if _hook != null:
		_hook.queue_free()
		_hook = null
	if not item.is_empty() and _has_model(item):
		var thing: Dictionary = {"model": item, "parts": ["carried"]}
		_hook = _people.give(_body, "item", ITEM_MODELS.get(item, thing))


## The parts they show. With an item in their arms there's nothing in their hands, and an old
## person without a trade walks with a stick.
func _parts_for(word: String, item := "") -> Array[String]:
	var now := who.merged({"doing": word})
	if not item.is_empty() and _has_model(item):
		now["with"] = "none"
	elif word == WALK and who["size"] == "elder" and who["trade"] not in _people.data["trades"]:
		now["with"] = "stick"
	return _people.parts(now)


static func _has_model(item: String) -> bool:
	var name: String = ITEM_MODELS.get(item, {"model": item})["model"]
	return ResourceLoader.exists("res://models/medieval/%s.glb" % name)


func _set_detail(detail: int) -> void:
	if detail == _detail:
		return
	_detail = detail
	_is_on_ground = false
	var casts := (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if detail < 2
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for mesh: MeshInstance3D in _meshes:
		mesh.cast_shadow = casts


## Close by, each foot finds the ground. The kit stops that for whoever sits, and it has to be
## asked for again once they're up.
func _find_ground() -> void:
	if _is_on_ground or _changed_for < Moves.SLOW_BLEND:
		return
	_is_on_ground = true
	var is_wanted := _detail == 0 and not is_seated
	_people.moves.stand_on(_body, _ground if is_wanted else Callable())
