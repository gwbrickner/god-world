extends Node3D
## Strings of flags over the square for some days after a wedding, from the well to the houses
## round it and from house to house, and the garland round a married couple's door, which gets
## fuller with every year.
##   var flags := WeddingFlags.new(models, well, houses, in_the_way, height_at, ["red", "blue"])
##   village.add_child(flags)
##   flags.show_share(1.0)      # 0.5 is half of the strings: they go up and come down one by one
##   WeddingFlags.garland(models, house, years)
## `well` and `houses` are models that are in the scene already. `in_the_way` are boxes that no
## string may go through: other houses, trees. `height_at` gives the ground's height at x and z.

## How high a string is tied, in metres above the ground, or as a share of a low house.
const ModelSet := preload("res://client/look/model_set.gd")
const BigDays := preload("res://client/look/big_days.gd")

const HIGH := 3.3
const OF_A_HOUSE := 0.7
const OF_THE_WELL := 0.86
## From wall to wall, in metres.
const SHORTEST := 2.5
const LONGEST := 22.0
const MOST := 12
const PER_HOUSE := 3
const AT_THE_WELL := 7
## No house farther away than this from the well has any.
const AROUND := 28.0
## The tips of the flags stay so high above the ground: over everybody's head.
const HEAD_ROOM := 1.65
## A village without a well has a campfire in its middle. That's lower than this, and nothing is
## tied to it: the strings go round it from house to house.
const LOWEST_WELL := 2.6
## How long and how far apart the flags are. They're bigger than at a festival, so that one sees
## them from above.
const FLAG := 0.55
const SIZE := 1.5
const APART := 0.52
const PIECE := 0.5
## Where the ground is too high for one long string, a pole with a cloth holds it up halfway,
## a step beside the way that people take.
const POLE := 2.95
const BESIDE := 1.7
const POLE_ROOM := 0.7
## Two strings at one house aren't nearer to each other than this, in degrees.
const FAN := 24.0
## For the kinds of doors: the top of the frame, seen from the spot `door`, and how much wider
## and higher than most it is. A long house has a lower one.
const DOORS := {
	"": [Vector3(0.0, 1.85, -0.50), 1.0, 1.0],
	"long": [Vector3(0.0, 1.695, -0.455), 1.0, 0.915],
	"grand_house": [Vector3(0.0, 2.015, -0.71), 1.12, 1.09],
}
const YEARS := 10

## Each string's ends, those at the well first. One with a pole is two strings.
var strings: Array = []

var _many: Array[MultiMeshInstance3D] = []
var _until: Array = []  # for each string, how many of each kind there are up to its end
var _poles := {}  # the number of the first string at it -> the pole


func _init(
	models: ModelSet,
	well: Node3D,
	houses: Array[Node3D],
	in_the_way: Array[AABB],
	height_at: Callable,
	colours: Array
) -> void:
	strings = _find(well, houses, in_the_way, height_at)
	for i in strings.size() - 1:
		if strings[i][1] == strings[i + 1][0]:
			var foot: Vector3 = strings[i][1] + Vector3.DOWN * POLE
			var colour: String = colours[_poles.size() % colours.size()]
			_poles[i] = BigDays.banner(models, self, colour, foot, rad_to_deg(foot.x))
	var kinds := {"string": []}
	for colour: String in colours:
		kinds[colour] = []
	for ends: Array in strings:
		_lay(ends[0], ends[1], kinds, colours)
		_until.append(kinds.values().map(func(all: Array) -> int: return all.size()))
	for kind: String in kinds:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = (
			models.shared_mesh("string")
			if kind == "string"
			else models.shared_mesh("pennant", "", kind + "_lod0")
		)
		many.instance_count = kinds[kind].size()
		for i in many.instance_count:
			many.set_instance_transform(i, kinds[kind][i])
		var shown := MultiMeshInstance3D.new()
		shown.multimesh = many
		shown.set_instance_shader_parameter(
			"sways", 0.0 if kind == "string" else ModelSet.sway("pennant")
		)
		add_child(shown)
		_many.append(shown)


## How many of the strings hang, from 0 to 1.
func show_share(share: float) -> void:
	var count := ceili(clampf(share, 0.0, 1.0) * strings.size())
	for i: int in _poles:
		_poles[i].visible = i < count
	for i in _many.size():
		_many[i].visible = count > 0
		if count > 0:
			_many[i].multimesh.visible_instance_count = _until[count - 1][i]


## Hangs the garland round a house's door, as it is after so many years, or changes the one
## that's there.
static func garland(models: ModelSet, house: Node3D, years: int) -> Node3D:
	var hung: Node3D = house.find_child("DoorGarland", true, false)
	if hung == null:
		var door: Node3D = house.find_child("door", true, false)
		if door == null:
			return null
		var whole := door.owner as Node3D
		var model := whole.scene_file_path.get_file().get_basename()
		# The spot of a long house is turned, although its door looks the same way as the others.
		var kind := "long" if absf(door.rotation.y) > 0.1 else model if model in DOORS else ""
		var how: Array = DOORS[kind]
		hung = models.place(whole, "door_garland", door.position + how[0])
		hung.scale = Vector3(how[1], how[2], 1.0)
		hung.name = "DoorGarland"
	for mesh: MeshInstance3D in ModelSet.meshes(hung):
		mesh.visible = int(String(mesh.name).left(-5).trim_prefix("year_")) <= years
	return hung


## Those at the well first, then the shortest ones, and none that crosses another.
static func _find(
	well: Node3D, houses: Array[Node3D], in_the_way: Array[AABB], height_at: Callable
) -> Array:
	var middle := well.global_position
	var near: Array[Node3D] = []
	if ModelSet.box(well).end.y > LOWEST_WELL:
		near.append(well)
	for house in houses:
		if house.global_position.distance_to(middle) < AROUND:
			near.append(house)
	var pairs := []
	for i in near.size():
		for k in range(i + 1, near.size()):
			var far := near[i].global_position.distance_to(near[k].global_position)
			if far < LONGEST + 6.0:
				pairs.append([0 if near[i] == well else 1, far, i, k])
	pairs.sort()
	var found := []
	var used := {}
	for house in near:
		used[house] = []
	for pair: Array in pairs:
		if found.size() >= MOST:
			break
		var a := near[pair[2]]
		var b := near[pair[3]]
		var most := AT_THE_WELL if a == well else PER_HOUSE
		var way := _flat(b.global_position - a.global_position)
		if used[a].size() >= most or used[b].size() >= PER_HOUSE:
			continue
		if _is_beside(used[a], way) or _is_beside(used[b], -way):
			continue
		var high := OF_THE_WELL if a == well else OF_A_HOUSE
		var ends := [_tie(a, b.global_position, high), _tie(b, a.global_position, OF_A_HOUSE)]
		var hung := _hung(ends, found, in_the_way, height_at)
		found.append_array(hung)
		if not hung.is_empty():
			used[a].append(way)
			used[b].append(-way)
	return found


## One string, or two with a pole between them, or none when there's no room.
static func _hung(
	ends: Array, others: Array, in_the_way: Array[AABB], height_at: Callable
) -> Array:
	if not ends[0].is_finite() or not ends[1].is_finite():
		return []
	if _is_clear(ends, others, in_the_way, height_at):
		return [ends]
	var beside := _flat(ends[1] - ends[0]).normalized().orthogonal() * BESIDE
	for side: float in [1.0, -1.0]:
		var at := _flat((ends[0] + ends[1]) / 2.0) + beside * side
		var foot := Vector3(at.x, height_at.call(at.x, at.y), at.y)
		var top := foot + Vector3.UP * POLE
		var is_free := not in_the_way.any(
			func(box: AABB) -> bool: return box.grow(POLE_ROOM).has_point(foot + Vector3.UP)
		)
		var halves := [[ends[0], top], [top, ends[1]]]
		if is_free and halves.all(_is_clear.bind(others, in_the_way, height_at)):
			return halves
	return []


static func _flat(way: Vector3) -> Vector2:
	return Vector2(way.x, way.z)


static func _is_beside(others: Array, way: Vector2) -> bool:
	return others.any(func(one: Vector2) -> bool: return absf(one.angle_to(way)) < deg_to_rad(FAN))


## Where a string from over there meets the house, or Vector3.INF.
static func _tie(house: Node3D, there: Vector3, share: float) -> Vector3:
	var meshes: Array = ModelSet.meshes(house).filter(
		func(mesh: Node) -> bool: return mesh.name.ends_with("_lod1") and mesh.visible
	)
	var top := 0.0
	for mesh: MeshInstance3D in meshes:
		top = maxf(top, mesh.get_aabb().end.y)
	var into := house.global_position + Vector3.UP * minf(HIGH, top * share)
	var from := Vector3(there.x, into.y, there.z)
	var best := Vector3.INF
	for mesh: MeshInstance3D in meshes:
		var here := mesh.global_transform.affine_inverse()
		var hit := mesh.mesh.generate_triangle_mesh().intersect_segment(here * from, here * into)
		if hit.is_empty():
			continue
		var at: Vector3 = mesh.global_transform * (hit["position"] as Vector3)
		if at.distance_squared_to(from) < best.distance_squared_to(from):
			best = at
	# A little inside, so that it's tied to something.
	return best + (into - from).normalized() * 0.06 if best.is_finite() else best


static func _is_clear(
	ends: Array, others: Array, in_the_way: Array[AABB], height_at: Callable
) -> bool:
	var from: Vector3 = ends[0]
	var to: Vector3 = ends[1]
	var far := from.distance_to(to)
	if far < SHORTEST or far > LONGEST:
		return false
	for other: Array in others:
		if Geometry2D.segment_intersects_segment(
			_flat(from), _flat(to), _flat(other[0]), _flat(other[1])
		):
			return false
	# The first thing it meets at both houses is where it's tied, so they aren't in the way.
	var others_there := in_the_way.filter(
		func(box: AABB) -> bool: return not box.has_point(from) and not box.has_point(to)
	)
	var steps := ceili(far / 0.25)
	for i in range(2, steps - 1):
		var at := point_on(from, to, float(i) / steps)
		if at.y - FLAG < float(height_at.call(at.x, at.z)) + HEAD_ROOM:
			return false
		for box: AABB in others_there:
			if box.grow(0.15).has_point(at) or box.has_point(at + Vector3.DOWN * FLAG):
				return false
	return true


## Where a string is after a share of its way.
static func point_on(from: Vector3, to: Vector3, t: float) -> Vector3:
	# A long one is pulled tighter, or people would walk into it.
	var slack := minf(0.10 + from.distance_to(to) * 0.035, 0.5)
	return from.lerp(to, t) + Vector3.DOWN * slack * 4.0 * t * (1.0 - t)


static func _lay(from: Vector3, to: Vector3, kinds: Dictionary, colours: Array) -> void:
	var length := from.distance_to(to)
	var count := maxi(roundi(length / PIECE), 2)
	for i in count:
		var a := point_on(from, to, float(i) / count)
		var b := point_on(from, to, float(i + 1) / count)
		var along := (b - a).normalized()
		var side := along.cross(Vector3.UP).normalized()
		var turned := Basis(along * a.distance_to(b) / PIECE, side.cross(along), side)
		kinds["string"].append(Transform3D(turned, (a + b) / 2.0))
	var turn := Basis(Vector3.UP, atan2(-(to.z - from.z), to.x - from.x)).scaled(Vector3.ONE * SIZE)
	var flags := maxi(floori((length - 0.3) / APART), 1)
	for i in flags:
		var at := point_on(from, to, (i + 0.5) / flags)
		kinds[colours[i % colours.size()]].append(Transform3D(turn, at))
