extends GutTest
## A shoal of fish (#727) swims by its shader, also when many are drawn together.

const Materials := preload("res://client/look/materials.gd")
const ModelSet := preload("res://client/look/model_set.gd")

var _models: ModelSet
var _stand: Node3D


func before_each() -> void:
	_models = ModelSet.new(Materials.new().paints)
	_stand = add_child_autofree(Node3D.new())


func test_every_fish_has_the_shader_that_moves_it() -> void:
	var shoal := _models.place(_stand, "wild_fish", Vector3.ZERO)
	var meshes := ModelSet.meshes(shoal)
	assert_eq(meshes.size(), 7 * 3, "the little ones and six catches, near and far")
	for part: MeshInstance3D in meshes:
		var paint := part.get_active_material(0) as ShaderMaterial
		assert_string_ends_with(paint.shader.resource_path, "/shoal.gdshader", part.name)
	var alone := _models.shared_mesh("wild_fish", "", "goods_1_lod0")
	var same := alone.surface_get_material(0) as ShaderMaterial
	assert_string_ends_with(same.shader.resource_path, "/shoal.gdshader")


func test_it_goes_around_its_middle() -> void:
	var box := AABB()
	var shoal := _models.place(_stand, "wild_fish", Vector3.ZERO)
	for part: MeshInstance3D in ModelSet.meshes(shoal):
		box = box.merge(part.get_aabb())
	# So what's drawn is where the engine thinks it is, however far it has turned.
	assert_lt(box.get_center().length(), 0.25)
	assert_almost_eq(box.size.x, box.size.z, 0.25)
