extends GutTest
## The cloak that goes from parent to child, with a patch for each generation (#533).

const Materials := preload("res://client/look/materials.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const People := preload("res://client/look/people.gd")

const TOM := {"trade": "farmer", "family": "green", "size": "adult"}

var _library: ModelLibrary
var _people: People


func before_each() -> void:
	_library = ModelLibrary.new()
	_people = _library.people()


func _parts(cloak: Variant, season := "winter", weather := "clear") -> Array[String]:
	var who := TOM.duplicate()
	if cloak != null:
		who["cloak"] = cloak
	return _people.parts(_people.dressed(who, season, weather))


func test_a_cloak_is_worn_over_the_winter_clothes_and_not_with_a_fur() -> void:
	assert_has(_parts(null), "fur")
	var shown := _parts(["orange"])
	assert_does_not_have(shown, "fur")
	for part: String in ["cloak", "patch_1", "scarf", "mittens", "tunic"]:
		assert_has(shown, part)
	assert_does_not_have(_parts(["orange"], "autumn", "storm"), "cape", "one is enough")


func test_every_generation_adds_a_patch_and_the_last_four_show() -> void:
	var all := ["orange", "green", "snow", "clothes_warm", "stone", "lamplight"]
	for count in range(1, 7):
		var who := {"cloak": all.slice(0, count)}
		assert_eq(People.patches(who).values(), all.slice(maxi(count - 4, 0), count))
	assert_eq(People.patches({}), {}, "without a cloak")


func test_each_patch_has_its_own_familys_colour() -> void:
	var village: Node3D = add_child_autofree(Node3D.new())
	var who := TOM.merged({"cloak": ["orange", "snow"]})
	var tom := _people.place(village, who, Vector3.ZERO)
	var order: PackedStringArray = _library.materials().palette.order
	var found := {}
	for mesh: MeshInstance3D in ModelSet.meshes(tom):
		if mesh.name.ends_with("_lod0"):
			var colour: int = mesh.get_instance_shader_parameter("own_accent")
			found[String(mesh.name).left(-5)] = order[colour]
	assert_eq([found["patch_1"], found["patch_2"]], ["orange", "snow"])
	assert_eq(found["body"], "green", "and nothing else changes")
	assert_false(found.has("patch_3"))


func test_both_sizes_of_grown_people_have_one() -> void:
	var village: Node3D = add_child_autofree(Node3D.new())
	for size: String in ["adult", "elder"]:
		var who := {"size": size, "cloak": ["orange", "snow", "green", "stone"]}
		var names := ModelSet.meshes(_people.place(village, who, Vector3.ZERO)).map(
			func(mesh: Node) -> String: return mesh.name
		)
		assert_has(names, "cloak_lod2", "a patch is too small to see from there")
		for part: String in ["cloak", "patch_1", "patch_2", "patch_3", "patch_4"]:
			for level in 2:
				assert_has(names, "%s_lod%d" % [part, level])
