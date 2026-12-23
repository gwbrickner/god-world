extends Node3D
## What the god does, as people see it (#509): the light of a blessing and the small lights that
## stay, somebody getting well, a dream over a roof, and an omen. All of it is the artist's
## (look/blessing.gd, glimmer.gd, healing.gd, dream.gd). This says where and how long.
##
## After connecting only what's still there shows, and nothing arrives again. All of it goes by
## real seconds, so in fast speed there's none.

const Blessing := preload("res://client/look/blessing.gd")
const Dream := preload("res://client/look/dream.gd")
const Glimmer := preload("res://client/look/glimmer.gd")
const Healing := preload("res://client/look/healing.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const ViewModel := preload("res://client/view_model.gd")

## How high the light on a field or on something flat is, in metres.
const LOW := 0.9
const GLIMMERS := 0.8
const PERSON := 1.1
## A dream hangs beside the chimney, which stands in the middle or at an end of the ridge: a share
## of the roof's length, and how much lower than the top of the chimney.
const BESIDE := 0.22
const BELOW_CHIMNEY := 0.6

var _library: ModelLibrary
var _glimmers: Dictionary[String, Glimmer] = {}  # place id -> what stays there
var _dreams: Dictionary[String, Dream] = {}  # the id of the house -> the dream over it
var _visit := -1
var _snapshot := -1
var _was_fast := false


func use_library(library: ModelLibrary) -> void:
	_library = library
	for look: Node in _glimmers.values() + _dreams.values():
		look.queue_free()
	_glimmers.clear()
	_dreams.clear()
	_visit = -1


## Once for each snapshot. `shape_of` gives what's drawn for a place, or null, and `box_of` the
## room it takes on the island.
func show_all(model: ViewModel, shape_of: Callable, box_of: Callable) -> void:
	if model.tick < 0 or _snapshot == model.snapshot_version:
		return
	_snapshot = model.snapshot_version
	var is_fast := model.is_fast()
	var arrives := _visit == model.visit and not is_fast and not _was_fast
	_visit = model.visit
	_was_fast = is_fast
	_show_blessings({} if is_fast else model.blessed, arrives, shape_of, box_of)
	_show_dreams([] if is_fast else _houses_of(model), shape_of, box_of)


## Somebody gets well.
func heal(person: Node3D) -> void:
	person.add_child(Healing.new(_library.materials().palette, PERSON))


## The light from above, on a place that takes so much room.
func bless(shape: Node3D, box: AABB) -> void:
	var room := Vector3(box.size.x, maxf(box.size.y, LOW), box.size.z)
	var light := Blessing.new(_library.materials().palette, room)
	light.position = Vector3(box.get_center().x, shape.position.y, box.get_center().z)
	add_child(light)


func _show_blessings(
	blessed: Dictionary, arrives: bool, shape_of: Callable, box_of: Callable
) -> void:
	for id: String in _glimmers.keys():
		if id not in blessed:
			_glimmers[id].end()  # it fades and takes itself away
			_glimmers.erase(id)
	for id: String in blessed:
		var shape: Node3D = shape_of.call(id)
		if id in _glimmers or shape == null:
			continue
		var box: AABB = box_of.call(shape)
		var room := box.size
		var at := Vector3(box.get_center().x, shape.position.y, box.get_center().z)
		var palette := _library.materials().palette
		_glimmers[id] = Glimmer.new(palette, Vector3(room.x, GLIMMERS, room.z))
		_glimmers[id].position = at
		add_child(_glimmers[id])
		if arrives:
			bless(shape, box)


func _show_dreams(houses: Array, shape_of: Callable, box_of: Callable) -> void:
	for id: String in _dreams.keys():
		if id not in houses:
			_dreams[id].end()
			_dreams.erase(id)
	for id: String in houses:
		var shape: Node3D = shape_of.call(id)
		if id in _dreams or shape == null:
			continue
		var box: AABB = box_of.call(shape)
		var dream := Dream.new(_library.model_set(), _library.materials().palette)
		dream.position = box.get_center() + Vector3.RIGHT * box.size.x * BESIDE
		dream.position.y = box.end.y - BELOW_CHIMNEY
		_dreams[id] = dream
		add_child(dream)


## Where everybody who's dreaming lies: the place they're in, or else their home.
static func _houses_of(model: ViewModel) -> Array:
	var found := []
	for id: String in model.dreaming:
		var house := ""
		if id in model.villagers:
			house = model.villagers[id].place
		if house.is_empty():
			for home: String in model.homes:
				if id in model.homes[home].get("residents", []):
					house = home
		if not house.is_empty() and house not in found:
			found.append(house)
	return found
