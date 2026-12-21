extends Camera3D
## Free camera: WASD to fly, Q and E for down and up, Shift for faster, drag
## with the right mouse button to look around, wheel to zoom. The numbers are
## placeholders to tune by playing.

const METERS_PER_SECOND := 20.0
const FAST_FACTOR := 3.0
const RADIANS_PER_PIXEL := 0.004
const ZOOM_METERS := 4.0
const MAX_PITCH := deg_to_rad(89.0)

## Never below the ground, or so far out that the island is lost.
const MIN_HEIGHT := 1.0
const MAX_DISTANCE := 400.0


func _ready() -> void:
	position = Vector3(0.0, 45.0, 60.0)
	rotation = Vector3(deg_to_rad(-38.0), 0.0, 0.0)


func _process(delta: float) -> void:
	# Letters typed into a text box don't fly the camera.
	if get_viewport().gui_get_focus_owner() != null:
		return
	var direction := Vector3(_axis(KEY_A, KEY_D), _axis(KEY_Q, KEY_E), _axis(KEY_W, KEY_S))
	var speed := METERS_PER_SECOND
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed *= FAST_FACTOR
	fly(direction, speed * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		look(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(ZOOM_METERS)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(-ZOOM_METERS)


## Moves over the ground whichever way the camera is tilted. X is right, Y is
## up and Z is back.
func fly(direction: Vector3, distance: float) -> void:
	if direction.is_zero_approx():
		return
	_move(Basis(Vector3.UP, rotation.y) * direction.normalized() * distance)


## Turns by a mouse movement in pixels.
func look(pixels: Vector2) -> void:
	rotation.y -= pixels.x * RADIANS_PER_PIXEL
	rotation.x = clampf(rotation.x - pixels.y * RADIANS_PER_PIXEL, -MAX_PITCH, MAX_PITCH)


## Moves toward what the camera looks at, or away from it.
func zoom(meters: float) -> void:
	_move(-basis.z * meters)


func _move(offset: Vector3) -> void:
	position = (position + offset).limit_length(MAX_DISTANCE)
	position.y = maxf(position.y, MIN_HEIGHT)


func _axis(negative: Key, positive: Key) -> float:
	return (
		float(Input.is_physical_key_pressed(positive))
		- float(Input.is_physical_key_pressed(negative))
	)
