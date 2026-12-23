extends "people_case.gd"
## What holds something shows how full it is (#713).

const PlacedModel := preload("res://client/placed_model.gd")
const Stocks := preload("res://client/stocks.gd")
const Yard := preload("res://client/yard.gd")

const FAST := {"speed": {"mode": "fast", "until_tick": null, "until_text": null}}
const STACKS := ["stock_food", "stock_wood", "stock_stone"]


func before_each() -> void:
	super()
	var places := [
		_place("store_1", "storehouse", 0.0, 5, 4),
		_place("far_store", "storehouse", 40.0, 5, 4),
		_place("rack", "drying_rack", 8.0, 3, 2),
		_place("bakery", "bakery", -14.0, 6, 6)
	]
	_introduce({}, places)


func _place(id: String, building: String, x: float, w: int, d: int) -> Dictionary:
	var place := {"id": id, "building": building, "label": "", "x": x, "z": -20.0, "radius": 3.5}
	return place.merged({"provides": [], "w": w, "d": d, "look": 0})


func _hold(store: Dictionary, other := {}, tom := {}, more := {}) -> void:
	_snapshot(tom, {}, {"stores": {"store_1": store, "far_store": other}}.merged(more, true))
	_view._process(0.02)


func _shape(id: String) -> PlacedModel:
	return _view.place_shapes[id]


## Which state a stack beside the store shows, or "" for none.
func _stack(kind: String, id := "store_1") -> String:
	var stack: PlacedModel = _view._stocks._stacks["%s/%s" % [id, kind]]
	assert_eq(stack.get_parent(), _shape(id))
	var found := ["low", "half", "full"].filter(
		func(state: String) -> bool: return stack.is_showing(state)
	)
	assert_lt(found.size(), 2)
	return "" if found.is_empty() else found[0]


func test_a_storehouse_goes_from_empty_to_full() -> void:
	var steps := {
		0: "", 1: "low", 13: "low", 14: "half", 26: "half", 27: "full", 40: "full", 99: "full"
	}
	for wood: int in steps:
		_hold({"wood": wood})
		assert_eq(_stack("stock_wood"), steps[wood], "%d wood" % wood)
		assert_eq(_stack("stock_food"), "")
		assert_eq(_stack("stock_stone"), "")
	_hold({"wood": 40, "food": 30, "stone": 2})
	assert_eq(STACKS.map(_stack), ["half", "full", "low"])
	assert_eq(_stack("stock_wood", "far_store"), "", "each store for itself")
	assert_false(_shape("store_1").is_showing("goods"), "stock_food stands there")


func test_it_does_not_flicker_around_a_step() -> void:
	_hold({"wood": 27})
	for i in 6:
		_hold({"wood": 26 + i % 2})
		assert_eq(_stack("stock_wood"), "full")
	_hold({"wood": 22})
	assert_eq(_stack("stock_wood"), "half", "clearly less")
	_hold({"wood": 0})
	assert_eq(_stack("stock_wood"), "", "empty is empty")


func test_pieces() -> void:
	assert_eq(Stocks.pieces(0.0, 6, 3), 0)
	assert_eq(Stocks.pieces(0.001, 6), 1, "one as soon as there's anything")
	assert_eq(Stocks.pieces(0.5, 6), 3)
	assert_eq(Stocks.pieces(1.0, 6), 6)
	assert_eq(Stocks.pieces(7.0, 6), 6)
	assert_eq(Stocks.pieces(0.49, 6, 3), 3)
	assert_eq(Stocks.pieces(0.48, 6, 4), 4 if 0.48 * 6 > 2.75 else 3)
	assert_eq(Stocks.pieces(0.4, 6, 4), 3)
	assert_eq(Stocks.pieces(0.9, 1, 1), 1)


func test_the_rack_keeps_what_the_store_next_to_it_has() -> void:
	_hold({}, {"food": 60})
	assert_false(_shape("rack").is_showing("goods"), "the food is far away")
	assert_true(_shape("rack").is_showing("frame"), "and an empty one still stands there")
	_hold({"food": 1})
	assert_true(_shape("rack").is_showing("goods"))
	_hold({"wood": 9})
	assert_false(_shape("rack").is_showing("goods"))


func test_a_bakery_shows_the_bread_there_is() -> void:
	_hold({"food": 60})
	assert_false(_shape("bakery").is_showing("goods"))
	_hold({}, {"bread": 3})
	assert_true(_shape("bakery").is_showing("goods"))


## The artist makes models with pieces next. This one has four.
func test_a_model_with_pieces_fills_one_by_one() -> void:
	_hold({})
	var rack := _shape("rack")
	for i in range(1, 5):
		var piece := MeshInstance3D.new()
		autofree(piece)
		rack._parts["goods_%d" % i] = [piece]
	var showing := func() -> Array:
		return range(1, 5).filter(func(i: int) -> bool: return rack.is_showing("goods_%d" % i))
	for one: Array in [
		[0, []], [1, [1]], [30, [1, 2]], [60, [1, 2, 3, 4]], [47, [1, 2, 3, 4]], [30, [1, 2]]
	]:
		_hold({"food": one[0]})
		assert_eq(showing.call(), one[1], "%d food" % one[0])


func test_it_shows_when_whoever_brings_it_has_arrived() -> void:
	_hold({}, {}, {"x": 0.0, "z": 8.0})
	_wait(0.5)
	var there := {"x": 0.0, "z": -15.0, "place": "store_1"}
	_hold({"wood": 40}, {}, there)
	assert_eq(_stack("stock_wood"), "", "Tom is still on his way with it")
	for i in 12:
		_hold({"wood": 40}, {}, there)
		_wait(5.0)
	assert_eq(_stack("stock_wood"), "full")
	_hold({"wood": 0}, {}, {"x": 0.0, "z": 8.0, "place": null})
	assert_eq(_stack("stock_wood"), "", "what's gone is gone at once")


func test_at_once_in_fast_speed_and_for_whoever_comes_later() -> void:
	_hold({"wood": 27})
	assert_eq(_stack("stock_wood"), "full", "it was there already")
	_hold({}, {}, {"x": 0.0, "z": 8.0})
	_hold({"wood": 27}, {}, {"x": 0.0, "z": -15.0, "place": "store_1"}, FAST)
	assert_eq(_stack("stock_wood"), "full")


func test_nothing_of_the_yard_stands_in_the_stacks() -> void:
	_hold({"wood": 40, "stone": 20, "food": 60})
	_hold({"wood": 40, "stone": 20, "food": 60})
	var walls := _shape("store_1").walls()
	var yard := _shape("store_1").get_node_or_null(Yard.YARD)
	assert_not_null(yard)
	for thing: Node3D in yard.get_children():
		if thing.has_meta("kind"):
			assert_lt(thing.position.z, walls.position.z, "behind it")
		else:  # the cart has ground of its own, farther out
			assert_gt(absf(thing.position.x), walls.end.x + 1.2)


func test_the_cats_have_a_crate_at_every_store() -> void:
	for i in 20:
		var id := "store_%d" % i
		_model.stores = {id: {"food": 1}}
		var things := Yard.things_for(id, _model, "summer")
		assert_eq(things.size(), 3, "two and the cart")
		assert_string_starts_with(things[0], "crate")


func test_a_store_that_is_drawn_again_has_its_stacks() -> void:
	_hold({"wood": 40})
	var moved := _model.places.map(
		func(place: Dictionary) -> Dictionary: return place.merged({"label": "New"}, true)
	)
	_model.apply("world_static", {"island_radius": 60.0, "places": moved, "villagers": []}, _tick)
	_hold({"wood": 40})
	assert_eq(_stack("stock_wood"), "full")
