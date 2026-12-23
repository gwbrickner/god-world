extends GutTest
## How the animals look in the dark (#630).

const Animals := preload("res://client/look/animals.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const ModelSet := preload("res://client/look/model_set.gd")


## White wool and a ginger cat would glow like lamps with all the moonlight people get.
func test_they_get_less_moonlight_than_people_but_are_no_things() -> void:
	var materials: RefCounted = ModelLibrary.new().materials()
	var models := ModelSet.new(materials.paints)
	var animals := Animals.new(models, materials.palette)
	var pen := Node3D.new()
	add_child_autofree(pen)
	var kinds: Array = animals.data.keys().filter(models.has_model)
	assert_gt(kinds.size(), 5)
	for kind: String in kinds:
		var beast := animals.place(pen, {"kind": kind}, Vector3.ZERO)
		for mesh: MeshInstance3D in ModelSet.meshes(beast):
			var light: float = mesh.get_instance_shader_parameter("person")
			assert_between(light, 0.5, 0.7, "%s, %s" % [kind, mesh.name])
			assert_eq(mesh.get_instance_shader_parameter("catches_snow"), 0.0, kind)
