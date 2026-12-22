class_name Shapes
extends RefCounted
## Rounded shapes for the first pass of the look test. Real models replace them.

const BEVEL_STEPS := 4


## A box with every edge rounded, standing on y = 0.
static func rounded_box(size: Vector3, radius: float) -> ArrayMesh:
	var half := size * 0.5
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := normal.cross(u)
			var us := _steps(absf(half.dot(u)), radius)
			var vs := _steps(half.dot(v.abs()), radius)
			for a in us:
				for b in vs:
					var on_face := u * a + v * b + normal * half[axis]
					var inner := on_face.clamp(
						-half + Vector3.ONE * radius, half - Vector3.ONE * radius
					)
					var out := (on_face - inner).normalized()
					surface.set_normal(out)
					# Red marks the bevel for the worn edge: 1 when flat, 0 in its middle.
					var flat := smoothstep(0.76, 0.99, out.dot(normal))
					surface.set_color(Color(flat, 1.0, 1.0))
					surface.add_vertex(inner + out * radius + Vector3.UP * half.y)
			_grid_indices(surface, count, us.size(), vs.size())
			count += us.size() * vs.size()
	return surface.commit()


## An egg shape standing on y = 0: a radius for each step up, smoothed.
static func turned(radii: PackedFloat32Array, height: float) -> ArrayMesh:
	var curve := Curve.new()
	curve.max_value = 10.0
	for i in radii.size():
		curve.add_point(Vector2(float(i) / (radii.size() - 1), radii[i]))
	for i in range(1, radii.size() - 1):
		var slope := (radii[i + 1] - radii[i - 1]) * (radii.size() - 1) * 0.5
		curve.set_point_left_tangent(i, slope)
		curve.set_point_right_tangent(i, slope)
	var rings := 28
	var sides := 32
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	for ring in rings:
		var t := float(ring) / (rings - 1)
		for side in sides + 1:
			var angle := TAU * side / sides
			var r := maxf(curve.sample(t), 0.001)
			var slope := curve.sample(minf(t + 0.01, 1.0)) - curve.sample(maxf(t - 0.01, 0.0))
			var rise := (minf(t + 0.01, 1.0) - maxf(t - 0.01, 0.0)) * height
			var out := Vector3(cos(angle), 0.0, sin(angle))
			surface.set_normal((out * rise - Vector3.UP * slope).normalized())
			surface.add_vertex(out * r + Vector3.UP * t * height)
	_grid_indices(surface, 0, rings, sides + 1)
	return surface.commit()


## The triangle under a roof, `depth` long, standing on y = 0.
static func gable(width: float, height: float, depth: float) -> PrismMesh:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(width, height, depth)
	return mesh


## A round terrain whose rings get wider with distance.
static func terrain(radius: float, height_at: Callable) -> ArrayMesh:
	var rings := 260
	var sides := 256
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in rings:
		var r := radius * pow(float(ring) / (rings - 1), 1.9)
		for side in sides + 1:
			var angle := TAU * side / sides
			var at := Vector2(cos(angle), sin(angle)) * r
			var step := 0.05 + r * 0.01
			var here: float = height_at.call(at)
			var slope_x: float = (height_at.call(at + Vector2(step, 0)) - here) / step
			var slope_z: float = (height_at.call(at + Vector2(0, step)) - here) / step
			surface.set_normal(Vector3(-slope_x, 1.0, -slope_z).normalized())
			surface.add_vertex(Vector3(at.x, here, at.y))
	_grid_indices(surface, 0, rings, sides + 1, true)
	return surface.commit()


static func _steps(half: float, radius: float) -> PackedFloat32Array:
	var steps := PackedFloat32Array()
	for i in BEVEL_STEPS + 1:
		steps.append(-half + radius * (1.0 - cos(PI * 0.5 * i / BEVEL_STEPS)) * 1.0)
	for i in range(BEVEL_STEPS, -1, -1):
		steps.append(half - radius * (1.0 - cos(PI * 0.5 * i / BEVEL_STEPS)) * 1.0)
	return steps


static func _grid_indices(
	surface: SurfaceTool, first: int, rows: int, columns: int, flip := false
) -> void:
	for row in rows - 1:
		for column in columns - 1:
			var a := first + row * columns + column
			var b := a + columns
			var corners := (
				[a, b, a + 1, a + 1, b, b + 1] if flip else [a, a + 1, b, a + 1, b + 1, b]
			)
			for index: int in corners:
				surface.add_index(index)
