extends "people_case.gd"
## Who pulls the hand cart, and where it stands when nobody does (#709).

const HandCart := preload("res://client/hand_cart.gd")

const SHELTER := {"id": "shed", "building": "cart_shelter", "label": "", "x": 0.0, "z": -20.0}
const LOOKS := {"tom": {"body": "adult"}, "ana": {"body": "adult"}}


func before_each() -> void:
	super()
	var more := {"radius": 2.1, "provides": [], "w": 3, "d": 3, "look": 0}
	var second := {"id": "far_shed", "x": 40.0}
	_introduce(LOOKS, [SHELTER.merged(more), SHELTER.merged(more).merged(second, true)])


func _cart(id := "shed") -> Node3D:
	return _view._cart.carts[id]


func _axle(id := "shed") -> Vector2:
	return Vector2(_cart(id).global_position.x, _cart(id).global_position.z)


func _is_full() -> bool:
	var goods := _cart().find_children("goods_*", "MeshInstance3D", true, false)
	assert_gt(goods.size(), 0)
	return goods.all(func(mesh: MeshInstance3D) -> bool: return mesh.visible)


func test_it_stands_in_its_shelter() -> void:
	_snapshot({}, {})
	_wait(0.1)
	assert_eq(_view._cart.carts.size(), 2)
	assert_lt(_axle().distance_to(Vector2(0.0, -20.0)), 0.5)
	assert_false(_is_full())
	var ahead := _cart().global_basis.x
	assert_almost_eq(ahead.z, 1.0, 0.01, "the shafts to the front")


func test_it_follows_whoever_has_it_and_never_goes_sideways() -> void:
	_snapshot({"x": 0.0, "z": -18.0}, {})
	_wait(0.1)
	var last := _axle()
	var way := 0.0
	for minute in 10:
		var spot := Vector2(0.0, -18.0) + Vector2(minute, minute * minute * 0.15)
		_snapshot({"x": spot.x, "z": spot.y, "cart": true, "doing": "walk"}, {})
		for i in 60:
			_wait(1.0 / 30.0)
			assert_almost_eq(_axle().distance_to(_flat()), HandCart.SHAFTS, 0.01, "at the shafts")
			var gone := _axle() - last
			if gone.length() > 0.005 and gone.length() < 0.3:
				var ahead := Vector2(_cart().global_basis.x.x, _cart().global_basis.x.z)
				assert_gt(gone.normalized().dot(ahead.normalized()), 0.9)
				way += gone.length()
			last = _axle()
	assert_gt(way, 5.0)
	assert_lt(_axle("far_shed").distance_to(Vector2(40.0, -20.0)), 0.5, "the other one stays")


func test_what_they_carry_is_in_the_cart_and_not_in_their_arms() -> void:
	var tom := {"x": 0.0, "z": -15.0, "cart": true, "doing": "carry", "carrying": "wood"}
	_snapshot(tom, {})
	_wait(1.0)
	assert_true(_is_full())
	assert_true(_person().has_empty_hands)
	assert_ne(_person().word(), Person.CARRY)
	_snapshot(tom.merged({"x": 6.0}, true), {})
	_wait(1.0)
	assert_eq(_person().word(), Person.PULL, "on their way they pull it")
	_snapshot(tom.merged({"carrying": null}, true), {})
	_wait(1.0)
	assert_false(_is_full())


func test_back_in_the_shelter_when_they_are_done() -> void:
	_snapshot({"x": 5.0, "z": -10.0, "cart": true}, {})
	_wait(1.0)
	assert_gt(_axle().distance_to(Vector2(0.0, -20.0)), 5.0)
	_snapshot({"x": 5.0, "z": -10.0}, {})
	_wait(0.1)
	assert_lt(_axle().distance_to(Vector2(0.0, -20.0)), 0.5)


func test_two_villagers_have_two_carts() -> void:
	_snapshot({"x": 38.0, "cart": true}, {"x": 3.0, "cart": true})
	_wait(1.0)
	assert_almost_eq(_axle("far_shed").distance_to(_flat("tom")), HandCart.SHAFTS, 0.01)
	assert_almost_eq(_axle().distance_to(_flat("ana")), HandCart.SHAFTS, 0.01)


func test_its_wheels_turn_by_the_way_it_goes() -> void:
	_snapshot({"x": 0.0, "z": -10.0, "cart": true, "doing": "walk"}, {})
	_wait(0.5)
	var wheels: Node3D = _cart().find_children("wheels_lod0", "", true, false)[0]
	var turned := 0.0
	var way := 0.0
	for minute in 8:
		_snapshot({"x": 0.0, "z": -10.0 + minute, "cart": true, "doing": "walk"}, {})
		for i in 60:
			var angle := wheels.rotation.z
			var axle := _axle()
			_wait(1.0 / 30.0)
			turned -= angle_difference(angle, wheels.rotation.z)
			way += _axle().distance_to(axle)
	assert_gt(way, 4.0)
	assert_almost_eq(turned, way / HandCart.WHEEL, 0.6, "like a wheel on the ground")
	var middle: Vector3 = wheels.transform * _cart().find_child("axle*", true, false).position
	assert_almost_eq(middle, _cart().find_child("axle*", true, false).position, Vector3.ONE * 0.001)


func test_its_shafts_are_only_lifted_while_it_goes() -> void:
	for minute in 4:
		_snapshot({"x": minute * 1.5, "z": -10.0, "cart": true, "doing": "walk"}, {})
		_wait(1.0)
	assert_almost_eq(_cart().rotation.z, HandCart.LIFTED, 0.001)
	_wait(20.0)
	assert_almost_eq(_cart().rotation.z, 0.0, 0.001, "put down where they stop")
