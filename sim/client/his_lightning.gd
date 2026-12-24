extends Node3D
## His own lightning, when he uses "A sign of anger" or "Strike down" (#725). The sim says where it
## strikes, with `look` on what happened, whichever way he used his power. The look is the artist's
## (look/bolt.gd). Whoever dies of it is still there until its light goes out.

const Bolt := preload("res://client/look/bolt.gd")
const Crowd := preload("res://client/crowd.gd")
const Daylight := preload("res://client/daylight.gd")
const Materials := preload("res://client/look/materials.gd")
const Person := preload("res://client/person.gd")
const Sounds := preload("res://client/sounds.gd")
const ViewModel := preload("res://client/view_model.gd")

const LOOK := "lightning"
const STRUCK := "struck"
## Farther away than this nobody flinches, in metres.
const NEAR := 25.0
## A sign strikes beside somebody, and never on them, also when the app has them a step farther on.
const BESIDE := 1.9
## So many seconds after it hits they're gone, while its light is strong.
const GONE_AFTER := 0.12
## Nobody is held longer than this, if no lightning comes.
const HELD := 1.6
## An older one doesn't strike any more, in game minutes. It only leaves its mark.
const LATE := 3
const MARKS_EVERY := 10

## Where the ground is burnt, as Rect2 on the island, for as long as one sees it.
var scorched: Array[Rect2] = []

var _heard := 0
var _visit := -1
var _world := ""
var _strikes := {}  # "tick x z" -> [where, tick]
var _held: Dictionary[String, Array] = {}  # villager id -> [Person, seconds]
var _marked_at := -1
var _since := INF  # the last one, in seconds, for the camera
var _where := Vector3.ZERO


## Once a frame, before the crowd.
func go(
	delta: float,
	model: ViewModel,
	crowd: Crowd,
	daylight: Daylight,
	materials: Materials,
	sounds: Sounds,
	camera: Camera3D
) -> void:
	if _visit != model.visit:
		_visit = model.visit
		_heard = 0
	if _world != model.world_id:
		_world = model.world_id
		_strikes.clear()
		_marked_at = -1
	_hold_who_dies(delta, model, crowd)
	for entry: Dictionary in model.happenings.slice(_heard):
		if entry.get("look", "") == LOOK and "x" in entry:
			_strike(entry, model, crowd, daylight, materials, sounds, camera)
	_heard = model.happenings.size()
	if _marked_at < 0 or absi(model.tick - _marked_at) >= MARKS_EVERY:
		_mark(model, materials)
	_since += delta
	var off := Bolt.shake_at(_since, camera.position.distance_to(_where))
	camera.h_offset = off.x
	camera.v_offset = off.y


func _strike(
	entry: Dictionary,
	model: ViewModel,
	crowd: Crowd,
	daylight: Daylight,
	materials: Materials,
	sounds: Sounds,
	camera: Camera3D
) -> void:
	var key := "%s %s %s" % [entry["tick"], entry["x"], entry["z"]]
	if key in _strikes:
		return
	var spot := model.on_ground(_spot_of(entry, model, crowd))
	_strikes[key] = [spot, int(entry["tick"])]
	_marked_at = -1
	if model.is_fast() or model.tick - int(entry["tick"]) > LATE:
		return
	var bolt := Bolt.new(materials.palette, daylight.mood(), "%s %s" % [_world, key])
	bolt.position = spot
	bolt.struck.connect(
		func() -> void:
			_since = 0.0
			_where = spot
			sounds.thunder(spot, camera.global_position)
			crowd.flinch_at(spot, NEAR)
			for id in _held:
				_held[id][1] = HELD - GONE_AFTER
	)
	add_child(bolt)


## Where it hits, by where the app has them. The sim's spot may be some steps from that.
func _spot_of(entry: Dictionary, model: ViewModel, crowd: Crowd) -> Vector2:
	var spot := Vector2(entry["x"], entry["z"])
	for id: String in entry.get("villager_ids", []):
		if id in _held:
			var person: Person = _held[id][0]
			return Vector2(person.position.x, person.position.z)
		if id in model.villagers and id in crowd.bodies and crowd.bodies[id].visible:
			var feet: Vector3 = crowd.bodies[id].position
			var there := Vector2(feet.x, feet.z)
			if there.distance_to(spot) < BESIDE:
				var way := there.direction_to(spot)
				spot = there + (way if way != Vector2.ZERO else Vector2.RIGHT) * BESIDE
	return spot


## They're gone from the snapshot already, half a second before it hits.
func _hold_who_dies(delta: float, model: ViewModel, crowd: Crowd) -> void:
	for id: String in _held.keys():
		_held[id][1] += delta
		if _held[id][1] >= HELD or model.is_fast():
			(_held[id][0] as Person).queue_free()
			_held.erase(id)
	if model.is_fast():
		return
	for id: String in crowd.bodies.keys():
		if id not in model.villagers and _died_of_it(id, model):
			var person := crowd.release(id)
			if person != null:
				person.reparent(self)
				_held[id] = [person, 0.0]


static func _died_of_it(id: String, model: ViewModel) -> bool:
	var died: Variant = model.people.get(id, {}).get("died")
	return died is Dictionary and died.get("cause", "") == STRUCK


## The burnt grass fades within a day.
func _mark(model: ViewModel, materials: Materials) -> void:
	_marked_at = model.tick
	var marks: Array[Vector4] = []
	var now: Array[Rect2] = []
	for key: String in _strikes.keys():
		var minutes := float(model.tick - _strikes[key][1])
		if minutes >= Bolt.SCORCH_MINUTES:
			_strikes.erase(key)
			continue
		var at: Vector3 = _strikes[key][0]
		marks.append(Bolt.mark(at, maxf(minutes, 0.0)))
		now.append(Rect2(at.x, at.z, 0.0, 0.0).grow(Bolt.SCORCH))
	scorched = now
	materials.scorch(marks)
