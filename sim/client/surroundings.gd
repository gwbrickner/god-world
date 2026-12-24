extends Node3D
## What stands around the houses, the stores and the well: yards (yard.gd) and the square
## (square.gd), wherever there's room for them. The island view says what's taken already, and
## hears what this takes, so that no plants grow there.

const Calendar := preload("res://calendar.gd")
const Forest := preload("res://client/forest.gd")
const Looks := preload("res://client/looks.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Shipwreck := preload("res://client/shipwreck.gd")
const Stocks := preload("res://client/stocks.gd")
const Square := preload("res://client/square.gd")
const ViewModel := preload("res://client/view_model.gd")
const Yard := preload("res://client/yard.gd")

const WELL := "well"
const WALLS := "walls"
## How wide the well and what's hard around it are, from their middle, in metres.
const WELL_WIDE := 0.98
const HARD := {"barrel": 0.37, "crate": 0.38, "crate_02": 0.5, "bench": 0.36}
const SEAT_ASIDE := 0.4
const FILLS := {"drying_fish": ["food"], "barrel": ["food"], "bread_basket": ["bread"]}
const MANY := 9  # more pieces than any line has
const WET: Array[String] = ["rain", "storm", "snow"]
## A yard keeps so far from paths and other houses, and from the shore, in metres.
const YARD_ROOM := 0.3
const SHORE_ROOM := 6.0

## What stands around the well, or null.
var square: Node3D

var _model: ViewModel
var _library: ModelLibrary
var _shapes: Dictionary[String, Node3D]  # the island view's own, by place id
var _square_layout := []
var _square_for := []  # the houses and ways it was laid out for


func _init(model: ViewModel, library: ModelLibrary, shapes: Dictionary[String, Node3D]) -> void:
	_model = model
	_library = library
	_shapes = shapes


func use_library(library: ModelLibrary) -> void:
	_library = library


## What each house, store and well has around it, by place id.
func things() -> Dictionary:
	var found := {}
	var season: String = _model.date()["season"]
	var none: Array[String] = []
	var is_bare := Shipwreck.has_nothing(_shapes)
	var days := _days()
	for id in _shapes:
		if _shapes[id] is PlacedModel:
			found[id] = (
				none if is_bare else Yard.things_for(id, _model, season, days.get(id, INF))
			)
	return found


## For how many whole days each house has stood, of those that are new.
func _days() -> Dictionary:
	var found := {}
	for place: Dictionary in _model.places:
		if place.get("since", 0) > 0:
			var days := floori((_model.tick - place["since"]) / float(Calendar.MINUTES_PER_DAY))
			if days < Yard.MOST:
				found[place["id"]] = days
	return found


## With each snapshot: the washing, and the cloth in the family's colour.
func show_washing() -> void:
	var is_dry: bool = _model.weather.get("kind", "") not in WET
	for group: Node3D in square.get_children() if square != null else []:
		Yard.hang_washing(group, MANY if is_dry else 0)  # there's a line on the square too
	for id in _shapes:
		var yard := _shapes[id].get_node_or_null(Yard.YARD)
		var residents: Array = _model.homes.get(id, {}).get("residents", [])
		if yard == null or residents.is_empty():
			continue
		Yard.hang_washing(yard, residents.size() if is_dry else 0)
		var colour := Looks.colour_of(Yard.family_of(residents, _model), _model)
		_show_goods(yard)
		Yard.colour_cloth(yard, _library.materials().palette.order.find(colour))


## The row of fish and the bread basket fill up like a rack (stocks.gd): by what the stores have.
func _show_goods(yard: Node) -> void:
	for thing: Node3D in yard.get_children():
		var kind: String = thing.get_meta("kind", "")
		if kind not in FILLS:
			continue
		var share := Stocks.share_of(FILLS[kind], Stocks.all_of(_model.stores), _model)
		var count := Stocks.pieces(share, Yard.pieces_of(thing), thing.get_meta("pieces", 0))
		thing.set_meta("pieces", count)
		Yard.show_pieces(thing, count)


## The square around the well. `built` is everything there but paths: the whole square is trodden,
## so what counts are the ways from the well to every door. Returns what it takes.
func furnish_square(built: Array[Rect2], walls: Array) -> Array[Rect2]:
	var well := _shapes.get(WELL) as PlacedModel
	if well == null or _library.people() == null:  # the models aren't there
		return []
	var middle := Vector2(well.position.x, well.position.z)
	var ways: Array[Vector2] = []
	for id in _shapes:
		if _shapes[id] != well:
			ways.append(_door_of(_shapes[id]) - middle)
	var streams := _model.hills.stream_cells.keys()
	var homes := 0
	for shape: Node3D in _shapes.values():
		homes += int(shape is PlacedModel and WALLS in (shape as PlacedModel).parts())
	var now := [_model.world_id, middle, ways, built, walls, homes, streams]
	if now != _square_for:  # looking for gaps takes a while
		_square_for = now
		var is_free := func(room: Rect2) -> bool:
			var there := Rect2(room.position + middle, room.size)
			return (
				not (walls + built).any(func(it: Rect2) -> bool: return it.intersects(there))
				and there.get_center().length() < _model.island_radius - SHORE_ROOM
				and not _model.hills.has_stream_in(there)
			)
		_square_layout = (
			[]
			if Shipwreck.has_nothing(_shapes)
			else Square.lay_out(_model.world_id, ways, is_free, homes)
		)
		if square != null:
			square.queue_free()
		square = Square.build(_square_layout, _library.model_set())
		square.position = well.position
		add_child(square)
	var taken: Array[Rect2] = []
	for one: Array in _square_layout:
		for thing: int in one[3]:
			var at := Square.spot_of(one, thing) + middle
			taken.append(Rect2(at, Vector2.ZERO).grow(Square.room_of(one[0], thing)))
	return taken


## What nobody walks through there, as [middle, radius]: the well or the fire, and the hard things
## of the square. A bench has a seat at each end.
func solids() -> Array:
	var found := []
	var well := _shapes.get(WELL) as PlacedModel
	if well == null:
		return found
	var middle := Vector2(well.position.x, well.position.z)
	found.append([middle, WELL_WIDE])
	for one: Array in _square_layout:
		for thing: int in one[3]:
			var kind: String = Square.GROUPS[one[0]][thing][0]
			var at := Square.spot_of(one, thing) + middle
			if kind == "bench":
				var along: Vector2 = Vector2(SEAT_ASIDE, 0.0).rotated(-one[2])
				found.append([at - along, HARD[kind]])
				found.append([at + along, HARD[kind]])
			elif kind in HARD:
				found.append([at, HARD[kind]])
	return found


## The arch and the benches of a wedding need the room, so what else stands there is put away.
## `covers` says whether a spot is in the middle of one.
func make_room(covers: Callable) -> void:
	if square == null:
		return
	for group: Node3D in square.get_children():
		var spot := square.position + group.position
		group.visible = not covers.call(Vector2(spot.x, spot.z))


## Where people go in, or the middle of what has no door.
static func _door_of(shape: Node3D) -> Vector2:
	var door: Node3D = (shape as PlacedModel).door() if shape is PlacedModel else null
	var at := shape.transform * door.position if door != null else shape.position
	return Vector2(at.x, at.z)


func _spots_at(id: String) -> Array:
	return Yard.BEHIND if id in _model.stores else Yard.SPOTS


## `busy` and `walls` are taken already. Returns what the yards take on top of that.
func set_out_yards(busy: Array[Rect2], walls: Array, wanted: Dictionary) -> Array[Rect2]:
	var trees := []
	for shape: Node3D in _shapes.values():
		if shape is Forest:
			trees.append_array((shape as Forest).trees().values())
	var yards: Array[Rect2] = []
	var is_free := func(ground: Rect2) -> bool:
		var room := ground.grow(YARD_ROOM)
		return (
			ground.get_center().length() < _model.island_radius - SHORE_ROOM
			and not _model.hills.has_stream_in(room)
			and not (busy + walls + yards).any(func(it: Rect2) -> bool: return it.intersects(room))
			and not trees.any(func(tree: Vector2) -> bool: return room.has_point(tree))
		)
	for id: String in wanted:
		if _shapes[id].get_node_or_null(Yard.YARD) != null or not wanted[id].is_empty():
			yards.append_array(
				Yard.set_out(
					_shapes[id], id, wanted[id], _library.model_set(), is_free, _spots_at(id)
				)
			)
	show_washing()  # a new yard has all of it
	return yards
