extends RefCounted
## The hole that the wind of his anger tears in a roof (#725), and the cloth that they pull over it.
## It finds a free spot on any house by itself, away from the chimney, the dormers and the ridge.
##   var torn := TornRoof.put_on(models, house, is_tiled)   # null if it has no roof yet
##   TornRoof.show(torn, is_tiled, true)                    # once they've pulled the cloth over it
## It's a child of the house. Free it when the roof is mended.

const ModelSet := preload("res://client/look/model_set.gd")

const MODEL := "torn_roof"
const ROOF := "roof_lod0"
const NONE := Transform3D(Basis.IDENTITY, Vector3.INF)
## Half as wide and half as high as it is with its cloth, in metres.
const HALF := Vector2(0.92, 0.72)
## A smaller one, where there's no room for a whole one.
const SIZES: Array[float] = [1.0, 0.85, 0.7]
## How steep a roof may be there, in degrees, and how far it may bulge out or in under it.
const FLATTEST := 15.0
const STEEPEST := 68.0
const BULGES := 0.14
## The roof is looked at in squares this wide, and a spot is tried every so many of them.
const SQUARE := 0.12
const EVERY := 2
const UP_THE_ROOF: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]

## Where it goes, for each roof that was looked at before.
static var _known := {}


static func put_on(models: ModelSet, house: Node3D, is_tiled: bool) -> Node3D:
	var place := place_on(house)
	if place == NONE:
		return null
	var torn := models.place(house, MODEL, Vector3.ZERO)
	torn.transform = place
	show(torn, is_tiled, false)
	return torn


## Open to the sky, or with the cloth over it.
static func show(torn: Node3D, is_tiled: bool, is_covered: bool) -> void:
	for mesh: MeshInstance3D in ModelSet.meshes(torn):
		match mesh.name.left(-"_lod0".length()):
			"cloth":
				mesh.visible = is_covered
			"straw":
				mesh.visible = not is_tiled
			"tiles":
				mesh.visible = is_tiled


## Where on this house, in its own space, or NONE.
static func place_on(house: Node3D) -> Transform3D:
	var roof := house.find_child(ROOF, true, false) as MeshInstance3D
	if roof == null:
		return NONE
	if not _known.has(roof.mesh):
		_known[roof.mesh] = _find(roof.mesh)
	return _known[roof.mesh]


static func _find(mesh: Mesh) -> Transform3D:
	var box := mesh.get_aabb()
	var heights := _heights(mesh.get_faces(), box)
	for size in SIZES:
		var best := NONE
		var least := INF
		for x in range(0, heights.size(), EVERY):
			for z in range(0, heights[0].size(), EVERY):
				var at := Vector2(box.position.x, box.position.z) + Vector2(x, z) * SQUARE
				for up in UP_THE_ROOF:
					var tried := _try(heights, box, at, up, size)
					if tried[0] < least:
						least = tried[0]
						best = tried[1]
		if best != NONE:
			return best
	return NONE


## How badly it lies there, INF if it can't, and the place itself.
static func _try(
	heights: Array[PackedFloat32Array], box: AABB, at: Vector2, up: Vector2, size: float
) -> Array:
	var no := [INF, NONE]
	var middle := _height(heights, box, at)
	var rise := _height(heights, box, at + up * 0.4) - _height(heights, box, at - up * 0.4)
	var steep := rise / 0.8
	var angle := atan(steep)
	if not is_finite(steep) or angle < deg_to_rad(FLATTEST) or angle > deg_to_rad(STEEPEST):
		return no
	var across := Vector2(-up.y, up.x)
	var highest := 0.0
	var uneven := 0.0
	for i in range(-3, 4):
		for j in range(-3, 4):
			var along := j / 3.0 * HALF.y * size * cos(angle)
			var there := at + across * i / 3.0 * HALF.x * size + up * along
			var off := (_height(heights, box, there) - middle - along * steep) * cos(angle)
			if not absf(off) < BULGES:
				return no
			highest = maxf(highest, off)
			uneven = maxf(uneven, absf(off))
	var way := Vector3(up.x, steep, up.y).normalized()
	var out := Vector3(-steep * up.x, 1.0, -steep * up.y).normalized()
	var basis := Basis(out.cross(-way), out, -way).scaled_local(Vector3.ONE * size)
	var spot := Vector3(at.x, middle, at.y) + out * highest * 0.7
	# Best where it's even, in the middle of the roof, and on the side that the door is on.
	var off_middle := (at - Vector2(box.get_center().x, box.get_center().z)).dot(across)
	var off_half := absf(middle - box.get_center().y)
	var badly := uneven * 4.0 + absf(off_middle) * 0.12 + off_half * 0.3 + up.y * 0.1
	return [badly, Transform3D(basis, spot)]


## The roof from above: how high it is in each square, or -INF where there's none.
static func _heights(points: PackedVector3Array, box: AABB) -> Array[PackedFloat32Array]:
	var found: Array[PackedFloat32Array] = []
	var deep := ceili(box.size.z / SQUARE) + 1
	for x in ceili(box.size.x / SQUARE) + 1:
		var row := PackedFloat32Array()
		row.resize(deep)
		row.fill(-INF)
		found.append(row)
	for i in range(0, points.size(), 3):
		var corners: Array[Vector3] = []
		for k in 3:
			corners.append((points[i + k] - box.position) / Vector3(SQUARE, 1.0, SQUARE))
		var a := Vector2(corners[0].x, corners[0].z)
		var b := Vector2(corners[1].x, corners[1].z)
		var c := Vector2(corners[2].x, corners[2].z)
		var twice := (b - a).cross(c - a)
		if absf(twice) < 0.0001:
			continue
		var low := a.min(b).min(c).ceil()
		var high := a.max(b).max(c).floor()
		for x in range(int(low.x), int(high.x) + 1):
			for z in range(int(low.y), int(high.y) + 1):
				var here := Vector2(x, z)
				var to_c := (b - a).cross(here - a) / twice
				var to_b := (here - a).cross(c - a) / twice
				if to_b < 0.0 or to_c < 0.0 or to_b + to_c > 1.0:
					continue
				var high_here := (
					corners[0].y * (1.0 - to_b - to_c) + corners[1].y * to_b + corners[2].y * to_c
				)
				found[x][z] = maxf(found[x][z], high_here + box.position.y)
	return found


static func _height(heights: Array[PackedFloat32Array], box: AABB, at: Vector2) -> float:
	var x := roundi((at.x - box.position.x) / SQUARE)
	var z := roundi((at.y - box.position.z) / SQUARE)
	if x < 0 or z < 0 or x >= heights.size() or z >= heights[0].size():
		return -INF
	return heights[x][z]
