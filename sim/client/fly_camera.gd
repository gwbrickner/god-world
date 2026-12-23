extends Camera3D
## Free camera: WASD to fly, Q and E for down and up, Shift for faster, drag with the right mouse
## button to look around, wheel to zoom toward the mouse. It can glide somewhere, and go along
## with somebody. The numbers are placeholders to tune by playing.

const FAST_FACTOR := 3.0
const RADIANS_PER_PIXEL := 0.004
const MAX_PITCH := deg_to_rad(89.0)

## Metres a second for each metre above the ground, at least and at most: slow among people and
## fast high up.
const PER_HEIGHT := 0.9
const SLOWEST := 3.5
const FASTEST := 45.0

## Each step of the wheel goes this share of the way to what's under the mouse, but not more than
## so many metres, and stops this close to it. It takes about so long, in seconds.
const ZOOM_SHARE := 0.17
const ZOOM_MOST := 14.0
const CLOSEST := 1.5
const ZOOM_TAKES := 0.09
const OUT_IS_UP := 0.4
## While it goes out it turns back to the island, from this share of the way on.
const TURNS_FROM := 0.55

## Never below the ground, and never farther out than where the whole island just fits.
const MIN_HEIGHT := 0.7
const MAX_DISTANCE := 400.0
const EDGE := 1.12

const GLIDE_SECONDS := 1.3
## Where it goes to look at somebody: so far away and so high above their feet, in metres.
const BESIDE := 3.6
const ABOVE := 1.9
const FACE := 0.75

## Gives the height of the ground, and what's under a point on the screen, or Vector3.INF.
var ground := Callable()
var under := Callable()
## How far the island reaches from its middle, or 0 before that's known.
var radius := 0.0
## Whether somebody has moved it by hand since it last arrived somewhere.
var was_moved := false

var _left := Vector3.ZERO  # what's left of the way that the wheel asked for
var _glide: Tween
var _whom := Callable()  # () -> Vector3, the feet of whoever it goes along with
var _was_at := Vector3.INF
var _awaited := Callable()  # the same for somebody who's still inside


func _ready() -> void:
	position = Vector3(0.0, 45.0, 60.0)
	rotation = Vector3(deg_to_rad(-38.0), 0.0, 0.0)


func _process(delta: float) -> void:
	_go_along()
	if not _left.is_zero_approx():
		var now := _left * (1.0 - exp(-delta / ZOOM_TAKES))
		_left -= now
		_move(now)
	# Letters typed into a text box don't fly the camera.
	if get_viewport().gui_get_focus_owner() != null:
		return
	var direction := Vector3(_axis(KEY_A, KEY_D), _axis(KEY_Q, KEY_E), _axis(KEY_W, KEY_S))
	var speed := speed_at(_height())
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed *= FAST_FACTOR
	fly(direction, speed * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		look(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1, event.position)


static func speed_at(height: float) -> float:
	return clampf(height * PER_HEIGHT, SLOWEST, FASTEST)


## Moves over the ground whichever way the camera is tilted. X is right, Y is up and Z is back.
## Whoever it went along with goes on alone.
func fly(direction: Vector3, distance: float) -> void:
	if direction.is_zero_approx():
		return
	let_go()
	was_moved = true
	_move(Basis(Vector3.UP, rotation.y) * direction.normalized() * distance)


## Turns by a mouse movement in pixels, or around whoever it goes along with.
func look(pixels: Vector2) -> void:
	was_moved = true
	_stop_gliding()
	var face := _face()
	var far := position.distance_to(face) if face.is_finite() else 0.0
	rotation.y -= pixels.x * RADIANS_PER_PIXEL
	rotation.x = clampf(rotation.x - pixels.y * RADIANS_PER_PIXEL, -MAX_PITCH, MAX_PITCH)
	if far > 0.0:
		position = face + basis.z * far
		stay_inside()


## One step of the wheel, in with 1 and out with -1, toward what's at a point on the screen.
func zoom(step: int, at: Vector2) -> void:
	was_moved = true
	_stop_gliding()
	var target := _face()  # who it goes along with stays in the picture
	if not target.is_finite() and under.is_valid():
		target = under.call(at)
	var is_there := target.is_finite()
	var ahead := position + _left
	var far := ahead.distance_to(target) if is_there else maxf(_height(), CLOSEST)
	if step > 0:
		var way := ahead.direction_to(target) if is_there else project_ray_normal(at)
		_left += way * minf(maxf(far - CLOSEST, 0.0), minf(far * ZOOM_SHARE, ZOOM_MOST))
	else:
		# Backwards, and always up a little, also when it looks at the sky.
		var way := target.direction_to(ahead) if is_there else basis.z
		way = Vector3(way.x, maxf(way.y, OUT_IS_UP), way.z).normalized()
		_left += way * minf(maxf(far, CLOSEST) * ZOOM_SHARE, ZOOM_MOST)


## Glides there. Any other movement stops it. When it's to look at somebody, `whom` gives their
## feet, or Vector3.INF, and it arrives where they are by then.
func glide_to(where: Transform3D, whom := Callable()) -> void:
	let_go()
	var from := Transform3D(basis.orthonormalized(), position)
	_glide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var start: Vector3 = whom.call() if whom.is_valid() else Vector3.INF
	var go := func(share: float) -> void:
		var there := where
		if start.is_finite():
			var feet: Vector3 = whom.call()
			if feet.is_finite():
				_was_at = feet
			there = where.translated(_was_at - start)
		transform = from.interpolate_with(there, share)
	_was_at = start
	_glide.tween_method(go, 0.0, 1.0, GLIDE_SECONDS)


func arrive_at(where: Transform3D) -> void:
	let_go()
	transform = where
	was_moved = false


## Glides to somebody and goes along with them. `whom` gives where their feet are, or
## Vector3.INF when they can't be seen anymore.
func follow(whom: Callable) -> void:
	var feet: Vector3 = whom.call()
	if not feet.is_finite():
		_awaited = whom
		return
	let_go()
	var face := feet + Vector3.UP * FACE
	var out := position - face
	out.y = 0.0
	out = out.normalized() * BESIDE if out.length() > 0.1 else Vector3.BACK * BESIDE
	var there := feet + out + Vector3.UP * ABOVE
	glide_to(Transform3D(Basis.looking_at(face - there), there), whom)
	_whom = whom
	was_moved = true


func let_go() -> void:
	_whom = Callable()
	_awaited = Callable()
	_was_at = Vector3.INF
	_left = Vector3.ZERO
	_stop_gliding()


## Doesn't wait any more for somebody to come out.
func stop_waiting() -> void:
	_awaited = Callable()


func is_following() -> bool:
	return _whom.is_valid()


## How far out it may go: there the whole island just fits into the picture.
func farthest() -> float:
	if radius <= 0.0:
		return MAX_DISTANCE
	return minf(radius * EDGE / sin(deg_to_rad(fov) / 2.0), MAX_DISTANCE)


## Goes as far as they have gone.
func _go_along() -> void:
	if _awaited.is_valid() and (_awaited.call() as Vector3).is_finite():
		follow(_awaited)
		return
	if not _whom.is_valid():
		return
	var feet: Vector3 = _whom.call()
	if not feet.is_finite():
		let_go()
		return
	if _glide == null or not _glide.is_running():
		position += feet - _was_at
		_was_at = feet
		stay_inside()


func _face() -> Vector3:
	return _was_at + Vector3.UP * FACE if _whom.is_valid() else Vector3.INF


func _stop_gliding() -> void:
	if _glide != null:
		_glide.kill()
		_glide = null


func _height() -> float:
	return position.y - (ground.call(position.x, position.z) if ground.is_valid() else 0.0)


func _move(offset: Vector3) -> void:
	var before := position.length()
	position += offset
	var out := position.length() / farthest()
	if position.length() > before and out > TURNS_FROM and not _whom.is_valid():
		# On the way out the island comes back into the middle of the picture.
		var share := smoothstep(TURNS_FROM, 1.0, out) * 0.35
		var home := Basis.looking_at(-position)
		rotation.x = lerp_angle(rotation.x, home.get_euler().x, share)
		rotation.y = lerp_angle(rotation.y, home.get_euler().y, share)
	stay_inside()


## Above the ground, and where the island can still be seen. Also once a frame, because the land can
## rise under it while it stands still.
func stay_inside() -> void:
	position = position.limit_length(farthest())
	var low: float = ground.call(position.x, position.z) if ground.is_valid() else 0.0
	position.y = maxf(position.y, low + MIN_HEIGHT)


func _axis(negative: Key, positive: Key) -> float:
	return (
		float(Input.is_physical_key_pressed(positive))
		- float(Input.is_physical_key_pressed(negative))
	)
