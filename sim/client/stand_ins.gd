extends RefCounted
## Plain boxes and discs for whatever has no model, so that nothing is ever missing on the island.

const GRASS := Color("7fb069")
const HOUSE := Color("c98b5e")
const SITE := Color("d9c7a0")
const OTHER_PLACE := Color("9aa0a6")
const PLACE_HEIGHT := 3.0
const LOW_PLACE_HEIGHT := 1.0
const SITE_HEIGHT := 0.2  # with nothing built yet


## Houses are boxes and everything else is round. Both stay inside the circle
## that villagers walk around.
static func of_place(place: Dictionary) -> MeshInstance3D:
	var radius: float = place["radius"]
	var provides: Array = place["provides"]
	var height := LOW_PLACE_HEIGHT if provides.is_empty() else PLACE_HEIGHT
	var is_house := "sleep" in provides
	var mesh: PrimitiveMesh
	if "building" in place:
		height = PLACE_HEIGHT
		mesh = BoxMesh.new()
		mesh.size = Vector3(place["w"], height, place["d"])
	elif is_house:
		mesh = BoxMesh.new()
		mesh.size = Vector3(radius * sqrt(2.0), height, radius * sqrt(2.0))
	else:
		mesh = CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
	var spot := Vector3(place["x"], height / 2.0, place["z"])
	return shape(mesh, HOUSE if is_house else OTHER_PLACE, spot)


static func shape(mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = material
	made.position = at
	return made
