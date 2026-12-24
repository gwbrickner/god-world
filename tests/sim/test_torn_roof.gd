extends GutTest
## The hole in a roof and its cloth (#725): on every house there's a spot where it lies well.

const ModelSet := preload("res://client/look/model_set.gd")
const Paints := preload("res://client/look/paints.gd")
const Palette := preload("res://client/look/palette.gd")
const TornRoof := preload("res://client/look/torn_roof.gd")

const FOLDERS: Array[String] = ["medieval", "renaissance"]

var _models := ModelSet.new(Paints.new(Palette.new("summer")))


## Every home of every era, in all its shapes.
func _homes() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for folder in FOLDERS:
		for file in DirAccess.get_files_at("res://models/" + folder):
			var name := file.trim_suffix(".glb.import").trim_suffix(".import").trim_suffix(".glb")
			var bare := name.rstrip("_0123456789")
			if file.ends_with(".import") and bare in ["house", "house_tiled", "grand_house"]:
				var scene: PackedScene = load("res://models/%s/%s.glb" % [folder, name])
				var home: Node3D = add_child_autofree(scene.instantiate())
				home.name = name
				found.append(home)
	return found


func test_there_is_a_spot_on_every_home() -> void:
	var homes := _homes()
	assert_gte(homes.size(), 16)
	for home in homes:
		var place := TornRoof.place_on(home)
		assert_ne(place, TornRoof.NONE, home.name)
		if place == TornRoof.NONE:
			continue
		var size := place.basis.get_scale().x
		assert_between(size, TornRoof.SIZES[-1] - 0.01, 1.01, home.name)
		assert_gt(place.basis.determinant(), 0.0, "not inside out")
		var out := place.basis.y.normalized()
		assert_between(rad_to_deg(out.angle_to(Vector3.UP)), 14.0, 69.0, home.name)
		assert_lt(place.basis.z.y, 0.0, "its top is up the roof")
		_lies_on(home, place)


## Nothing of the roof sticks out through the cloth, and it doesn't hang in the air.
func _lies_on(home: Node3D, place: Transform3D) -> void:
	var roof: MeshInstance3D = home.find_child(TornRoof.ROOF, true, false)
	var into := place.affine_inverse()
	var most := -INF
	for point in roof.mesh.get_faces():
		var there := into * point
		if absf(there.x) < TornRoof.HALF.x and absf(there.z) < TornRoof.HALF.y:
			most = maxf(most, there.y)
	assert_between(most, -0.12, 0.2, home.name)


func test_what_shows() -> void:
	var home: Node3D = _homes()[0]
	for is_tiled: bool in [false, true]:
		var torn := TornRoof.put_on(_models, home, is_tiled)
		assert_eq(_shown(torn), ["hole", "tiles" if is_tiled else "straw"])
		TornRoof.show(torn, is_tiled, true)
		assert_true("cloth" in _shown(torn))
		torn.free()


func _shown(torn: Node3D) -> Array:
	var found := []
	for mesh: MeshInstance3D in ModelSet.meshes(torn):
		if mesh.visible and mesh.name.ends_with("_lod0"):
			found.append(mesh.name.left(-"_lod0".length()))
	found.sort()
	return found


func test_what_has_no_roof_has_no_hole() -> void:
	var well := _models.place(add_child_autofree(Node3D.new()), "cart", Vector3.ZERO)
	assert_null(TornRoof.put_on(_models, well, false))
