extends Node3D
## Draws what grows and lies on the island by itself (#727). There are hundreds of trees, so all of
## the same model in a square are drawn together, and only a square where something is different is
## drawn again. A tree that's felled falls, and lies there until its wood is carried off.

## Trees have come up, grown or gone.
signal trees_changed

const Felling := preload("res://client/look/felling.gd")
const Hills := preload("res://client/hills.gd")
const ManyParts := preload("res://client/many_parts.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Names := preload("res://client/names.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")
const Wilds := preload("res://client/wilds.gd")
const Woods := preload("res://client/look/woods.gd")

const SQUARE := 16.0
## So long it may take in one frame, in milliseconds. At least one square is drawn.
const DRAWS_FOR := 2.0
## What the others look like. Which one it is goes by its number.
const OTHERS := {
	"berry_bush": ["wild_berries", "wild_berries_02"],
	"mushrooms": ["wild_mushrooms", "wild_mushrooms_02"],
	"nut_tree": ["wild_nut_tree"],
	"herbs": ["wild_herbs", "wild_herbs_02"],
	"stones": ["wild_stones", "wild_stones_02"],
	"clay": ["wild_clay"],
	"ore": ["wild_ore"],
	"reeds": ["wild_reeds", "wild_reeds_02"],
	"fish": ["wild_fish"],
	"shells": ["wild_shells", "wild_shells_02"],
	"stump": ["stump"],
	"logs": ["felled"],
}
const LOGS := "logs"
const STUMP := "stump"
const FELLED := "felled"
## Each is a little bigger or smaller.
const SIZES := Vector2(0.85, 1.15)
## Mussels sit on a rock where the sea still reaches, this high above it, and cockles higher up.
const WASHED := 0.25
const WINTER := "winter"
const LAND_MOVES := 8.0
const LATE: Array[float] = [0.0, 0.35, 0.8]
## Farther away than this nobody sees a tree fall. It lies there then.
const SEES := 120.0
const TRUNK_ROOM := 0.4
## With the mouse so close to something, it says what it is, in metres. A tree is as high as people
## point at.
const POINTS := 0.6
const HIGH_TREE := 2.6
const HIGH := 0.5
const NAMES_FROM := 60.0


## A tree that was felled while the app was looking, with what's left of it.
class Lying:
	extends RefCounted
	var tree: Node3D
	var felling: Felling
	var logs := -1
	var stump := -1
	var whole := 1.0


## How much lower the sea is than usual, in metres.
var sea_is_down := 0.0

var _library: ModelLibrary
var _hills: Hills
var _wilds: Wilds
var _many: ManyParts
var _seen := []  # what's drawn: which wilds, and which land
var _squares: Dictionary[Vector2i, Dictionary] = {}  # square -> number -> Thing
var _square_of: Dictionary[int, Vector2i] = {}
var _to_do := {}
var _drawn: Dictionary[Vector2i, Array] = {}
var _lying: Array[Lying] = []
var _with_lying := {}  # numbers of the logs and stumps that a Lying shows
var _trees := {}
var _knows_trees := false
var _label := Names.label("")
var _shoals: Array[Node3D] = []
var _is_winter := false
var _pointed := []  # where the mouse and the camera were


func _init(hills: Hills) -> void:
	_hills = hills
	add_child(_label)


## Another world, or other models.
func start(library: ModelLibrary) -> void:
	_library = library
	_many = ManyParts.new(library.model_set()) if library.people() != null else null
	_seen = []


## Once a frame. `bodies` are the people, and no tree falls on them.
func go(model: ViewModel, camera: Vector3, bodies: Dictionary, shapes: Dictionary) -> void:
	if _many == null:
		return
	_wilds = model.wilds
	_is_winter = model.date()["season"] == WINTER
	var now := [_wilds.whole, _hills.version, _hills.settled, _is_winter]
	if _seen.is_empty() or _seen[0] != now[0]:
		_clear()
		for number in _wilds.things:
			_wilds.changed[number] = true
		_wilds.gone.clear()
		_tell_of_trees()
	elif _seen != now:  # the land has moved, or it's winter and the shoals are deep down
		for square in _squares:
			_to_do[square] = true
	_seen = now
	for shoal: Node3D in _shoals:  # they swim right under the water, also when it goes out
		if is_instance_valid(shoal):
			shoal.position.y = -sea_is_down
	if not _wilds.changed.is_empty() or not _wilds.gone.is_empty():
		_hear_news(model, camera, bodies, shapes)
	var until := Time.get_ticks_usec() + int(DRAWS_FOR * 1000.0)
	while not _to_do.is_empty():
		_draw(_to_do.keys()[0])
		if Time.get_ticks_usec() >= until:
			break


## Everything that would come with the next frames, at once.
func finish() -> void:
	for square: Vector2i in _to_do.keys():
		_draw(square)


## The trees that one can walk into, by square: [where, how thick] for each.
func trees() -> Dictionary:
	if not _knows_trees:
		_knows_trees = true
		_trees = {}
		for square in _squares:
			for thing: Wilds.Thing in _squares[square].values():
				var thick := Wilds.thickness(thing)
				if thick > 0.0:
					var name_of_it := "wild %d %d" % [square.x, square.y]
					_trees.get_or_add(name_of_it, []).append([thing.at, thick])
	return _trees


## [model, size] for a thing, or [] without a model for it.
func look_of(thing: Wilds.Thing) -> Array:
	if Wilds.is_tree(thing):
		return Wilds.look_of_tree(thing)
	if thing.kind not in OTHERS:
		return []
	var models: Array = OTHERS[thing.kind]
	var size := lerpf(SIZES.x, SIZES.y, Wilds.luck_of(thing, "size"))
	if thing.kind == Wilds.SHELLS:
		var is_washed := _hills.height_at(thing.at.x, thing.at.y) < Hills.SEA_LEVEL + WASHED
		return [models[int(is_washed)], size]
	return [models[int(Wilds.luck_of(thing, "kind") * models.size())], size]


func _tell_of_trees() -> void:
	_knows_trees = false
	trees_changed.emit()


static func _square_at(at: Vector2) -> Vector2i:
	return Vector2i((at / SQUARE).floor())


func _hear_news(model: ViewModel, camera: Vector3, bodies: Dictionary, shapes: Dictionary) -> void:
	var has_trees := false
	for number: int in _wilds.changed:
		var thing := _wilds.things[number]
		var square := _square_at(thing.at)
		_squares.get_or_add(square, {})[number] = thing
		_square_of[number] = square
		_to_do[square] = true
		has_trees = has_trees or Wilds.is_tree(thing)
	for one: Array in _wilds.gone:
		var thing: Wilds.Thing = one[0]
		if thing.number not in _square_of:
			continue
		var square := _square_of[thing.number]
		_squares[square].erase(thing.number)
		_square_of.erase(thing.number)
		_to_do[square] = true
		has_trees = has_trees or Wilds.is_tree(thing)
		if one[1] == FELLED and Wilds.is_tree(thing):
			_fell(thing, model, camera, bodies, shapes)
	_wilds.take_news()
	_carry_off()
	if has_trees:
		_tell_of_trees()


func _fell(
	thing: Wilds.Thing, model: ViewModel, camera: Vector3, bodies: Dictionary, shapes: Dictionary
) -> void:
	var look := look_of(thing)
	var lying := Lying.new()
	for other: Wilds.Thing in _squares.get(_square_at(thing.at), {}).values():
		if other.at.is_equal_approx(thing.at):
			if other.kind == LOGS:
				lying.logs = other.number
				lying.whole = maxf(other.left, 1.0)
			elif other.kind == STUMP:
				lying.stump = other.number
	if not Woods.can_fall(look[0]) or lying.logs < 0 and lying.stump < 0:
		return
	_with_lying[lying.logs] = true
	_with_lying[lying.stump] = true
	var at := Vector3(thing.at.x, _hills.height_at(thing.at.x, thing.at.y), thing.at.y)
	lying.tree = _library.model_set().place(self, look[0], at, _turn_of(thing), look[1])
	var way := _way_for(thing, look, bodies, shapes)
	var is_leafy: bool = model.date()["season"] != "winter"
	var palette := _library.materials().palette
	lying.felling = Felling.new(
		palette, _library.model_set(), lying.tree, look[0], way, _hills.height_at, is_leafy
	)
	add_child(lying.felling)
	if model.is_fast() or at.distance_to(camera) > SEES:
		lying.felling.lie()
	_lying.append(lying)


## Not onto anybody, a house or another trunk.
func _way_for(thing: Wilds.Thing, look: Array, bodies: Dictionary, shapes: Dictionary) -> float:
	var people: Array[Vector2] = []
	for body: Node3D in bodies.values():
		people.append(Vector2(body.position.x, body.position.z))
	var solid := []
	for shape: Node3D in shapes.values():
		var house := shape as PlacedModel
		if house != null and house.door() != null:
			var box := house.transform * house.size()
			var middle := box.get_center()
			solid.append([Vector2(middle.x, middle.z), maxf(box.size.x, box.size.z) / 2.0])
	for square in _squares:
		if (square - _square_at(thing.at)).length_squared() > 2:
			continue
		for other: Wilds.Thing in _squares[square].values():
			if Wilds.thickness(other) > 0.0:
				solid.append([other.at, TRUNK_ROOM])
	var high: float = _many.high(look[0]) * look[1]
	return Felling.way_for(thing.at, high, people, solid)


## What still lies there of each felled tree.
func _carry_off() -> void:
	for lying: Lying in _lying.duplicate():
		var logs: Wilds.Thing = _wilds.things.get(lying.logs)
		if logs == null and lying.stump not in _wilds.things:
			_forget(lying)
		elif logs == null:
			lying.felling.show_left(0.0)
		elif logs.left < lying.whole:
			lying.felling.show_left(logs.left / lying.whole)


func _forget(lying: Lying) -> void:
	_lying.erase(lying)
	_with_lying.erase(lying.logs)
	_with_lying.erase(lying.stump)
	lying.felling.free()  # it gives the tree back, so it goes first
	lying.tree.queue_free()


func _clear() -> void:
	for lying: Lying in _lying.duplicate():
		_forget(lying)
	for square: Vector2i in _drawn.keys():
		_clear_square(square)
	_squares.clear()
	_square_of.clear()
	_to_do.clear()


func _clear_square(square: Vector2i) -> void:
	for many: Node3D in _drawn.get(square, []):
		many.queue_free()
	_drawn.erase(square)


func _draw(square: Vector2i) -> void:
	_to_do.erase(square)
	_clear_square(square)
	var same := {}  # [model, how many pieces are left] -> where
	for thing: Wilds.Thing in _squares.get(square, {}).values():
		var look := look_of(thing)
		if thing.number not in _with_lying and not look.is_empty():
			var pieces := ceili(_wilds.share_left(thing) * _many.pieces(look[0]))
			if thing.kind == Wilds.SHOAL and _is_winter:
				pieces = 0
			same.get_or_add([look[0], pieces], []).append(_place_of(thing, look[1]))
	_shoals = _shoals.filter(
		func(one: Variant) -> bool:
			return is_instance_valid(one) and not one.is_queued_for_deletion()
	)
	for what: Array in same:
		var swims: bool = what[0] == OTHERS[Wilds.SHOAL][0]
		var late := LATE[posmod(hash([what[0], square]), LATE.size())]
		for drawn: MultiMeshInstance3D in _many.draw(what[0], what[1], same[what]):
			drawn.extra_cull_margin = LAND_MOVES
			drawn.set_instance_shader_parameter("lit", 0.0)
			drawn.set_instance_shader_parameter("follows_land", 0.0 if swims else 1.0)
			if swims:
				drawn.position.y = -sea_is_down
				_shoals.append(drawn)
			drawn.set_instance_shader_parameter("sways", ModelSet.sway(what[0]))
			# Not all of the same kind turn red on the same day.
			drawn.set_instance_shader_parameter("late", late if what[0] in Woods.CUTS else 0.0)
			drawn.set_meta("model", what[0])
			add_child(drawn)
			_drawn.get_or_add(square, []).append(drawn)


func _place_of(thing: Wilds.Thing, size: float) -> Transform3D:
	var turned := Basis(Vector3.UP, deg_to_rad(_turn_of(thing))).scaled(Vector3.ONE * size)
	return Transform3D(turned, Vector3(thing.at.x, _ground_of(thing), thing.at.y))


## What it stands on. A shoal swims under the usual surface, and its node goes along with the sea.
func _ground_of(thing: Wilds.Thing) -> float:
	if thing.kind == Wilds.SHOAL:
		return Hills.SEA_LEVEL
	return _hills.height_at(thing.at.x, thing.at.y)


static func _turn_of(thing: Wilds.Thing) -> float:
	return Wilds.luck_of(thing, "turn") * 360.0


## Says what's under the mouse. Nothing has a name otherwise. INF when something else is there.
func point_at(mouse: Vector2, camera: Camera3D) -> void:
	var now := [mouse, camera.global_transform]
	if now == _pointed:
		return
	_pointed = now
	var thing: Wilds.Thing = null
	if mouse.is_finite():
		thing = thing_on_line(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	_label.visible = thing != null
	if thing == null:
		return
	var text := Names.capital(thing.label)
	if _label.text != text:  # setting it draws the text again
		_label.text = text
	var up := _ground_of(thing) + _high(thing) + 0.3
	_label.position = Vector3(thing.at.x, up, thing.at.y)


static func _high(thing: Wilds.Thing) -> float:
	return HIGH_TREE if Wilds.thickness(thing) > 0.0 else HIGH


func thing_on_line(from: Vector3, way: Vector3) -> Wilds.Thing:
	var best: Wilds.Thing = null
	var nearest := INF
	var here := Vector2(from.x, from.z)
	var ahead := Vector2(way.x, way.z).normalized()
	for square in _squares:
		var middle := (Vector2(square) + Vector2(0.5, 0.5)) * SQUARE
		if middle.distance_to(here) > NAMES_FROM + SQUARE:
			continue
		for thing: Wilds.Thing in _squares[square].values():
			if absf(ahead.cross(thing.at - here)) > POINTS:
				continue  # as seen from above, the line goes past it
			var foot := Vector3(thing.at.x, _ground_of(thing), thing.at.y)
			var points := Geometry3D.get_closest_points_between_segments(
				from, from + way * NAMES_FROM, foot, foot + Vector3.UP * _high(thing)
			)
			var off := from.distance_to(points[0])
			if points[0].distance_to(points[1]) <= POINTS and off < nearest:
				best = thing
				nearest = off
	return best
