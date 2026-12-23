extends Node3D
## The god's gifts that still lie about (#509), as the snapshot has them. A new one comes down
## from the sky. When people have carried it all away, it's gone.

## One begins to come down there.
signal fell(spot: Vector3)

const Landing := preload("res://client/look/landing.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Names := preload("res://client/names.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

## The same thing always comes in the same one.
const KINDS: Array[String] = ["gift_crate", "gift_sack", "gift_bundle"]
const OPEN := "open"
const CLOSED := "closed"
const BOX := Vector3(0.7, 0.5, 0.7)
const LABEL_AT := 1.0
## This close to the mouse, a gift says what's in it: a share of the window's height.
const NEAR_MOUSE := 0.05
const PERSON := Vector3(0.7, 1.2, 0.7)

var shapes: Dictionary[String, Node3D] = {}  # by gift id. The first child is the label.

var _drawn := []
var _drawn_visit := -1


func show_gifts(model: ViewModel, library: ModelLibrary) -> void:
	if model.tick < 0:
		return  # nothing is known yet
	# What lay there before this PC was looking doesn't fall down now.
	var is_first := _drawn_visit != model.visit
	if not is_first and _drawn == model.gifts:
		return
	_drawn_visit = model.visit
	_drawn = model.gifts
	var there := {}
	for gift: Dictionary in model.gifts:
		there[gift["id"]] = gift
	for id: String in shapes.keys():
		if id not in there or is_first:
			shapes[id].queue_free()
			shapes.erase(id)
	for id: String in there:
		if id not in shapes:
			shapes[id] = _shape(there[id], library)
			add_child(shapes[id])
			_stand(shapes[id], there[id], model)  # Landing keeps it where it stands now
			if not is_first and not model.is_fast():
				shapes[id].add_child(Landing.new(library.materials().palette))
				fell.emit(model.on_ground(Vector2(there[id]["x"], there[id]["z"])))
		_stand(shapes[id], there[id], model)
		var label: Label3D = shapes[id].get_child(0)
		label.text = "%d %s" % [there[id]["count"], str(there[id]["item"]).replace("_", " ")]


## The land has moved.
func stand(model: ViewModel) -> void:
	for gift: Dictionary in _drawn:
		if gift["id"] in shapes:
			_stand(shapes[gift["id"]], gift, model)


## Only the closest one says what it is, and only right at the mouse.
func show_names(mouse: Vector2, camera: Camera3D) -> void:
	var closest := ""
	var shortest := get_viewport().get_visible_rect().size.y * NEAR_MOUSE
	for id in shapes:
		var off := Names.distance(mouse, shapes[id].position + Vector3.UP * 0.3, camera)
		if mouse.is_finite() and off < shortest:
			closest = id
			shortest = off
	for id in shapes:
		shapes[id].get_child(0).visible = id == closest


## While one comes down, Landing has it in its hands.
func _stand(shape: Node3D, gift: Dictionary, model: ViewModel) -> void:
	if shape.get_children().any(func(child: Node) -> bool: return child is Landing):
		return
	shape.position = model.on_ground(Vector2(gift["x"], gift["z"]))


func _shape(gift: Dictionary, library: ModelLibrary) -> Node3D:
	var item: String = gift["item"]
	var shape: Node3D = library.make(KINDS[absi(item.hash()) % KINDS.size()], gift)
	var model := shape as PlacedModel
	if model != null:
		var shown := [OPEN, item] if item in model.parts() else [CLOSED]
		for part: String in model.parts():
			model.show_part(part, part in shown)
	else:
		var box := BoxMesh.new()
		box.size = BOX
		var made := MeshInstance3D.new()
		made.mesh = box
		shape = Node3D.new()
		shape.add_child(made)
		made.position.y = BOX.y / 2.0
	var label := Names.label("")
	label.position.y = LABEL_AT
	shape.add_child(label)
	shape.move_child(label, 0)
	return shape
