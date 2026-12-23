extends RefCounted
## From where one sees the village (#555): the app opens where it was left, or else close to the
## well. It also goes back there, and along with somebody.

const Arrival := preload("res://client/arrival.gd")
const FlyCamera := preload("res://client/fly_camera.gd")
const ViewModel := preload("res://client/view_model.gd")

const WELL := "well"
const WRECK := "wreck"
const HOUSE := "house"

## Where the camera was left the last time, for this server. The identity for nowhere.
var left_at := Transform3D.IDENTITY

var _camera: FlyCamera
var _model: ViewModel
var _buildings: Callable  # () -> Array[AABB], the room of everything high
var _trees: Callable  # () -> Array of Vector2
var _single_trees: Callable  # the same for those that come a moment later
var _world := ""  # the one that it has arrived in


func _init(
	camera: FlyCamera,
	model: ViewModel,
	buildings: Callable,
	trees: Callable,
	single_trees: Callable
) -> void:
	_camera = camera
	_model = model
	_buildings = buildings
	_trees = trees
	_single_trees = single_trees


## Once a frame. The first time that a world is there, the camera arrives in it.
func arrive() -> void:
	if _model.tick < 0 or _model.places.is_empty():
		return
	_camera.radius = _model.island_radius
	if _world == _name_of_world() and not _is_in_a_tree():
		return
	_world = _name_of_world()
	var left := left_at
	left_at = Transform3D.IDENTITY
	var is_known := left != Transform3D.IDENTITY
	if is_known and Arrival.is_free(left.origin, _buildings.call(), _trees.call()):
		_camera.arrive_at(left)
	else:
		_camera.arrive_at(village())


## At the wreck until the first house stands. Then close to the well, or to the middle of
## everything when there's none.
func village() -> Transform3D:
	var middle := Vector2.ZERO
	var wrecks := _model.places.filter(func(one: Dictionary) -> bool: return one["id"] == WRECK)
	if not wrecks.is_empty() and not _has_houses():
		var at := Vector2(wrecks[0]["x"], wrecks[0]["z"])
		return Arrival.wreck_view(at, _buildings.call(), _trees.call(), _model.hills.height_at)
	for place: Dictionary in _model.places:
		if place["id"] == WELL:
			middle = Vector2(place["x"], place["z"])
			break
		middle += Vector2(place["x"], place["z"]) / _model.places.size()
	return Arrival.view(middle, _buildings.call(), _trees.call(), _model.hills.height_at)


func _has_houses() -> bool:
	return _model.places.any(
		func(place: Dictionary) -> bool: return place.get("building", "") == HOUSE
	)


func go_home() -> void:
	_camera.glide_to(village())
	_camera.was_moved = true


## Glides to somebody, or to the house that they're in, and stays there. `room` is where they are
## and how much space that takes. Whoever walks on meanwhile is still in the picture.
func go_to(room: AABB, id: String, bodies: Dictionary) -> void:
	var spot := room.get_center()
	spot.y = room.position.y + minf(room.size.y / 2.0, FlyCamera.FACE)
	var back := FlyCamera.BESIDE + maxf(room.size.x, room.size.z)
	var up := FlyCamera.ABOVE + room.size.y / 2.0
	var from := _camera.position - spot
	var way := atan2(from.x, from.z)
	var best := Transform3D.IDENTITY
	for i in Arrival.WAYS:
		# From where he is already, or else a little to one side or the other.
		var turn := ceilf(i / 2.0) * (1.0 if i % 2 else -1.0) * TAU / Arrival.WAYS
		var out := Vector3(sin(way + turn), 0.0, cos(way + turn)) * back + Vector3.UP * up
		var there := Transform3D(Basis.looking_at(-out), spot + out)
		if i == 0:
			best = there
		if Arrival.is_free(there.origin, _buildings.call(), _trees.call()):
			best = there
			break
	_camera.glide_to(best, _feet_of.bind(id, bodies))
	_camera.was_moved = true


## Glides to somebody and goes along with them, or does it once they've come out. `bodies` is
## who's drawn.
func follow(id: String, bodies: Dictionary) -> void:
	_camera.follow(_feet_of.bind(id, bodies))


## He looks at somebody else now.
func stop_waiting() -> void:
	_camera.stop_waiting()


static func _feet_of(id: String, bodies: Dictionary) -> Vector3:
	return bodies[id].position if id in bodies and bodies[id].visible else Vector3.INF


## Where the camera is, to open there next time. The identity before it has arrived.
func now() -> Transform3D:
	return Transform3D.IDENTITY if _world.is_empty() else _camera.transform


## An older sim doesn't say which world it is.
func _name_of_world() -> String:
	return "world " + _model.world_id


## Single trees come a moment later than everything else, and one may stand just there.
func _is_in_a_tree() -> bool:
	var none: Array[AABB] = []
	return (
		not _camera.was_moved and not Arrival.is_free(_camera.position, none, _single_trees.call())
	)
