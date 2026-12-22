extends MultiMeshInstance3D
## A few small birds that hop about and peck, and fly up when somebody comes near. They don't
## vanish: they fly a bow to another of their places and settle there. All of them are one draw.
##   var flock := Flock.new(models, [by_the_barn, on_the_green, behind_the_well])
##   add_child(flock)
##   flock.people = where_everybody_is    # now and then, a few times a second is enough
##   flock.is_out = false                 # at night and in the rain they fly off

## How near somebody may come, in metres, and how fast one has to be to scare them from farther.
const ModelSet := preload("res://client/look/model_set.gd")

const SHY := 2.4
const SPREAD := 0.75
## How long it takes them to fly to another place, in seconds, and how high they go.
const FLIES := Vector2(3.4, 4.6)
const HIGH := Vector2(2.6, 4.2)
## Not all of them take off in the same moment.
const LATER := 0.45
const HOPS := Vector2(0.9, 3.4)
const HOP_SECONDS := 0.22
const PECKS := 0.55
const LOW := 0.85
const BEATS := 9.0
## Where they go when it gets dark: this far off, and this high.
const OFF := 34.0
const OFF_HIGH := 13.0
const SEEN := 45.0


class Bird:
	var at := Vector3.ZERO
	var turn := 0.0
	var size := 1.0
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var high := 0.0
	var seconds := 0.0
	var age := 0.0  # of the flight or of the hop
	var is_flying := false
	var is_gone := false
	var wait := 0.0
	var hop_from := Vector3.ZERO
	var hop_to := Vector3.ZERO
	var peck := 0.0
	var is_pecking := false


var places: Array[Vector3]
var people: Array[Vector3] = []
var is_out := true
## Gives the height of the ground at a place, when it isn't flat. Without one, it's as high as
## the place they've settled at.
var ground := Callable()
var birds: Array[Bird] = []
var place := 0

var _random := RandomNumberGenerator.new()
var _seconds := 0.0


func _init(models: ModelSet, where: Array[Vector3], count := 5, start := 1) -> void:
	places = where
	_random.seed = start
	place = start % places.size()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = models.shared_mesh("sparrow", "bird")
	multimesh.instance_count = count
	set_instance_shader_parameter("catches_snow", 0.0)
	visibility_range_end = SEEN
	visibility_range_end_margin = 4.0
	visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var box := AABB(places[0], Vector3.ZERO)
	for spot in places:
		box = box.expand(spot)
	custom_aabb = box.grow(OFF_HIGH)
	for i in count:
		var bird := Bird.new()
		bird.size = _random.randf_range(0.92, 1.12)
		bird.turn = _random.randf() * TAU
		bird.at = _spot(place)
		bird.hop_from = bird.at
		bird.hop_to = bird.at
		bird.age = HOP_SECONDS
		bird.wait = _random.randf_range(0.0, HOPS.y)
		birds.append(bird)
	_draw()


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	_seconds += delta
	if not is_out:
		if not _all_gone():
			_leave(-1)
	elif _all_gone():
		_leave(_calmest(-1))
	elif _is_scared():
		_leave(_calmest(place))
	for bird in birds:
		if bird.is_flying:
			_fly(bird, delta)
		elif not bird.is_gone:
			_hop(bird, delta)
	visible = not _all_gone()
	if visible:
		_draw()


## Everyone takes off for this place, or for far away when it's -1.
func _leave(to: int) -> void:
	if to == place and not _all_gone():
		return
	place = to
	for bird in birds:
		var is_back := bird.is_gone
		bird.from = bird.at
		if to < 0:
			var way := _random.randf_range(-0.4, 0.4) + 0.7
			bird.to = bird.at + Vector3(cos(way) * OFF, OFF_HIGH, sin(way) * OFF)
			bird.high = 0.0
		else:
			bird.to = _spot(to)
			bird.high = _random.randf_range(HIGH.x, HIGH.y) * (0.3 if is_back else 1.0)
		var far := bird.from.distance_to(bird.to)
		bird.seconds = maxf(_random.randf_range(FLIES.x, FLIES.y), far / 7.0)
		bird.age = -_random.randf() * LATER
		bird.is_flying = true
		bird.is_gone = false
		bird.is_pecking = false


func _all_gone() -> bool:
	return birds.all(func(bird: Bird) -> bool: return bird.is_gone)


func _is_scared() -> bool:
	if place < 0 or birds.any(func(bird: Bird) -> bool: return bird.is_flying):
		return false
	return _nearest(places[place]) < SHY


func _nearest(to: Vector3) -> float:
	var least := INF
	for somebody in people:
		least = minf(least, Vector2(somebody.x - to.x, somebody.z - to.z).length())
	return least


## Another place, with nobody near it. If there's none, the one where people are farthest away.
func _calmest(but: int) -> int:
	var best := but
	var most := -INF
	for i in places.size():
		var calm := minf(_nearest(places[i]), SHY * 3.0) + _random.randf()
		if i != but and calm > most:
			best = i
			most = calm
	return best


func _spot(i: int) -> Vector3:
	var way := _random.randf() * TAU
	var far := sqrt(_random.randf()) * SPREAD
	return _on_ground(places[i] + Vector3(cos(way) * far, 0.0, sin(way) * far))


func _on_ground(at: Vector3) -> Vector3:
	if ground.is_valid():
		at.y = ground.call(at.x, at.z)
	return at


func _fly(bird: Bird, delta: float) -> void:
	bird.age += delta
	if bird.age <= 0.0:
		return
	var share := clampf(bird.age / bird.seconds, 0.0, 1.0)
	# Off at once, and slower toward the end.
	var way := 1.0 - pow(1.0 - share, 1.4)
	var before := bird.at
	bird.at = bird.from.lerp(bird.to, way)
	bird.at.y += bird.high * sin(PI * pow(way, 0.75))
	var ahead := bird.at - before
	if Vector2(ahead.x, ahead.z).length() > 0.0001:
		bird.turn = lerp_angle(bird.turn, atan2(ahead.x, ahead.z), 1.0 - exp(-delta * 12.0))
	if share >= 1.0:
		bird.is_flying = false
		bird.is_gone = place < 0
		bird.wait = _random.randf_range(HOPS.x, HOPS.y)
		bird.hop_from = bird.at
		bird.hop_to = bird.at
		bird.age = HOP_SECONDS


func _hop(bird: Bird, delta: float) -> void:
	bird.wait -= delta
	bird.age += delta
	var goal := LOW if bird.is_pecking and fposmod(bird.wait, 0.42) > 0.16 else 0.0
	bird.peck = move_toward(bird.peck, goal, delta * 9.0)
	if bird.age < HOP_SECONDS:
		var share := bird.age / HOP_SECONDS
		bird.at = bird.hop_from.lerp(bird.hop_to, share)
		bird.at.y += 0.035 * sin(share * PI)
	else:
		bird.at = bird.hop_to
	if bird.wait > 0.0:
		return
	bird.wait = _random.randf_range(HOPS.x, HOPS.y)
	bird.is_pecking = _random.randf() < PECKS
	if bird.is_pecking:
		return
	bird.turn += _random.randf_range(-1.3, 1.3)
	var middle := places[place]
	if Vector2(bird.at.x - middle.x, bird.at.z - middle.z).length() > SPREAD:
		bird.turn = atan2(middle.x - bird.at.x, middle.z - bird.at.z)
	bird.hop_from = bird.at
	bird.hop_to = _on_ground(bird.at + Vector3(sin(bird.turn), 0.0, cos(bird.turn)) * 0.13)
	bird.age = 0.0


func _draw() -> void:
	for i in birds.size():
		var bird := birds[i]
		var open := 0.0
		if bird.is_flying and bird.age > 0.0:
			var left := bird.seconds - bird.age
			open = (
				smoothstep(0.0, 0.12, bird.age)
				* (1.0 if place < 0 else smoothstep(0.0, 0.25, left))
			)
		var beat := sin((_seconds + i * 0.37) * BEATS * TAU)
		var tilt := Basis(Vector3.RIGHT, -0.35 * open)
		var facing := (
			Basis(Vector3.UP, bird.turn) * tilt * Basis.from_scale(Vector3.ONE * bird.size)
		)
		multimesh.set_instance_transform(i, Transform3D(facing, bird.at))
		multimesh.set_instance_custom_data(i, Color(0.25 + 0.85 * beat, open, bird.peck))
