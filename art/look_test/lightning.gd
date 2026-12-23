class_name Lightning
extends Node3D
## Lightning over the hills, soft and far away: the clouds light up from inside, once, and fade.
## It never flickers, and there's always a good while between two. `flashed` says when, where and
## how far away it was, so that thunder can follow.

## At the moment when it's brightest. `way` points to where it is, flat over the ground.
signal flashed(way: Vector3, metres: float)

## The shape of one flash, in seconds: it swells and then fades slowly. Together that's far from
## the three flashes a second that can harm somebody.
const RISES := 0.16
const FADES := 1.5
## Between two flashes, in seconds, and how far away they are, in metres.
const EVERY := Vector2(14.0, 42.0)
const FAR := Vector2(700.0, 3200.0)
## Metres a second. Thunder comes `metres / SOUND` seconds later.
const SOUND := 340.0
## Closer than this one sees the bolt itself, and not only the clouds.
const BOLT_WITHIN := 2000.0
## Most of them are where he looks, at most so far to the side, in degrees.
const ASIDE := 38.0
const SOMEWHERE := 0.3
## From how high up it lights the land, and how much, at the nearest.
const LIGHT_HEIGHT := 24.0
const LIGHT := 0.42
## With less of a storm than this there's no lightning.
const STORMY := 0.8

## How much of a storm there is, from 0 to 1.
var storm := 0.0

var _is_on := false
var _next := 0.0
var _time := INF
var _way := Vector3.FORWARD
var _metres := 0.0
var _sky: ShaderMaterial
var _light := DirectionalLight3D.new()
var _luck := RandomNumberGenerator.new()


func _init(sky: ShaderMaterial, color: Color) -> void:
	_sky = sky
	_light.light_color = color
	_light.visible = false
	_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_light)
	_sky.set_shader_parameter("flash_color", color)
	_wait()


## Whether it may flash when there's a storm. In fast speed it may not.
func let(is_on: bool) -> void:
	_is_on = is_on


## One flash right now.
func strike(way: Vector3, metres: float) -> void:
	_way = Vector3(way.x, 0.0, way.z).normalized()
	_metres = metres
	_time = 0.0
	_light.rotation = Vector3(-deg_to_rad(LIGHT_HEIGHT), atan2(_way.x, _way.z), 0.0)
	_sky.set_shader_parameter("flash_way", Vector2(_way.x, _way.z))
	_sky.set_shader_parameter("flash_seed", _luck.randf_range(0.0, 60.0))
	_sky.set_shader_parameter("flash_bolt", 1.0 if metres < BOLT_WITHIN else 0.0)
	_show()


## Holds one moment of it, for a picture.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_show()


## How bright it is so many seconds after it began, from 0 to 1.
static func bright_at(seconds: float) -> float:
	if seconds < 0.0 or seconds >= RISES + FADES:
		return 0.0
	if seconds < RISES:
		return smoothstep(0.0, RISES, seconds)
	return pow(1.0 - (seconds - RISES) / FADES, 2.2)


## Fainter when it's far away, from 1 to 0.4.
static func strength(metres: float) -> float:
	return lerpf(1.0, 0.4, clampf(inverse_lerp(FAR.x, FAR.y, metres), 0.0, 1.0))


func _process(delta: float) -> void:
	if _time < RISES + FADES:
		var before := _time
		_time += delta
		_show()
		if before < RISES and _time >= RISES:
			flashed.emit(_way, _metres)
		return
	if not _is_on or storm < STORMY:
		return
	_next -= delta
	if _next <= 0.0:
		_wait()
		strike(_somewhere(), _luck.randf_range(FAR.x, FAR.y))


func _wait() -> void:
	_next = _luck.randf_range(EVERY.x, EVERY.y)


## Mostly where the camera looks, and sometimes behind it.
func _somewhere() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _luck.randf() < SOMEWHERE:
		return Vector3.FORWARD.rotated(Vector3.UP, _luck.randf() * TAU)
	var ahead := -camera.global_basis.z
	if Vector2(ahead.x, ahead.z).length() < 0.01:
		ahead = camera.global_basis.y  # straight down
	var turn := deg_to_rad(_luck.randf_range(-ASIDE, ASIDE))
	return Vector3(ahead.x, 0.0, ahead.z).normalized().rotated(Vector3.UP, turn)


func _show() -> void:
	var bright := bright_at(_time) * strength(_metres)
	_sky.set_shader_parameter("flash", bright)
	_light.visible = bright > 0.0
	_light.light_energy = LIGHT * bright
