extends RefCounted
## Whatever holds something shows how full it is (#713, decision 0067): the stacks at a storehouse,
## the food on a drying rack, the bread at a bakery. A model has its pieces as parts, `goods_1` to
## `goods_n`, in the order in which they fill, or only one part `goods`. The storehouse has stacks
## of their own that stand beside it, each `low`, `half` or `full`.

const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const GOODS := PlacedModel.GOODS
const STOREHOUSE := "storehouse"
## What stands beside a storehouse, and what's in it.
const STACKS := {
	"stock_food": ["food", "bread"], "stock_wood": ["wood"], "stock_stone": ["stone", "ore"]
}
const STATES: Array[String] = ["", "low", "half", "full"]
## Other buildings, and what one sees in them. The first ones keep the food of the store next to
## them, and the others show what's in all the stores.
const KEEPS_FOOD: Array[String] = ["drying_rack", "clay_jars"]
const SHOWS := {"bakery": ["bread"], "workshop": ["tool"]}
## So many are a lot, for each kind. Lead's placeholders, by what eight people really hold in the
## artist's villages. More people need more to eat.
const A_LOT := {
	"food": 200.0, "bread": 40.0, "wood": 150.0, "stone": 80.0, "ore": 40.0, "tool": 8.0
}
const EATEN: Array[String] = ["food", "bread"]
const FED := 8.0
## A piece only goes when it's this much of one below its step, so that nothing flickers.
const SLACK := 0.25

var _seen := -1
var _visit := -1
var _shown := {}  # what -> [the model, how many pieces]
var _stacks: Dictionary[String, PlacedModel] = {}  # "place/stock_wood"
var _waits := false


## Once a frame. `is_awaited` says whether somebody who's at a place already for the sim is still
## walking there: what they bring shows when they've put it down.
func go(model: ViewModel, shapes: Dictionary, library: ModelLibrary, is_awaited: Callable) -> void:
	if _seen == model.snapshot_version and not _waits:
		return
	var at_once := _visit != model.visit or model.is_fast()
	_seen = model.snapshot_version
	_visit = model.visit
	_waits = false
	for place: Dictionary in model.places:
		var id: String = place["id"]
		var shape := shapes.get(id) as PlacedModel
		if shape == null:
			continue
		var kind: String = place.get("building", STOREHOUSE)
		if id in model.stores:
			var is_late: bool = not at_once and is_awaited.call(id)
			_show_store(id, place, shape, model, library, is_late)
		elif kind in KEEPS_FOOD:
			var store := _next_to(place, model)
			var is_late: bool = not at_once and is_awaited.call(store)
			_show(id, shape, share_of(EATEN, model.stores.get(store, {}), model), is_late)
		elif kind in SHOWS:
			_show(id, shape, share_of(SHOWS[kind], all_of(model.stores), model), false)


func _show_store(
	id: String,
	place: Dictionary,
	shape: PlacedModel,
	model: ViewModel,
	library: ModelLibrary,
	is_late: bool
) -> void:
	var counts: Dictionary = model.stores[id]
	var is_house: bool = place.get("building", STOREHOUSE) == STOREHOUSE and shape.door() != null
	if not is_house or _count(shape) > 1 or library.people() == null:
		var is_any := counts.values().any(func(count: float) -> bool: return count > 0)
		var share := share_of(EATEN, counts, model) if _count(shape) > 1 else float(is_any)
		_show(id, shape, share, is_late)
		return
	shape.show_part(GOODS, false)  # stock_food stands there instead
	for stack: String in STACKS:
		var key := "%s/%s" % [id, stack]
		if not is_instance_valid(_stacks.get(key)) or _stacks[key].get_parent() != shape:
			_stacks[key] = library.make(stack, place.merged({"era": "medieval"}, true))
			_stacks[key].transform = Transform3D.IDENTITY  # they stand where the house does
			shape.add_child(_stacks[key])
		var number := _number(
			key, _stacks[key], share_of(STACKS[stack], counts, model), STATES.size() - 1, is_late
		)
		_stacks[key].show_state(STATES[number])


func _show(key: String, shape: PlacedModel, share: float, is_late: bool) -> void:
	var count := _count(shape)
	if count == 0:
		return
	var number := _number(key, shape, share, count, is_late)
	if GOODS in shape.parts():
		shape.show_part(GOODS, number > 0)
	for i in range(1, count + 1):
		shape.show_part("%s_%d" % [GOODS, i], i <= number)


func _number(key: String, shape: PlacedModel, share: float, count: int, is_late: bool) -> int:
	var before: Array = _shown.get(key, [null, 0])
	var is_new: bool = before[0] != shape.get_instance_id()
	var number := pieces(share, count, 0 if is_new else before[1])
	if not is_new and is_late and number > before[1]:
		_waits = true
		return before[1]
	_shown[key] = [shape.get_instance_id(), number]
	return number


## How many pieces of `count` show for a `share` from 0 to 1, when `before` of them did.
static func pieces(share: float, count: int, before := 0) -> int:
	if share <= 0.0:
		return 0
	var full := minf(share, 1.0) * count
	var number := clampi(ceili(full - 0.0001), 1, count)
	return mini(before, count) if number < before and full > before - 1 - SLACK else number


## How much of these there is next to what's a lot. Several kinds together fill the same room.
static func share_of(items: Array, counts: Dictionary, model: ViewModel) -> float:
	var share := 0.0
	for item: String in items:
		var a_lot: float = A_LOT[item]
		if item in EATEN:
			a_lot *= maxf(model.villagers.size() / FED, 1.0)
		share += counts.get(item, 0) / a_lot
	return minf(share, 1.0)


## How many pieces a model has. One that has only `goods` has a single one.
static func _count(shape: PlacedModel) -> int:
	var parts := shape.parts()
	var count := 0
	while "%s_%d" % [GOODS, count + 1] in parts:
		count += 1
	return maxi(count, int(GOODS in parts))


static func all_of(stores: Dictionary) -> Dictionary:
	var found := {}
	for counts: Dictionary in stores.values():
		for item: String in counts:
			found[item] = found.get(item, 0) + counts[item]
	return found


## The store that's closest, or "".
static func _next_to(place: Dictionary, model: ViewModel) -> String:
	var best := ""
	var nearest := INF
	for other: Dictionary in model.places:
		if other["id"] in model.stores:
			var far := Vector2(other["x"], other["z"]).distance_to(Vector2(place["x"], place["z"]))
			if far < nearest:
				nearest = far
				best = other["id"]
	return best
