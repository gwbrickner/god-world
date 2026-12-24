extends Node3D
## One villager as the artist made them (look/people.gd), moving. They're told what to do and
## how fast they go, and this picks the movement, what's in their hands, and how much of it is
## worth working out for somebody that far away.

const Gestures := preload("res://client/look/gestures.gd")
const Moves := preload("res://client/look/moves.gd")
const People := preload("res://client/look/people.gd")
const Person := preload("res://client/person.gd")
const Wardrobe := preload("res://client/wardrobe.gd")
const Poser := preload("res://client/look/poser.gd")

## Movements that only make sense while somebody gets ahead.
const TRAVELS: Array[String] = [
	"walk",
	"carry",
	"run",
	"lead_animal",
	"walk_cane",
	"limp",
	"walk_tired",
	"walk_grumpy",
	PULL,
]
const WALK := "walk"
const RUN := "run"
const PULL := "pull"  # the cart, a word of the app
const CARRY := "carry"
## Standing with something in both arms: the quiet `stand`, with the arms of `carry`.
const HOLD := "hold_still"
const HOE := "hoe"  # the ground of a field that's being made
## Whoever fetched water carries a bucket, which is no item of the sim's.
const FETCH_WATER := "fetch_water"
const BUCKET := "bucket"
const WREATH := {"model": "wreath"}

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

## Who they are, as in Looks.of().
var who: Dictionary
var is_seated := false
## Whether the camera saw them in the last frame. Nobody else moves, to save the time.
var is_seen := false
## How fast they go about it, as a share (rhythm.gd).
var tempo := 1.0
## Whether they show nothing of what they carry, and no tool.
var has_empty_hands := false
## The kit's model of them, for what the artist's own scripts do with it.
var model: Node3D

var _dressed: Dictionary  # the same, in clothes for the weather

var _people: People
var _wardrobe: Wardrobe
var _body: Node3D
var _bones: Skeleton3D
var _player: AnimationPlayer
var _meshes: Array[Node]
var _start: float
var _word := ""
var _item := ""
var _came_empty := false
var _seat := 0.0
var _has_water := false
var _wreath: Node3D
var _hook: Node3D  # holds the item in their arms
var _seen_gesture := ""
var _stance := []  # the one they hold, and with whom
var _paced := 0.0  # the speed that their steps are set to
var _gait := WALK
var _top_speeds := {}  # movement -> metres a second
var _changed_for := 0.0  # seconds since the last new movement
var _ground := Callable()
var _is_on_ground := false
var _detail := 0
var _waiting := 0.0
var _frame := 0


func _init(id: String, looks: Dictionary, people: People, wardrobe: Wardrobe) -> void:
	who = looks
	_dressed = looks
	_wardrobe = wardrobe
	_people = people
	var moves := people.moves
	if HOLD not in moves.data:
		moves.data[HOLD] = moves.data[Moves.QUIET].merged({"based": CARRY, "with": "load"}, true)
	if HOE not in moves.data and "dig" in moves.data:
		moves.data[HOE] = moves.data["dig"].merged({"with": HOE}, true)  # the same swing
	_start = id.hash() % 100 / 100.0
	_body = people.place(self, who.merged({"doing": Moves.QUIET, "start": _start}), Vector3.ZERO)
	model = _body
	_bones = People.skeleton(_body)
	_player = _body.get_node(Moves.PLAYER)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_bones.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_meshes = _body.find_children("*", "MeshInstance3D", true, false)
	_frame = id.hash() % 4  # so that far people don't all move on the same frame
	_play(Moves.QUIET, "")


## In clothes for the season and the weather. An older sim says nothing about the weather.
## `cloak` has the colours of the patches on the one that was handed down to them, the oldest
## first, and nothing if they don't wear one today.
func dress(season: String, weather: String, has_wreath := false, cloak := []) -> void:
	var looks := who.merged({"wreath": WREATH}) if has_wreath else who
	if not cloak.is_empty():
		looks = looks.merged({"cloak": cloak})
	var now := _people.dressed(looks, season, weather)
	if has_wreath and "wreath" not in now:  # a hood hides it, but not on their own wedding
		now.merge({"wreath": WREATH, "hat": ""}, true)
	if now != _dressed:
		_dressed = now
		_play(_word, _item)
	if ("wreath" in now) == (_wreath != null):
		return
	if _wreath != null:
		_wreath.free()
		_wreath = null
	else:
		_wreath = _people.give(_body, "wreath", WREATH)


## `doing` and `carrying` are the sim's words, "" for none, and `speed` is in metres a second.
## `seat` is how high they sit, for those who do.
func act(doing: String, carrying: String, speed: float, seat := 0.0) -> void:
	if has_empty_hands:
		carrying = ""
		doing = WALK if doing == CARRY else doing
	var is_moving := speed > 0.0
	var has_load := not carrying.is_empty() or doing == CARRY
	var word := doing
	if is_moving:
		word = CARRY if has_load else _own_walk(doing)
	elif doing.is_empty() or doing in TRAVELS:
		word = HOLD if has_load else Moves.QUIET
	word = _people.moves.known(word)
	var item := carrying if word in [CARRY, HOLD] else ""
	if word != _word or item != _item or has_empty_hands != _came_empty:
		_seat = seat
		_came_empty = has_empty_hands
		_play(word, item)
		_paced = 0.0
	if is_moving and absf(speed - _paced) > _paced * SAME_PACE:
		_paced = speed
		_people.moves.pace(_body, word, who["size"], speed)


## What moves.json says about a movement.
func move_data(word: String) -> Dictionary:
	return _people.moves.data[word]


## Where in it they are, from 0 to 1.
func moment() -> float:
	var length := _player.current_animation_length if _player.is_playing() else 0.0
	return _player.current_animation_position / length if length > 0.0 else 0.0


## How they go when there's nothing else about it: they walk, or run if they `may_run`. Returns
## how fast that is at most, in metres a second.
func set_gait(doing: String, carrying: String, may_run: bool) -> float:
	var can_run: bool = RUN in _people.moves.data and who["size"] != "elder"
	_gait = RUN if may_run and can_run else WALK
	if not has_empty_hands and (not carrying.is_empty() or doing == CARRY):
		return _top_speed(CARRY)
	return _top_speed(_own_walk(doing))


## The sim's own word for how they go, like `limp`, or else the plain one.
func _own_walk(doing: String) -> String:
	var is_own: bool = doing in TRAVELS and doing not in [WALK, RUN, CARRY]
	return doing if is_own and doing in _people.moves.data else _gait


func _top_speed(word: String) -> float:
	if word not in _top_speeds:
		var seconds: float = _people.moves.data[word]["seconds"]
		_top_speeds[word] = _people.moves.metres(_body, word, who["size"]) / seconds * Moves.FASTEST
	return _top_speeds[word]


## The sim sends the same `gesture` for a few minutes, and it's played once, on top of what they
## do. `other` is who they do it with. An unknown one does nothing.
func gesture(word: String, other: Person = null) -> void:
	if word == _seen_gesture:
		return
	_seen_gesture = word
	if not word.is_empty():
		var with: Node3D = null if other == null else other._body
		_people.gestures.play(_body, word, who["size"], with)


func stop_gesture() -> void:
	_people.gestures.stop(_body)


## How they stand with somebody for as long as it's so, on top of what they do. "" lets go of it.
func hold(stance: String, other: Person = null) -> void:
	var now := [stance, other]
	if now != _stance:
		_stance = now
		_people.stances.hold(_body, stance, null if other == null else other._body)


## For two people who hold a stance: how far from each other, in metres, and how far each turns
## from the other one's face, in radians.
func together(stance: String, other: Person) -> Array[float]:
	var open: float = _people.stances.data[stance].get("turn", 0.0)
	return [_people.stances.apart(stance, _body, other._body), deg_to_rad(open)]


## Once, because of something that happened, and not because the sim says so.
func react(gesture_word: String) -> void:
	_people.gestures.play(_body, gesture_word, who["size"])


func takes_two(word: String) -> bool:
	return "pair" in _people.gestures.data.get(word, {})


## Whether a gesture takes two who are close together, and these two may do it.
func is_for_two(word: String, other: Person) -> bool:
	var about: Dictionary = _people.gestures.data.get(word, {})
	var are_grown := Gestures.is_grown(_body) and Gestures.is_grown(other._body)
	return takes_two(word) and (are_grown or not about.get("grown", false))


## Where the two of them stand for it, and which way they look: [[place, turn], [place, turn]].
func places_for(word: String, other: Person) -> Array:
	return _people.gestures.places(word, self, other)


## How long a gesture takes, in seconds.
func seconds_of(word: String) -> float:
	return _people.gestures.data[word]["seconds"]


## The movement they're in, and what's in their hands, for sounds and tests.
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
	_waiting += delta * tempo
	is_seen = distance != INF
	if not is_seen:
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
		_people.moves.play(_body, word, who["size"], _start, false, _seat)
	_has_water = word == FETCH_WATER or _has_water and word in [CARRY, HOLD]
	_word = word
	_item = item
	var shown := _parts_for(word, item)
	var missing := {}
	for part in shown:
		missing[part] = true
	for mesh: MeshInstance3D in _meshes:
		mesh.visible = mesh.name.left(-5) in shown
		missing.erase(mesh.name.left(-5))
	for part: String in missing:
		_meshes.append_array(_wardrobe.put_on(_bones, who["size"], part, _meshes))
	if _dressed.has("cloak"):
		_people.sew_on(_meshes, _dressed)
	if _hook != null:
		_hook.free()  # at once, because gestures ask whether hands are full
		_hook = null
	if not item.is_empty() and _has_model(item):
		var thing: Dictionary = {"model": item, "parts": ["carried"]}
		_hook = _people.give(_body, "item", ITEM_MODELS.get(item, thing))


## The parts they show. With an item in their arms there's nothing in their hands, and an old
## person walks with a stick. They keep the hat of their trade, but not its tool.
func _parts_for(word: String, item := "") -> Array[String]:
	var now := _dressed.merged({"doing": word})
	if not item.is_empty() and _has_model(item):
		now["with"] = "none"
	elif word in [CARRY, HOLD] and _has_water:
		now["with"] = BUCKET
	elif word == WALK and who["size"] == "elder":
		now["with"] = "stick"
	elif has_empty_hands:
		now["with"] = "none"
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
