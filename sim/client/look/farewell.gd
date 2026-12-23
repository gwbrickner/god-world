extends Node3D
## When somebody dies of old age: a small warm light leaves them and goes up to the stars, and
## they fade away. Only their hat stays on the seat, or their cane. All of it takes 14 seconds.
##   var farewell := Farewell.new(people, palette)
##   village.add_child(farewell)
##   farewell.begin(person, who, stars.ways.get(id, Vector3.ZERO))   # they sit and `drift_off`
##   farewell.arrived.connect(stars.welcome.bind(id))
## It hides the person when they're gone. Free it after the funeral, for what they left is in it.
## For somebody who dies in their bed: `farewell.begin_at(top_of_the_roof, way)`.
## When the app opens later: `farewell.leave(person, who)`, without the light.

## The light is among the stars now, or gone in the sky when there are none.
signal arrived

## It grows on their chest, waits a little, and then rises, slowly at first.
const Palette := preload("res://client/look/palette.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const People := preload("res://client/look/people.gd")
const Blessing := preload("res://client/look/blessing.gd")

const GROWS := 2.8
const WAITS := 1.0
const RISES := 10.2
const SECONDS := GROWS + WAITS + RISES
## When they begin to fade, and when nothing is left of them.
const FADES_AT := 4.2
const FADED_AT := 9.0
## When those close by look up, and how near that is, in metres.
const NOTICED_AT := 4.6
const NOTICED_WITHIN := 14.0
## In front of their chest, for a grown one who sits.
const CHEST := Vector3(0.0, 0.40, 0.24)
## It rises over the roofs first and then flies to its stars, in metres.
const HIGH := 13.0
const FAR := 700.0
const SWAY := 0.30
const TRAIL := 11
const HEART := 0.62
## As small as it can look, however far away: a little wider than one of the stars.
const SMALLEST := 0.036
## What can lie on a bench. A hood or a headscarf can't, so then it's the cane.
const HATS: Array[String] = [
	"straw_hat",
	"brim_hat",
	"cap",
	"flat_cap",
	"fur_hat",
	"linen_cap",
	"scholar_cap",
	"beret",
]
const CANE := "stick"
const BENCH := 0.42
## A hat sinks to where they sat. The cane leans beside them from the beginning.
const CANE_AT := Vector3(0.30, 0.0, 0.40)
const CANE_LEANS := Vector3(-17.0, 0.0, 4.0)
## Somebody who sits on the ground, or on a step, has it beside them there.
const LOW_SEAT := 0.25
const CANE_STANDS_AT := Vector3(0.40, -0.05, 0.12)
const CANE_STANDS := Vector3(7.0, 20.0, -9.0)

## Their hat or their cane, or null.
var left_behind: Node3D
## Only for a picture from another camera than the one of this viewport.
var camera: Camera3D

var _people: People
var _palette: Palette
var _person: Node3D
var _fading: Array[MeshInstance3D] = []
var _light := OmniLight3D.new()
var _sparks: Array[MeshInstance3D] = []
var _from := Vector3.ZERO
var _way := Vector3.ZERO
var _worn := Transform3D.IDENTITY  # where the hat was on their head
var _seat := Transform3D.IDENTITY
var _is_hat := false
var _time := 0.0
var _has_arrived := false


func _init(people: People, palette: Palette) -> void:
	_people = people
	_palette = palette
	_light.light_color = _palette.color("lamplight-light")
	_light.omni_range = 3.4
	_light.omni_attenuation = 1.3
	_light.visible = false
	add_child(_light)
	set_process(false)


## `who` is as for People.place(). `way` is the direction of their stars, or zero for none, and
## `seat` is how high over the ground they sit.
func begin(person: Node3D, who: Dictionary, way := Vector3.ZERO, seat := BENCH) -> void:
	_person = person
	leave(person, who, seat)
	var paint: ShaderMaterial
	for mesh: MeshInstance3D in ModelSet.meshes(person):
		if not mesh.visible:
			continue
		if paint == null:
			paint = mesh.get_active_material(0).duplicate()  # with the same palette texture
			paint.shader = load("res://client/look/shaders/fading.gdshader")
			paint.set_shader_parameter("lamp_color", _palette.color("lamplight-light"))
		for i in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, paint)
		_fading.append(mesh)
	_worn = _on_their_head()
	_start(person.global_transform * CHEST, way)


## A light without a person: they lie in bed, and it comes out of the roof.
func begin_at(from: Vector3, way := Vector3.ZERO) -> void:
	_start(from, way)


## Only what stays, where they sat.
func leave(person: Node3D, who: Dictionary, seat := BENCH) -> void:
	var part := what_stays(who)
	if part == "":
		return
	_is_hat = part != CANE
	left_behind = _people.only(self, who, part)
	var box := ModelSet.box(left_behind)
	var middle := box.get_center()
	var size := person.global_basis.get_scale().x
	var place := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.04))
	if not _is_hat and seat < LOW_SEAT:
		place = Transform3D(Basis.from_euler(CANE_STANDS * PI / 180.0), CANE_STANDS_AT)
		place.origin.y -= seat / size
	elif not _is_hat:
		place = Transform3D(Basis.from_euler(CANE_LEANS * PI / 180.0), CANE_AT)
		place.origin.y = -seat / size
	# The model stands on its own feet and has the thing somewhere above them.
	var down := Vector3(middle.x, box.position.y, middle.z)
	_seat = person.global_transform * place * Transform3D(Basis.IDENTITY, -down)
	left_behind.global_transform = _seat
	left_behind.scale = Vector3.ONE * size


## What of theirs stays: a hat that can lie somewhere, or else the cane.
static func what_stays(who: Dictionary) -> String:
	if who.get("hat", "") in HATS:
		return who["hat"]
	return CANE if who.get("size", "") == "elder" or who.get("with", "") == CANE else ""


## Holds one moment, for a picture.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_show()


func _process(delta: float) -> void:
	_time += delta
	_show()
	if _time >= SECONDS:
		set_process(false)


func _start(from: Vector3, way: Vector3) -> void:
	_from = from
	_way = way.normalized()
	_time = 0.0
	_has_arrived = false
	for i in TRAIL + 1:
		_add_spark(i)
	_show()
	set_process(true)


func _add_spark(number: int) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (1.0 if number == 0 else 0.42 * (1.0 - number / (TRAIL + 3.0)))
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.billboard_keep_scale = true
	paint.disable_fog = true
	paint.albedo_texture = Blessing._soft_spot()
	quad.material = paint
	var spark := MeshInstance3D.new()
	spark.mesh = quad
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spark)
	_sparks.append(spark)


## Where the light is. First straight up, and then more and more toward its stars.
func place_at(time: float) -> Vector3:
	var share := clampf((time - GROWS - WAITS) / RISES, 0.0, 1.0)
	var up := share * share * (1.7 - 0.7 * share) * HIGH
	var sway := Vector3(sin(share * 9.0) * sqrt(share), 0.0, cos(share * 7.0) * share) * SWAY
	var way := _way if _way else Vector3.UP
	return _from + Vector3.UP * up + sway + way * FAR * pow(maxf(share - 0.3, 0.0) / 0.7, 4.0)


func _show() -> void:
	var there := smoothstep(0.0, GROWS, _time)
	there *= 1.0 - smoothstep(SECONDS - (0.9 if _way else 4.0), SECONDS, _time)
	var rising := smoothstep(GROWS + WAITS, GROWS + WAITS + 1.5, _time)
	var warm := _palette.color("lamplight-light")
	var eye := camera
	if eye == null and is_inside_tree():
		eye = get_viewport().get_camera_3d()
	for i in _sparks.size():
		var at := place_at(_time - i * 0.15)
		var strong := there * (1.0 if i == 0 else 0.7 * (1.0 - i / (TRAIL + 1.0)) * rising)
		var size := HEART
		if eye:
			size = maxf(size, eye.global_position.distance_to(at) * SMALLEST)
		_sparks[i].global_position = at
		_sparks[i].scale = Vector3.ONE * size
		_sparks[i].visible = strong > 0.0
		((_sparks[i].mesh as QuadMesh).material as StandardMaterial3D).albedo_color = warm * strong
	_light.global_position = place_at(_time)
	_light.light_energy = 0.8 * there
	_light.visible = there > 0.0 and _light.global_position.distance_to(_from) < 30.0
	_fade(clampf((_time - FADES_AT) / (FADED_AT - FADES_AT), 0.0, 1.0))
	if _time >= SECONDS and not _has_arrived:
		_has_arrived = true
		arrived.emit()


func _fade(gone: float) -> void:
	var is_hat := _is_hat and left_behind != null
	for mesh in _fading:
		if not is_instance_valid(mesh):
			continue
		mesh.set_instance_shader_parameter("gone", gone)
		mesh.visible = gone < 1.0 and not (is_hat and mesh.name.left(-5) in HATS)
	if not is_hat or _fading.is_empty():
		return
	# It stays in the air for a moment, and then sinks like a leaf.
	var down := smoothstep(0.35, 1.0, gone)
	var place := _worn.interpolate_with(_seat, down)
	place.origin += _seat.basis.x * sin(down * TAU) * 0.05
	left_behind.global_transform = place


## The hat's own place while they still wear it.
func _on_their_head() -> Transform3D:
	var bones := People.skeleton(_person)
	var head := bones.find_bone("neck")
	return (
		bones.global_transform
		* bones.get_bone_global_pose(head)
		* bones.get_bone_global_rest(head).affine_inverse()
	)
