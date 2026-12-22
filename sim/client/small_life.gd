extends Node3D
## Small life with no meaning for the game, only in the app: birds that fly up when somebody
## comes near, butterflies over the flowers, and fireflies on summer nights. Never more than two
## kinds at once and only a few of each, so that people stand out (#445).

const Bird := preload("res://client/bird.gd")
const Hills := preload("res://client/hills.gd")
const Materials := preload("res://client/look/materials.gd")
const Plants := preload("res://client/plants.gd")

const EFFECT := "life"
const BIRDS := 8
const FLOCK := 4
const BUTTERFLIES := 9
const FIREFLIES := 26

## How close somebody may come to a bird, and how far away birds go, in metres.
const SHY := 3.2
const FLIES := Vector2(9.0, 22.0)
## They stay this close to the camera, or they'd be there for nobody.
const AROUND := 32.0
const SKY := 16.0
## So many seconds they stay in one spot.
const STAYS := Vector2(14.0, 45.0)
const LEAST_STAY := 4.0
## Butterflies and fireflies closer to the camera than this and farther than that.
const NEAR := Vector2(3.0, 12.0)
const TOO_FAR := 20.0
const COMES_IN := 1.5
## How often it's looked at who's near, in seconds.
const EVERY := 0.2
const TRIES := 12
const WARM: Array[String] = ["spring", "summer"]


## Birds that go around together.
class Flock:
	extends RefCounted
	var birds: Array[Bird] = []
	var at := Vector2.ZERO
	var leaves_in := 0.0
	var has_sat := 0.0
	var is_here := false


## One butterfly or firefly.
class Flutter:
	extends RefCounted
	var at := Vector2.INF
	var there := 0.0  # from 0 to 1, how far it has come in
	var own := 0.0


var _hills: Hills
var _plants: Plants
var _flocks: Array[Flock] = []
var _butterflies: Array[Flutter] = []
var _fireflies: Array[Flutter] = []
var _drawn := {}  # which array -> its MultiMeshInstance3D
var _bird_paint := ShaderMaterial.new()
var _trodden: Array[Rect2] = []
var _strength := 1.0
var _wait := 0.0
var _random := RandomNumberGenerator.new()


func _init(hills: Hills, plants: Plants) -> void:
	_hills = hills
	_plants = plants
	_bird_paint.shader = load("res://client/look/shaders/bird.gdshader")
	for i in BIRDS / FLOCK:
		var flock := Flock.new()
		for n in FLOCK:
			var bird := Bird.new(i * FLOCK + n + 1, _bird_paint)
			bird.visible = false
			flock.birds.append(bird)
			add_child(bird)
		_flocks.append(flock)
	for i in BUTTERFLIES:
		_butterflies.append(Flutter.new())
	for i in FIREFLIES:
		_fireflies.append(Flutter.new())
	for flutter: Flutter in _butterflies + _fireflies:
		flutter.own = _random.randf()


func use_materials(materials: Materials) -> void:
	_strength = materials.strength(EFFECT)
	var palette := materials.palette
	_bird_paint.set_shader_parameter("back", palette.color("timber"))
	_bird_paint.set_shader_parameter("belly", palette.color("wall_shaded"))
	for old: Node in _drawn.values():
		old.queue_free()
	_drawn = {
		false:
		_draw(BUTTERFLIES, 0.0, palette.color("lamplight-light"), palette.color("sky-light")),
		true: _draw(FIREFLIES, 1.0, palette.color("lamplight"), palette.color("lamplight-light")),
	}


## Cells of paths and yards.
func land_on(trodden: Array[Rect2]) -> void:
	_trodden = trodden


## Who's here depends on the season, the hour and the weather. `people` is where everybody is.
func go(delta: float, look: Dictionary, season: String, camera: Vector3, people: Array) -> void:
	if look.is_empty() or _drawn.is_empty():
		return
	var is_dry: bool = look["rain"] + look["snowfall"] < 0.25 and look["wind"] < 0.8
	var is_day: bool = look["stars"] < 0.2 and look["lamps"] < 0.7
	_wait -= delta
	var looks_around := _wait <= 0.0
	if looks_around:
		_wait = EVERY
	for i in _flocks.size():
		var may_be_here := is_day and is_dry and i < roundi(_flocks.size() * _strength)
		_go_flock(_flocks[i], delta, may_be_here, camera, people if looks_around else [])
	var flies: bool = is_day and is_dry and look["flowers"] > 0.4 and season in WARM
	_go_flutters(_butterflies, false, delta, flies, camera)
	var shines: bool = look["stars"] > 0.6 and is_dry and season == "summer"
	_go_flutters(_fireflies, true, delta, shines, camera)


## How many are here, for tests: birds, butterflies or fireflies.
func count(kind: String) -> int:
	if kind == "birds":
		return _flocks.filter(func(flock: Flock) -> bool: return flock.is_here).size() * FLOCK
	var flutters := _butterflies if kind == "butterflies" else _fireflies
	return flutters.filter(func(one: Flutter) -> bool: return one.there > 0.0).size()


func _go_flock(
	flock: Flock, delta: float, may_be_here: bool, camera: Vector3, people: Array
) -> void:
	var around := Vector2(camera.x, camera.z)
	var is_flying := false
	for bird in flock.birds:
		if bird.visible:
			bird.go(delta, _hills.height_at)
			is_flying = is_flying or bird.is_flying
	if is_flying:
		return
	if not flock.is_here:
		for bird in flock.birds:
			bird.visible = false
		var place := _place_to_land(around)
		if may_be_here and place.is_finite():
			_come(flock, place)
		return
	flock.has_sat += delta
	var is_far := flock.at.distance_to(around) > AROUND
	var is_scared := flock.has_sat > LEAST_STAY and _is_near(flock, people)
	if not may_be_here or is_far:
		_leave(flock)
	elif is_scared or flock.has_sat > flock.leaves_in:
		var place := _place_to_land(flock.at)
		if place.distance_to(around) > AROUND:
			place = _place_to_land(around)
		if place.is_finite():
			_fly(flock, place, is_scared)


func _is_near(flock: Flock, people: Array) -> bool:
	for person: Vector3 in people:
		for bird in flock.birds:
			if bird.position.distance_to(person) < SHY:
				return true
	return false


## In from the sky, from the side.
func _come(flock: Flock, place: Vector2) -> void:
	var from := place + Vector2.from_angle(_random.randf() * TAU) * AROUND
	for bird in flock.birds:
		bird.visible = true
		bird.position = Vector3(from.x, SKY, from.y) + _aside(1.5)
	flock.is_here = true
	_fly(flock, place, false)


func _leave(flock: Flock) -> void:
	var to := flock.at + Vector2.from_angle(_random.randf() * TAU) * AROUND * 2.0
	for bird in flock.birds:
		bird.fly(Vector3(to.x, SKY * 1.5, to.y) + _aside(3.0), _random.randf() * 0.5)
	flock.is_here = false


func _fly(flock: Flock, place: Vector2, is_scared: bool) -> void:
	flock.at = place
	flock.has_sat = 0.0
	flock.leaves_in = _random.randf_range(STAYS.x, STAYS.y)
	for bird in flock.birds:
		var at := Vector3(place.x, 0.0, place.y) + _aside(1.1)
		at.y = _hills.height_at(at.x, at.z)
		bird.fly(at, _random.randf() * (0.25 if is_scared else 0.8))


func _aside(most: float) -> Vector3:
	return Vector3(_random.randf_range(-most, most), 0.0, _random.randf_range(-most, most))


## Birds like trodden ground, where the grass doesn't hide them.
func _place_to_land(from: Vector2) -> Vector2:
	for i in mini(_trodden.size(), TRIES * 4):
		var spot := _trodden[_random.randi() % _trodden.size()].get_center()
		var off := spot.distance_to(from)
		if off > FLIES.x and off < FLIES.y:
			return spot
	return _free_spot(from, FLIES)


## Open ground that far from there, or Vector2.INF.
func _free_spot(from: Vector2, far: Vector2) -> Vector2:
	for i in TRIES:
		var way := Vector2.from_angle(_random.randf() * TAU)
		var spot := from + way * _random.randf_range(far.x, far.y)
		if _plants.is_free(spot):
			return spot
	return Vector2.INF


func _go_flutters(
	flutters: Array[Flutter], glows: bool, delta: float, may_be_here: bool, camera: Vector3
) -> void:
	var many: MultiMeshInstance3D = _drawn[glows]
	var around := Vector2(camera.x, camera.z)
	var wanted := roundi(flutters.size() * _strength) if may_be_here else 0
	many.visible = false
	for i in flutters.size():
		var one := flutters[i]
		var stays := i < wanted and one.at.distance_to(around) < TOO_FAR
		one.there = move_toward(one.there, float(stays), delta / COMES_IN)
		if one.there == 0.0 and i < wanted:
			one.at = (
				_free_spot(around, NEAR) if glows else _plants.flower_near(around, NEAR, _random)
			)
		if one.at.is_finite():
			var at := Vector3(one.at.x, _hills.height_at(one.at.x, one.at.y), one.at.y)
			many.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		many.multimesh.set_instance_custom_data(
			i, Color(one.own, one.there, fposmod(i * 0.618, 1.0))
		)
		many.visible = many.visible or one.there > 0.0


func _draw(number: int, glows: float, one: Color, other: Color) -> MultiMeshInstance3D:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://client/look/shaders/flutter.gdshader")
	paint.set_shader_parameter("glows", glows)
	paint.set_shader_parameter("color_a", one)
	paint.set_shader_parameter("color_b", other)
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = MultiMesh.new()
	drawn.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	drawn.multimesh.use_custom_data = true
	drawn.multimesh.mesh = _wings() if glows == 0.0 else _square()
	drawn.multimesh.instance_count = number
	drawn.material_override = paint
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	add_child(drawn)
	return drawn


## Two wings on each side. UV.x is how far out a point is.
static func _wings() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wing := [
		Vector2(0.0, 0.0),
		Vector2(0.045, -0.055),
		Vector2(0.075, -0.035),
		Vector2(0.05, 0.004),
		Vector2(0.055, 0.035),
		Vector2(0.02, 0.05)
	]
	for side: float in [-1.0, 1.0]:
		for i in range(1, wing.size() - 1):
			for corner: int in [0, i, i + 1]:
				tool.set_uv(Vector2(wing[corner].x / 0.075, 0.0))
				tool.add_vertex(Vector3(wing[corner].x * side, 0.0, wing[corner].y))
	return tool.commit()


static func _square() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in [
		Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)
	]:
		tool.set_uv(corner)
		tool.add_vertex(Vector3(corner.x - 0.5, 0.0, corner.y - 0.5) * 0.2)
	return tool.commit()
