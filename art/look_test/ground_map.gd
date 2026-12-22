class_name GroundMap
extends RefCounted
## Marks on the ground round a village, kept in one small texture for the ground shader:
## red is how much feet have worn the grass away, green how dark it is beside a wall.
## The game can draw its own worn paths the same way, from where villagers really walk.

const WIDE := 512

var middle: Vector2
var size: float

var _marks := PackedByteArray()


func _init(around: Vector2, across: float) -> void:
	middle = around
	size = across
	_marks.resize(WIDE * WIDE * 2)


## A trail through these points, most worn along its middle.
func trail(points: PackedVector2Array, width: float, strength: float) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var reach := Vector2.ONE * width
		_mark(
			Rect2(a, Vector2.ZERO).expand(b).grow(width),
			0,
			func(at: Vector2) -> float:
				var near := Geometry2D.get_closest_point_to_segment(at, a, b)
				return strength * (1.0 - at.distance_to(near) / reach.x)
		)


## A round place where everybody stands about.
func circle(at: Vector2, inner: float, outer: float) -> void:
	_mark(
		Rect2(at, Vector2.ZERO).grow(outer),
		0,
		func(spot: Vector2) -> float: return 1.0 - smoothstep(inner, outer, spot.distance_to(at))
	)


## Shade and a little bare earth along the walls of a building.
func building(at: Vector2, turn: float, half: Vector2) -> void:
	var area := Rect2(at, Vector2.ZERO).grow(half.length() + 1.6)
	_mark(
		area,
		1,
		func(spot: Vector2) -> float: return 1.0 - smoothstep(-0.2, 1.5, off(spot, at, turn, half))
	)
	_mark(
		area,
		0,
		func(spot: Vector2) -> float:
			return 0.5 * (1.0 - smoothstep(0.1, 0.9, off(spot, at, turn, half)))
	)


## How far a spot is from a turned box: less than nothing inside it.
static func off(spot: Vector2, at: Vector2, turn: float, half: Vector2) -> float:
	var out := (spot - at).rotated(deg_to_rad(turn)).abs() - half
	return out.max(Vector2.ZERO).length() + minf(maxf(out.x, out.y), 0.0)


func worn_at(at: Vector2) -> float:
	var pixel := Vector2i(((at - middle) / size + Vector2(0.5, 0.5)) * WIDE)
	if pixel.x < 0 or pixel.y < 0 or pixel.x >= WIDE or pixel.y >= WIDE:
		return 0.0
	return _marks[(pixel.y * WIDE + pixel.x) * 2] / 255.0


func show_on(ground: ShaderMaterial) -> void:
	var image := Image.create_from_data(WIDE, WIDE, false, Image.FORMAT_RG8, _marks)
	ground.set_shader_parameter("marks_map", ImageTexture.create_from_image(image))
	ground.set_shader_parameter("marks_area", Vector3(middle.x, middle.y, size))


func _mark(area: Rect2, channel: int, value: Callable) -> void:
	var low := ((area.position - middle) / size + Vector2(0.5, 0.5)) * WIDE
	var high := ((area.end - middle) / size + Vector2(0.5, 0.5)) * WIDE
	for y in range(maxi(int(low.y), 0), mini(ceili(high.y), WIDE)):
		for x in range(maxi(int(low.x), 0), mini(ceili(high.x), WIDE)):
			var at := (Vector2(x + 0.5, y + 0.5) / WIDE - Vector2(0.5, 0.5)) * size + middle
			var i := (y * WIDE + x) * 2 + channel
			_marks[i] = maxi(_marks[i], int(clampf(value.call(at), 0.0, 1.0) * 255.0))
