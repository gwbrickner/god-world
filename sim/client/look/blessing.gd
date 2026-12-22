extends Node3D
## The look of a blessing: for a few seconds soft light falls on somebody, a field or a building,
## it lies warm on them, and small lights rise. Soft on purpose: it never flashes, and it takes
## itself away.
##   var blessing := Blessing.new(palette, Vector3(0.7, 1.2, 0.7))   # as big as what's blessed
##   person.add_child(blessing)

const Palette := preload("res://client/look/palette.gd")
const Ray := preload("res://client/look/ray.gd")

const SECONDS := 5.0
## How long the light takes to come and to go, as a share of all of it.
const COMES := 0.22
const GOES := 0.5
## Lights for each square metre, and the fewest and most of them.
const THICK := 4.0
const FEWEST := 18
const MOST := 70
## How far the light reaches past the edge, and how strong it is.
const PAST := 1.7
const PAST_WALLS := 2.4
const LIGHT := 0.18
const TINT := 0.08
const SPOT := 64
## How wide the light from above is, next to what's blessed.
const BEAM := 1.15
const SOFT := 1.2

static var _spot: Texture2D

var _palette: Palette
var _room: Vector3
var _motes := MultiMeshInstance3D.new()
var _light := Decal.new()
var _ray: Ray
var _time := 0.0


func _init(palette: Palette, room: Vector3) -> void:
	_palette = palette
	_room = room


func _ready() -> void:
	var count := clampi(roundi(_room.x * _room.z * THICK), FEWEST, MOST)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = QuadMesh.new()
	(many.mesh as QuadMesh).size = Vector2.ONE * 2.0
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var material := ShaderMaterial.new()
	material.shader = load("res://client/look/shaders/motes.gdshader")
	material.set_shader_parameter("mote_color", _palette.color("lamplight-light"))
	_motes.multimesh = many
	_motes.material_override = material
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.custom_aabb = AABB(
		Vector3(-_room.x, -0.2, -_room.z),
		Vector3(_room.x * 2.0, _room.y * 2.0 + 1.0, _room.z * 2.0)
	)
	_motes.set_instance_shader_parameter("room", _room)
	_motes.set_instance_shader_parameter("start", fposmod(global_position.x * 0.37, 1.0))
	add_child(_motes)
	_light.texture_albedo = _soft_spot()
	_light.texture_emission = _light.texture_albedo
	_light.modulate = _palette.color("lamplight")
	# The walls of a house stand at its edge, so there it reaches farther.
	var past := PAST_WALLS if _room.y > 2.0 else PAST
	_light.size = Vector3(_room.x * past + 0.6, _room.y * 1.4 + 1.0, _room.z * past + 0.6)
	_light.position.y = _room.y * 0.5
	_light.upper_fade = 0.6
	_light.lower_fade = 0.6
	add_child(_light)
	_ray = Ray.new(_palette, maxf(_room.x, _room.z) * BEAM + SOFT, _room.y + Ray.HIGH)
	add_child(_ray)
	_show(_time / SECONDS)


func _process(delta: float) -> void:
	_time += delta
	if _time >= SECONDS:
		queue_free()
		return
	_show(_time / SECONDS)


## Holds one moment, for a picture.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_show(seconds / SECONDS)


func _show(age: float) -> void:
	var strong := smoothstep(0.0, COMES, age) * (1.0 - smoothstep(GOES, 1.0, age))
	_motes.set_instance_shader_parameter("age", age)
	_light.albedo_mix = TINT * strong
	_light.emission_energy = LIGHT * strong
	_ray.strong = strong


## Warm in the middle and nothing at the edge. Made here and not by a GradientTexture2D, which
## isn't ready yet when the light first asks for it. The colour fades too: light has no alpha.
static func _soft_spot() -> Texture2D:
	if _spot:
		return _spot
	var picture := Image.create_empty(SPOT, SPOT, false, Image.FORMAT_RGBA8)
	for y in SPOT:
		for x in SPOT:
			var off := (
				Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * SPOT / 2.0) / (SPOT / 2.0)
			)
			var soft := 1.0 - smoothstep(0.1, 0.96, off)
			picture.set_pixel(x, y, Color(soft, soft, soft, soft))
	_spot = ImageTexture.create_from_image(picture)
	return _spot
