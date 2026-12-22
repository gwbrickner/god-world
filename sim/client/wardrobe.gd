extends RefCounted
## Every tool and piece of clothing of the kit, handed out one at a time. A villager has only the
## parts they've shown so far: with all of them on everybody, a village would have more meshes
## with colours of their own than the graphics card keeps room for.

const Materials := preload("res://client/look/materials.gd")

## What each villager's meshes have of their own.
const OWN: Array[String] = ["person", "own", "own_accent"]
const LEVEL := "_lod0"

var _materials: Materials
var _bodies: Dictionary[String, Node] = {}  # as they come from the file


## `scenes` has the kit's bodies by name.
func _init(scenes: Dictionary, materials: Materials) -> void:
	_materials = materials
	for body: String in scenes:
		_bodies[body] = (scenes[body] as PackedScene).instantiate()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for body: Node in _bodies.values():
			body.free()


## Puts a part on somebody, in every level of detail. `like` are meshes they have already, which
## say what colours they are and from how far away each level shows. Returns the new ones.
func put_on(bones: Skeleton3D, body: String, part: String, like: Array[Node]) -> Array[Node]:
	var added: Array[Node] = []
	for mesh: MeshInstance3D in _bodies[body].find_children(part + "_lod?", "MeshInstance3D"):
		var copy := mesh.duplicate() as MeshInstance3D
		copy.name = mesh.name
		for i in copy.mesh.get_surface_count():
			var kind := copy.mesh.surface_get_material(i).resource_name
			copy.set_surface_override_material(i, _materials.paint(kind))
		for other: MeshInstance3D in like:
			if other.name.right(LEVEL.length()) == copy.name.right(LEVEL.length()):
				_match(copy, other)
				break
		bones.add_child(copy)
		added.append(copy)
	return added


func _match(copy: MeshInstance3D, other: MeshInstance3D) -> void:
	for value in OWN:
		copy.set_instance_shader_parameter(value, other.get_instance_shader_parameter(value))
	copy.visibility_range_begin = other.visibility_range_begin
	copy.visibility_range_end = other.visibility_range_end
	copy.cast_shadow = other.cast_shadow
