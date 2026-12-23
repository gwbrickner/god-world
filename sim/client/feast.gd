extends Node3D
## What comes out for a wedding or a funeral (#470): the artist's arch, benches, garlands, flowers
## and candles (look/big_days.gd), where there's room for them. They come up softly and go again.

const BigDay := preload("res://client/look/big_days.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Workplaces := preload("res://client/workplaces.gd")

const WEDDING := "wedding"
## For a square that has got narrow: no benches, and the guests stand.
const SMALL_WEDDING := "small_wedding"
const FUNERAL := "funeral"
const ARCH := "flower_arch"
const BENCH := "long_bench"
const COUPLE: Array[String] = ["couple", "couple_2"]
const SEATS: Array[String] = ["seat", "seat_2", "seat_3"]
const STAND := "stand"
const SIT := "sit"
const BENCH_HEIGHT := 0.42
const AROUND_A_GRAVE := 3.2

## Where more guests can stand at a big wedding, beside the benches and behind them, seen from the
## well. The small one has its own places in big_days.json.
const MORE_PLACES: Array[Vector2] = [
	Vector2(-3.2, 4.7),
	Vector2(3.2, 4.7),
	Vector2(-3.2, 5.6),
	Vector2(3.2, 5.6),
	Vector2(-3.2, 6.5),
	Vector2(3.2, 6.5),
	Vector2(0.0, 7.9),
	Vector2(-0.8, 7.9),
	Vector2(0.8, 7.9),
	Vector2(-1.6, 7.9),
	Vector2(1.6, 7.9),
]

## Which ways a wedding is tried around the well, and how far apart the spots are that must be free.
const WAYS := 24
const GRID := 0.8
## How long everything takes to come up or to go, in seconds, and one thing after the other.
const RISES := 1.6
const ONE_BY_ONE := 0.25

## What big_days.json says, for the day that's asked for.
static var _days := {}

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
	var count: int = about(day)["things"].size()
	for i in _all.get_child_count():
		var one := _all.get_child(i) as Node3D
		(_things if i < count else _strings).append(one)
	if not at_once:
		_grow(true)


static func about(which: String) -> Dictionary:
	if _days.is_empty():
		_days = JSON.parse_string(FileAccess.get_file_as_string(BigDay.FILE))
	return _days[which]


## The ground that a wedding needs, seen from the well.
static func room_of(which: String) -> Rect2:
	var room: Array = about(which)["room"]
	return Rect2(room[0], room[1], room[2], room[3])


## The wedding that finds room around the well and which way it looks, in degrees: [day, turn]. The
## big one if there's any side for it, then the small one, and [] if there's none for either.
## `is_free` says whether a spot on the island has nothing built on it.
static func wedding_for(middle: Vector2, is_free: Callable) -> Array:
	for which: String in [WEDDING, SMALL_WEDDING]:
		for i in WAYS:
			var turn := TAU * i / WAYS
			if _has_room(room_of(which), middle, turn, is_free):
				return [which, rad_to_deg(turn)]
	return []


static func _has_room(room: Rect2, middle: Vector2, turn: float, is_free: Callable) -> bool:
	var steps := (room.size / GRID).ceil()
	for x in int(steps.x) + 1:
		for z in int(steps.y) + 1:
			var at := room.position + room.size * Vector2(x, z) / steps
			# Turned like a node: from z to x.
			if not is_free.call(middle + at.rotated(-turn)):
				return false
	return true


func is_wedding() -> bool:
	return day in [WEDDING, SMALL_WEDDING]


## Whether something at a spot on the island would stand in the middle of a wedding, or among the
## people around a grave.
func covers(spot: Vector2) -> bool:
	if day == FUNERAL:
		return spot.distance_to(Vector2(_all.position.x, _all.position.z)) < AROUND_A_GRAVE
	var at := _all.transform.affine_inverse() * Vector3(spot.x, 0.0, spot.y)
	return room_of(day).grow(0.5).has_point(Vector2(at.x, at.z))


## Where everybody has their place at a wedding: the couple under the arch, and the `guests` on the
## benches, then beside and behind them. Whoever is left has none and stays where they are.
## Villager id -> Workplaces.Stand.
func places(couple: Array, guests: Array) -> Dictionary:
	var found := {}
	if not is_wedding():
		return found
	var left := guests.duplicate()
	var arch := Vector2.ZERO
	for i in _things.size():
		var thing: Array = about(day)["things"][i]
		if thing[0] == ARCH:
			arch = Vector2(thing[1][0], thing[1][1])
			for k in mini(couple.size(), COUPLE.size()):
				found[couple[k]] = _stand(i, COUPLE[k], STAND)
		elif thing[0] == BENCH:
			for seat in SEATS:
				if not left.is_empty():
					found[left.pop_front()] = _stand(i, seat, SIT)
	for spot in _standing_places():
		if left.is_empty():
			break
		var there := _all.transform * Vector3(spot.x, 0.0, spot.y)
		var way := _all.transform * Vector3(arch.x, 0.0, arch.y) - there
		var stand := Workplaces.Stand.new()
		stand.at = Vector2(there.x, there.z)
		stand.facing = atan2(way.x, way.z)
		found[left.pop_front()] = stand
	return found


func _standing_places() -> Array[Vector2]:
	var found: Array[Vector2] = []
	for spot: Array in about(day).get("stands", []):
		found.append(Vector2(spot[0], spot[1]))
	if day == WEDDING and found.is_empty():
		found = MORE_PLACES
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
