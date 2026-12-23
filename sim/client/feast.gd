extends Node3D
## What comes out for a wedding or a funeral (#470): the artist's arch, benches, garlands, flowers
## and candles (look/big_days.gd), where there's room for them. They come up softly and go again.

const BigDay := preload("res://client/look/big_days.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Workplaces := preload("res://client/workplaces.gd")

const WEDDING := "wedding"
const FUNERAL := "funeral"
const ARCH := "flower_arch"
const BENCH := "long_bench"
const COUPLE: Array[String] = ["couple", "couple_2"]
const SEATS: Array[String] = ["seat", "seat_2", "seat_3"]
const STAND := "stand"
const SIT := "sit"
const BENCH_HEIGHT := 0.42
const AROUND_A_GRAVE := 3.2

## The ground that a wedding needs, seen from the well, and which ways it's tried.
const ROOM := Rect2(-5.0, 2.6, 10.0, 5.6)
const WAYS := 24
const GRID := 1.0
## How long everything takes to come up or to go, in seconds, and one thing after the other.
const RISES := 1.6
const ONE_BY_ONE := 0.25

var day := ""

var _look: BigDay
var _all: Node3D
var _things: Array[Node3D] = []
var _strings: Array[Node3D] = []
var _tween: Tween


## `at_once` is for somebody who comes when it's all there already. `turn` is in degrees.
func _init(
	which: String,
	library: ModelLibrary,
	middle: Vector3,
	height_at: Callable,
	turn: float,
	at_once: bool
) -> void:
	day = which
	_look = BigDay.new(library.model_set())
	_all = _look.put_up(self, day, middle, height_at, turn)
	var count: int = _look.data[day]["things"].size()
	for i in _all.get_child_count():
		var one := _all.get_child(i) as Node3D
		(_things if i < count else _strings).append(one)
	if not at_once:
		_grow(true)


## Which way a wedding looks from the well, in degrees, or NAN if there's no room on any side.
## `is_free` says whether a spot on the island has nothing built on it.
static func turn_for(middle: Vector2, is_free: Callable) -> float:
	for i in WAYS:
		var turn := TAU * i / WAYS
		if _has_room(middle, turn, is_free):
			return rad_to_deg(turn)
	return NAN


static func _has_room(middle: Vector2, turn: float, is_free: Callable) -> bool:
	for x in int(ROOM.size.x / GRID) + 1:
		for z in ceili(ROOM.size.y / GRID) + 1:
			var at := ROOM.position + Vector2(x, z) * GRID
			# Turned like a node: from z to x.
			if not is_free.call(middle + at.rotated(-turn)):
				return false
	return true


## Whether something at a spot on the island would stand in the middle of a wedding, or among the
## people around a grave.
func covers(spot: Vector2) -> bool:
	if day == FUNERAL:
		return spot.distance_to(Vector2(_all.position.x, _all.position.z)) < AROUND_A_GRAVE
	var at := _all.transform.affine_inverse() * Vector3(spot.x, 0.0, spot.y)
	return ROOM.grow(0.5).has_point(Vector2(at.x, at.z))


## Where everybody has their place at a wedding: the couple under the arch, and as many `guests`
## as there are seats on the benches. Villager id -> Workplaces.Stand.
func places(couple: Array, guests: Array) -> Dictionary:
	var found := {}
	if day != WEDDING:
		return found
	var left := guests.duplicate()
	for i in _things.size():
		var kind: String = _look.data[day]["things"][i][0]
		if kind == ARCH:
			for k in mini(couple.size(), COUPLE.size()):
				found[couple[k]] = _stand(i, COUPLE[k], STAND)
		elif kind == BENCH:
			for seat in SEATS:
				if not left.is_empty():
					found[left.pop_front()] = _stand(i, seat, SIT)
	return found


func _stand(thing: int, spot_name: String, doing: String) -> Workplaces.Stand:
	# While they come up they're still small, so the spots are worked out from the whole ones.
	var mark := _things[thing].find_child(spot_name, true, false) as Node3D
	var there := Transform3D(_things[thing].basis.orthonormalized(), _things[thing].position)
	var inside := Transform3D.IDENTITY
	while mark != _things[thing]:
		inside = mark.transform * inside
		mark = mark.get_parent()
	var place := _all.transform * there * inside
	var stand := Workplaces.Stand.new()
	stand.at = Vector2(place.origin.x, place.origin.z)
	stand.level = place.origin.y
	stand.facing = place.basis.get_euler().y
	stand.doing = doing
	stand.seat = BENCH_HEIGHT if doing == SIT else 0.0
	return stand


## Takes it all down, and itself away.
func take_down(at_once: bool) -> void:
	if at_once or not is_inside_tree():
		queue_free()
	else:
		_grow(false)


func _grow(is_up: bool) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel()
	for i in _things.size():
		var small := Vector3.ONE * 0.01
		if is_up:
			_things[i].scale = small
		(
			_tween
			. tween_property(_things[i], "scale", Vector3.ONE if is_up else small, RISES)
			. set_trans(Tween.TRANS_BACK if is_up else Tween.TRANS_CUBIC)
			. set_ease(Tween.EASE_OUT if is_up else Tween.EASE_IN)
			. set_delay(i * ONE_BY_ONE)
		)
	# Garlands hang on what stands, so they come last and go first.
	for string in _strings:
		string.visible = false
	if is_up:
		_tween.chain().tween_callback(_hang_up)
	else:
		_tween.chain().tween_callback(queue_free)


func _hang_up() -> void:
	for string in _strings:
		string.visible = true
