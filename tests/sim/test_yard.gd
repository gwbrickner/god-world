extends "people_case.gd"
## What hangs on the walls of a home, and the cart beside a store (#556).

const Looks := preload("res://client/looks.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Yard := preload("res://client/yard.gd")

const TRADES := {"tom": "healer", "ana": "fisher"}


func before_each() -> void:
	super()
	var places := []
	for i in 8:
		var place := {"id": "house_%d" % i, "building": "house", "label": "", "x": i * 14.0 - 49.0}
		place.merge({"z": -20.0, "radius": 4.0, "provides": ["sleep"], "w": 6, "d": 5, "look": i})
		places.append(place)
	var store := {"id": "store_1", "building": "storehouse", "label": "", "x": 0.0, "z": 20.0}
	places.append(store.merged({"radius": 3.5, "provides": [], "w": 5, "d": 4}))
	_introduce({}, places)


## Tom and Ana live in all of these houses, one after the other.
func _live_in(number: int, more := {}) -> PlacedModel:
	var home := {"place": "house_%d" % number, "beds": 4, "residents": ["tom", "ana"]}
	var there := {"houses": [home], "stores": {"store_1": {"wood": 3}}}
	var tom := {"trade": "healer"}
	_snapshot(tom, {"trade": "fisher"}, there.merged(more, true))
	_view._process(0.02)
	_snapshot(tom, {"trade": "fisher"}, there.merged(more, true))
	_view._process(0.02)
	return _view.place_shapes["house_%d" % number]


func test_the_cloth_hangs_beside_the_door_of_every_kind_of_house() -> void:
	for i in 8:
		var house := _live_in(i)
		var cloth: Node3D = house.get_node(Yard.YARD).get_node(Yard.CLOTH)
		var aside := cloth.position.x - house.door().position.x
		assert_almost_eq(absf(aside), Yard.BY_THE_DOOR, 0.001)
		assert_almost_eq(cloth.position.z, house.walls().end.z, 0.001)
		var back := house.global_transform.affine_inverse()
		for window in house.work_spots("light"):
			var at := back * window.origin
			if at.z > house.walls().end.z - Yard.WINDOW and signf(at.x) == signf(aside):
				assert_gt(absf(at.x - cloth.position.x), 0.3, "in front of a window of %d" % i)


func test_the_cloth_has_the_familys_colour() -> void:
	var house := _live_in(2)
	var cloth: Node3D = house.get_node(Yard.YARD).get_node(Yard.CLOTH)
	var order: PackedStringArray = _view._library.materials().palette.order
	for family: int in [1, 3]:
		_model.family_numbers = {"tom": family}
		_view._surroundings.show_washing()
		var wanted := order.find(Looks.FAMILY[family])
		assert_gte(wanted, 0)
		for mesh: MeshInstance3D in cloth.find_children("*", "MeshInstance3D", true, false):
			assert_eq(mesh.get_instance_shader_parameter("own_accent"), wanted)


func test_things_by_the_wall_never_stand_in_it() -> void:
	for i in 8:
		var house := _live_in(i)
		var walls := house.walls()
		var yard: Node3D = house.get_node(Yard.YARD)
		assert_eq(yard.find_children("*", "Node3D", false, false).size(), yard.get_child_count())
		for thing: Node3D in yard.get_children():
			if thing.has_meta("kind"):
				var flat := Rect2(walls.position.x, walls.position.z, walls.size.x, walls.size.z)
				assert_false(flat.has_point(Vector2(thing.position.x, thing.position.z)))


func test_an_empty_cart_stands_beside_a_store() -> void:
	_live_in(0)
	var yard: Node3D = _view.place_shapes["store_1"].get_node(Yard.YARD)
	var plots: Dictionary = yard.get_meta("plots")
	assert_has(plots, Yard.CART)
	var cart := yard.get_node(Yard.CART)
	var loads := cart.find_children("goods_*", "MeshInstance3D", true, false)
	assert_gt(loads.size(), 0)
	for mesh: MeshInstance3D in loads:
		assert_false(mesh.visible)


func _pieces_with(food: int) -> int:
	var house := _live_in(3, {"stores": {"store_1": {"food": food}}})
	var count := 0
	for thing: Node3D in house.get_node(Yard.YARD).get_children():
		if thing.get_meta("kind", "") == "drying_fish":
			for mesh: MeshInstance3D in thing.find_children("goods_*_lod0", "", true, false):
				count += int(mesh.visible)
	return count


func test_the_row_of_fish_fills_with_what_there_is() -> void:
	assert_eq(_pieces_with(0), 0)
	assert_eq(_pieces_with(1), 1)
	assert_gt(_pieces_with(400), 3)
