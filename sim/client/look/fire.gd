extends Node3D
## What moves on an open fire: flames, sparks, smoke and the light round it. The stones, the
## wood and the embers are the model `open_fire`, which has a part for each state.
##   var fire := Fire.new(palette)
##   model.add_child(fire)
##   fire.show_state("glowing")
## The model `campfire` is bigger: it wants Fire.new(palette, Fire.CAMP).
## It changes the parts of the model it's added to, so the caller only says the state.

const Palette := preload("res://client/look/palette.gd")

const STATES: Array[String] = ["burning", "glowing", "cold"]
const FLAMES := 9
const SPARKS := 3
const COALS := 24
const PUFFS := 14
const FLAME_FOOT := 0.09
const SMOKE_FROM := 0.62
## Above the campfire's tripod, or its legs would throw shadows as wide as houses. And from low
## down the light would only graze the ground and leave it dark.
const LIGHT_FROM := 1.7
## How strong the orange of the light is. The night is blue, so a paler one looks beige there.
const WARM := 0.82
## How far the light reaches, and how bright it is when the fire burns and when it glows.
const REACH := 8.2
const BRIGHT := {"burning": 1.45, "glowing": 0.6, "cold": 0.0}
const SMOKE := {"burning": 0.42, "glowing": 0.24}
## How much bigger the fire is in the middle of a village.
const CAMP := 1.7
## From which `bright` on it gets dark, and from which on it is. By day no fire colours the grass,
## so there it only gives this share of its light.
const DARK := [1.15, 1.7]
const BY_DAY := 0.35
## In the dark, people around the big one throw shadows. Farther away nobody sees them.
const SHADOWS_END := 45.0

## How much light it gives. Next to the sun a little is enough; in the dark, 2 is right.
var bright := 1.0
var state := ""

var _palette: Palette
var _flames: MultiMeshInstance3D
var _smoke: MultiMeshInstance3D
var _light := OmniLight3D.new()
var _time := 0.0


func _init(palette: Palette, size := 1.0) -> void:
	_palette = palette
	scale = Vector3.ONE * size
	name = "Fire"


func _ready() -> void:
	# Two fires side by side don't flicker together.
	_time = fposmod(global_position.x * 3.7 + global_position.z * 2.3, 20.0)
	_flames = _many(_flame_mesh(), FLAMES + SPARKS + COALS, "flame")
	var flame := _flames.material_override as ShaderMaterial
	flame.set_shader_parameter("heart", _palette.color("lamplight-light"))
	flame.set_shader_parameter(
		"middle", _palette.color("lamplight").lerp(_palette.color("orange"), 0.35)
	)
	flame.set_shader_parameter(
		"edge", _palette.color("orange").lerp(_palette.color("clothes_warm"), 0.3)
	)
	_flames.position.y = FLAME_FOOT
	_flames.custom_aabb = AABB(Vector3(-0.5, -0.1, -0.5), Vector3(1.0, 1.6, 1.0))
	_flames.set_instance_shader_parameter("start", fposmod(_time * 0.37, 1.0))
	_smoke = _many(_puff_mesh(), PUFFS, "smoke")
	var grey := _palette.color("snow").lerp(_palette.color("wall_shaded"), 0.24)
	(_smoke.material_override as ShaderMaterial).set_shader_parameter("smoke_color", grey)
	_smoke.position.y = SMOKE_FROM
	_smoke.custom_aabb = AABB(Vector3(-7.0, -1.0, -3.0), Vector3(9.0, 6.0, 5.0))
	_smoke.set_instance_shader_parameter("start", fposmod(_time * 0.21, 1.0))
	# A light doesn't grow with its node.
	_light.omni_range = REACH * scale.x
	_light.omni_attenuation = 1.0
	_light.light_color = Color.from_hsv(_palette.color("orange").h, WARM, 1.0)
	_light.position.y = LIGHT_FROM
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 60.0
	_light.distance_fade_shadow = SHADOWS_END
	add_child(_light)
	show_state(state if state else "burning")


func _process(delta: float) -> void:
	_time += delta
	var flicker := 0.9 + 0.07 * sin(_time * 9.1) + 0.05 * sin(_time * 14.7 + 1.3)
	_shine(flicker)


## Burning, glowing or cold. An unknown word leaves it cold, and the log says so.
func show_state(wanted: String) -> void:
	if wanted not in STATES:
		push_warning("A fire can't be '%s'" % wanted)
		wanted = "cold"
	state = wanted
	for mesh: Node in get_parent().find_children("*_lod*", "MeshInstance3D", true, false):
		var part := str(mesh.name).left(-5)
		if part in STATES:
			(mesh as MeshInstance3D).visible = part == state
	if _flames == null:
		return
	# Only the coals are left when it glows.
	_flames.visible = state != "cold"
	_flames.set_instance_shader_parameter("strong", 1.0 if state == "burning" else 0.0)
	_smoke.visible = state in SMOKE
	_smoke.scale = Vector3.ONE * float(SMOKE.get(state, 1.0))
	_light.visible = state != "cold"
	set_process(state != "cold")
	_shine(1.0)


func _shine(flicker: float) -> void:
	var dark := smoothstep(float(DARK[0]), float(DARK[1]), bright)
	_light.light_energy = (
		float(BRIGHT[state]) * bright * lerpf(BY_DAY, 1.0, dark) * scale.x * flicker
	)
	_light.shadow_opacity = dark
	_light.shadow_enabled = scale.x >= CAMP and dark > 0.0


func _many(mesh: Mesh, count: int, shader: String) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var material := ShaderMaterial.new()
	material.shader = load("res://client/look/shaders/%s.gdshader" % shader)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


## A ball one metre high, which the shader turns into a flame.
func _flame_mesh() -> Mesh:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 9
	ball.rings = 7
	return ball


func _puff_mesh() -> Mesh:
	var puff := SphereMesh.new()
	puff.radius = 0.2
	puff.height = 0.36
	puff.radial_segments = 12
	puff.rings = 6
	return puff
