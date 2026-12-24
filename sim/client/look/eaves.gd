extends Node3D
## Rain that drips off the roofs, all along their lower edges and down to the ground. One node for
## the whole village:
##   var eaves := Eaves.new(palette)
##   add_child(eaves)
##   eaves.show_roofs(buildings)   # the finished ones: again when one's added, moved or gone
##   eaves.rain(rain, wet)         # both from 0 to 1. It goes on dripping for a while afterwards
## It finds a roof's edge by itself, in whatever part is called `roof`. The first time
## that takes some milliseconds for each kind of house, so they come over the next frames.

const Palette := preload("res://client/look/palette.gd")

const ROOF := "roof"
## One spot for so many metres of the edge, how deep the edge is, and how much it may go up and
## down.
const EVERY := 0.42
const DEEP := 0.35
const UNEVEN := 0.35
## Nothing drips that's so close to the ground.
const LOWEST := 0.5
const AFTER_RAIN := 0.22
const SPLASH := Vector2(0.13, 0.10)
const DROP := Vector2(0.016, 0.045)
const SEEN_UP_TO := 34.0
## So long it may look for edges in one frame, in milliseconds. At least one roof is done.
const LOOKS_FOR := 1.5

## Where it drips, for each mesh that was looked at before.
static var _known := {}

var _paint := ShaderMaterial.new()
var _mesh: Mesh
var _dripping: Array[MultiMeshInstance3D] = []
var _waiting := []  # buildings whose roofs come with the next frames


func _init(palette: Palette) -> void:
	name = "Eaves"
	_paint.shader = load("res://client/look/shaders/eaves.gdshader")
	_mesh = _drop_and_splash()
	recolor(palette)
	rain(0.0, 0.0)


## After the season has changed.
func recolor(palette: Palette) -> void:
	_paint.set_shader_parameter("color", palette.color("snow"))


func rain(amount: float, wet: float) -> void:
	var drips := maxf(clampf(amount, 0.0, 1.0), clampf(wet, 0.0, 1.0) * AFTER_RAIN)
	_paint.set_shader_parameter("amount", drips)
	visible = drips > 0.01


func show_roofs(buildings: Array[Node3D]) -> void:
	for old in _dripping:
		old.queue_free()
	_dripping.clear()
	_waiting = buildings.duplicate()
	set_process(true)


func _process(_delta: float) -> void:
	var until := Time.get_ticks_usec() + int(LOOKS_FOR * 1000.0)
	while not _waiting.is_empty():
		_do_next()
		if Time.get_ticks_usec() >= until:
			return
	set_process(false)


## All that wait, at once.
func finish() -> void:
	while not _waiting.is_empty():
		_do_next()


## Somebody may have taken the house away since.
func _do_next() -> void:
	var building: Variant = _waiting.pop_back()
	if is_instance_valid(building):
		_drip_from(building)


func _drip_from(building: Node3D) -> void:
	var roof := _roof(building)
	var spots: Array[Vector3] = []
	if roof != null:
		spots = edge_of(roof.mesh)
	if not spots.is_empty():
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = _mesh
		many.instance_count = spots.size()
		for i in spots.size():
			many.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
			many.set_instance_custom_data(i, Color(spots[i].y, 0.0, 0.0))
		var drips := MultiMeshInstance3D.new()
		drips.multimesh = many
		drips.material_override = _paint
		drips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var box := roof.get_aabb()
		box.size.y += box.position.y + 1.0
		box.position.y = -1.0
		drips.custom_aabb = box.grow(0.3)
		drips.visibility_range_end = SEEN_UP_TO + maxf(box.size.x, box.size.z)
		add_child(drips)
		drips.global_transform = roof.global_transform
		_dripping.append(drips)


## Every spot along a roof where water runs off: its lowest points on each side. On a gable that's
## only its two corners.
static func edge_of(mesh: Mesh) -> Array[Vector3]:
	if _known.has(mesh):
		return _known[mesh]
	var points := mesh.get_faces()
	var box := mesh.get_aabb()
	var found: Array[Vector3] = []
	for along: int in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		var out: int = Vector3.AXIS_Z if along == Vector3.AXIS_X else Vector3.AXIS_X
		var count := maxi(roundi(box.size[along] / EVERY), 1)
		for side: float in [box.position[out], box.end[out]]:
			var lowest: Array[Vector3] = []
			lowest.resize(count)
			lowest.fill(Vector3.INF)
			for point in points:
				if absf(point[out] - side) < DEEP:
					var share := (point[along] - box.position[along]) / box.size[along]
					var place := clampi(int(share * count), 0, count - 1)
					if point.y < lowest[place].y:
						lowest[place] = point
			var least := INF
			for point in lowest:
				least = minf(least, point.y)
			for i in count:
				if lowest[i].y > maxf(least, LOWEST) + UNEVEN or lowest[i].y < LOWEST:
					continue
				var spot := lowest[i]
				if found.all(
					func(other: Vector3) -> bool: return other.distance_to(spot) > EVERY * 0.4
				):
					found.append(spot)
	_known[mesh] = found
	return found


static func _roof(building: Node3D) -> MeshInstance3D:
	for mesh: MeshInstance3D in building.find_children(
		ROOF + "_lod0", "MeshInstance3D", true, false
	):
		if mesh.visible:
			return mesh
	return null


## Two squares in one mesh, so that a drop and its splash always belong together.
func _drop_and_splash() -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for kind in 2:
		var size := SPLASH if kind == 1 else DROP
		tool.set_color(Color(kind, 0.0, 0.0))
		for corner: Vector2 in [
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)
		]:
			tool.set_uv(Vector2(corner.x, 1.0 - corner.y))
			tool.add_vertex(Vector3((corner.x - 0.5) * size.x, corner.y * size.y, 0.0))
	return tool.commit()
