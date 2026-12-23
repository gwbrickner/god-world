extends Node3D
## A forest from the god: its trees and bushes shoot out of the ground one after the other, from the
## middle outward, each with a puff of earth. Add it to what the plants stand in.
##   forest.add_child(Growing.new(palette, plants))
## Afterwards every plant is as it always was, and this takes itself away.

## How long all of it takes, and how long one plant does.
const Palette := preload("res://client/look/palette.gd")

const SECONDS := 2.8
const ONE_TAKES := 1.7
## How much a plant's turn may be off, so that they don't come as a ring.
const UNEVEN := 0.3
const DUST := 10
const DUST_SECONDS := 1.0
## When the ground breaks open, and how wide the earth flies for a plant that's a metre wide.
const BREAKS := 0.10
const DUST_WIDE := 0.16

var _palette: Palette
var _plants: Array[Node3D] = []
var _starts: Array[float] = []
var _meshes: Array[Array] = []
var _dust: Array[MultiMeshInstance3D] = []
var _time := 0.0


func _init(palette: Palette, plants: Array[Node3D]) -> void:
	_palette = palette
	_plants = plants


func _ready() -> void:
	var middle := Vector3.ZERO
	for plant in _plants:
		middle += plant.position / _plants.size()
	var farthest := 0.01
	for plant in _plants:
		farthest = maxf(farthest, plant.position.distance_to(middle))
	var material := ShaderMaterial.new()
	material.shader = load("res://client/look/shaders/motes.gdshader")
	material.set_shader_parameter("mote_color", _palette.color("path"))
	material.set_shader_parameter("dusty", 1.0)
	for i in _plants.size():
		var far := _plants[i].position.distance_to(middle) / farthest
		var share := far * (1.0 - UNEVEN) + fposmod(i * 0.618, 1.0) * UNEVEN
		_starts.append(share * (SECONDS - ONE_TAKES))
		_meshes.append(_plants[i].find_children("*", "MeshInstance3D", true, false))
		_dust.append(_puff(_plants[i], i, material))
	_show()


func _process(delta: float) -> void:
	_time += delta
	if _time >= SECONDS:
		_time = SECONDS
		_show()
		queue_free()
		return
	_show()


## Holds one moment, for a picture.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_show()


func _show() -> void:
	for i in _plants.size():
		var since := _time - _starts[i]
		# Slow at the end, when the leaves are nearly in place.
		var grown := clampf(since / ONE_TAKES, 0.0, 1.0)
		if _time >= SECONDS:
			grown = 1.0
		for mesh: MeshInstance3D in _meshes[i]:
			mesh.set_instance_shader_parameter("grown", grown)
		var age := clampf((since - BREAKS) / DUST_SECONDS, 0.0, 1.0)
		_dust[i].visible = age > 0.0 and age < 1.0
		_dust[i].set_instance_shader_parameter("age", age)


func _puff(plant: Node3D, number: int, material: ShaderMaterial) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = QuadMesh.new()
	(many.mesh as QuadMesh).size = Vector2.ONE * 2.0
	many.instance_count = DUST
	for i in DUST:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var wide := 0.0
	for mesh: MeshInstance3D in _meshes[number]:
		wide = maxf(wide, mesh.get_aabb().get_longest_axis_size())
	wide = clampf(wide * DUST_WIDE, 0.3, 0.9)
	var puff := MultiMeshInstance3D.new()
	puff.multimesh = many
	puff.material_override = material
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.custom_aabb = AABB(Vector3(-2.5, -0.2, -2.5) * wide, Vector3(5.0, 2.5, 5.0) * wide)
	puff.set_instance_shader_parameter("room", Vector3.ONE * wide)
	puff.set_instance_shader_parameter("start", fposmod(number * 0.37, 1.0))
	add_child(puff)
	puff.position = plant.position
	return puff
