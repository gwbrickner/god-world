extends GutTest
## Drops that run off the roofs (#731): where a roof's lower edge is, and when it drips.

const Eaves := preload("res://client/look/eaves.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Paints := preload("res://client/look/paints.gd")
const Palette := preload("res://client/look/palette.gd")

const HOUSES: Array[String] = ["house", "house_02", "house_04", "workshop", "bakery", "storehouse"]

var _palette := Palette.new("summer")
var _models := ModelSet.new(Paints.new(_palette))


func _place(name: String, at := Vector3.ZERO, turn := 0.0) -> Node3D:
	return _models.place(add_child_autofree(Node3D.new()), name, at, turn)


func test_it_drips_along_both_long_sides_of_every_house() -> void:
	for name in HOUSES:
		var roof := Eaves._roof(_place(name))
		assert_not_null(roof, name)
		var box := roof.get_aabb()
		var spots := Eaves.edge_of(roof.mesh)
		assert_between(spots.size(), 14, 70, name)
		var sides := {}
		for spot in spots:
			assert_gte(spot.y, Eaves.LOWEST, name)
			assert_lt(spot.y, box.position.y + box.size.y * 0.5, "%s: not from its ridge" % name)
			var off := spot - box.get_center()
			var in_x := box.size.x / 2.0 - absf(off.x)
			var in_z := box.size.z / 2.0 - absf(off.z)
			assert_lt(minf(in_x, in_z), Eaves.DEEP + 0.01, "%s: at its edge" % name)
			var side := Vector2(signf(off.x), 0) if in_x < in_z else Vector2(0, signf(off.z))
			sides[side] = sides.get(side, 0) + 1
		assert_gte(sides.values().filter(func(many: int) -> bool: return many >= 6).size(), 2, name)


func test_only_finished_roofs_drip_and_they_move_with_the_house() -> void:
	var eaves: Eaves = add_child_autofree(Eaves.new(_palette))
	var houses: Array[Node3D] = [_place("house", Vector3(5, 0, 3), 90.0), _place("well")]
	eaves.show_roofs(houses)
	eaves.finish()
	assert_eq(eaves._dripping.size(), 1)
	assert_almost_eq(eaves._dripping[0].global_position, Vector3(5, 0, 3), Vector3.ONE * 0.001)
	eaves.show_roofs([] as Array[Node3D])
	assert_eq(eaves._dripping.size(), 0)


## A house can be gone again before its turn has come.
func test_the_roofs_come_one_after_the_other() -> void:
	var eaves: Eaves = add_child_autofree(Eaves.new(_palette))
	var gone := _place("house_02")
	var houses: Array[Node3D] = [_place("house"), gone, _place("workshop")]
	eaves.show_roofs(houses)
	gone.free()
	for i in 4:
		eaves._process(0.02)
	assert_eq(eaves._dripping.size(), 2)
	assert_false(eaves.is_processing(), "nothing more to do")


func test_it_goes_on_dripping_for_a_while() -> void:
	var eaves: Eaves = add_child_autofree(Eaves.new(_palette))
	assert_false(eaves.visible)
	eaves.rain(1.0, 1.0)
	assert_true(eaves.visible)
	var pours: float = eaves._paint.get_shader_parameter("amount")
	eaves.rain(0.0, 1.0)
	assert_true(eaves.visible)
	assert_lt(eaves._paint.get_shader_parameter("amount") as float, pours)
	eaves.rain(0.0, 0.0)
	assert_false(eaves.visible)


func test_the_shader_compiles() -> void:
	var shader: Shader = load("res://client/look/shaders/eaves.gdshader")
	assert_gt(shader.get_shader_uniform_list().size(), 0)
