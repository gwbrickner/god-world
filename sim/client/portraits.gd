extends Node
## Small round pictures of villagers, from their own models, for the windows. Each is taken once,
## and again when somebody looks different. Without the kit there are none, and a ring stays
## empty, with the sky in it.

const Cozy := preload("res://client/cozy.gd")
const Frames := preload("res://client/look/frames.gd")
const IslandView := preload("res://client/island_view.gd")
const Looks := preload("res://client/looks.gd")
const Person := preload("res://client/person.gd")
const Portrait := preload("res://client/look/portrait.gd")

var _view: IslandView
var _studio: Portrait
var _faces: Dictionary[String, Texture2D] = {}  # by villager id
var _looks := {}  # villager id -> what they looked like then


func _init(view: IslandView) -> void:
	_view = view


## Their face in its wooden ring, `wide` pixels wide. The picture comes a few frames later.
func face(id: String, wide: float) -> Control:
	var ring := Frames.face(_faces.get(id, Frames.part("behind")), wide)
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.call_deferred(ring, id)
	return ring


func _fill(ring: Control, id: String) -> void:
	var person := _view.bodies.get(id) as Person
	if person == null:
		return
	if _looks.get(id) != person.who:
		_looks[id] = person.who
		if _studio == null:
			_studio = Portrait.new(_view.palette())
			add_child(_studio)
		var kit := _view.kit()
		var who := person.who.duplicate()
		if who["size"] == Looks.ELDER:
			who["with"] = "none"  # they no longer have the tool of their trade
		var model := kit.place(_studio.stage, who, Vector3.ZERO)
		var taken: Texture2D = await _studio.take(model, person.who["size"])
		_faces[id] = taken
	while id not in _faces:
		await get_tree().process_frame  # somebody else has asked for it already
	if is_instance_valid(ring):
		(ring.get_child(0) as TextureRect).texture = _faces[id]
