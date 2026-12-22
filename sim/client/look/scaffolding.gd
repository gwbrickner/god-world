extends RefCounted
## Puts scaffolding along a building that's going up, whatever its size: 2 metre bays from
## models/scaffold.glb in a row, each stretched a little so that they fill the side exactly.

const ModelSet := preload("res://client/look/model_set.gd")

const BAY := 2.0
## Which way each side looks. A building's door is at the front.
const SIDES := {
	"front": Vector3.BACK, "back": Vector3.FORWARD, "left": Vector3.LEFT, "right": Vector3.RIGHT
}
## Room between the straw that hangs over and the posts.
const GAP := 0.02


## `box` is all of the building with its roof, seen from its own middle, so nothing is in the way
## later. The upper floor comes once they work above the walls. The first side gets the ladder.
static func put(
	models: ModelSet, building: Node3D, box: AABB, sides: Array, has_upper: bool
) -> Node3D:
	var all := Node3D.new()
	building.add_child(all)
	for side: String in sides:
		var out: Vector3 = SIDES[side]
		var along := out.cross(Vector3.DOWN)
		var length := absf(box.size.dot(along))
		var bays := maxi(roundi(length / BAY), 1)
		var middle := box.get_center() * (Vector3.ONE - Vector3.UP)
		var edge := middle + out * (absf(box.size.dot(out)) / 2.0 + GAP)
		for i in bays:
			var at := edge + along * length * ((i + 0.5) / bays - 0.5)
			var turn := rad_to_deg(atan2(out.x, out.z))
			var bay := models.place(all, "scaffold", at, turn)
			bay.scale.x = length / bays / BAY
			for mesh: MeshInstance3D in ModelSet.meshes(bay):
				var part := String(mesh.name).left(-5)
				mesh.visible = (
					(has_upper or not part.begins_with("upper"))
					and (i == bays - 1 or not part.ends_with("end"))
					and (part != "ladder" or (side == sides[0] and i == bays / 2))
				)
	return all
