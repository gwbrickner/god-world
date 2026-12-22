extends Node3D
## The rope between somebody's right hand and an animal they lead. It hangs through a little and
## goes along with both of them:
##   Lead.tie(models, person, sheep)
## While it's there the hand counts as full, so a gesture uses the other one.

const ModelSet := preload("res://client/look/model_set.gd")
const People := preload("res://client/look/people.gd")
const Lead := preload("res://client/look/lead.gd")

const NAME := "Lead"
## Where an adult's hand and an animal's neck hold it, in the bone's own space.
const NECK_UP := 0.02

var _hand: Skeleton3D
var _neck: Skeleton3D
var _held_by: int
var _tied_to: int


static func tie(models: ModelSet, person: Node3D, animal: Node3D) -> Lead:
	untie(person)
	var rope := Lead.new()
	rope.name = NAME
	rope._hand = People.skeleton(person)
	rope._neck = People.skeleton(animal)
	rope._held_by = rope._hand.find_bone("wrist_right")
	rope._tied_to = rope._neck.find_bone("neck")
	rope._hand.add_child(rope)
	models.place(rope, "lead", Vector3.ZERO)
	rope.top_level = true
	rope._hang()
	return rope


static func untie(person: Node3D) -> void:
	var old := People.skeleton(person).get_node_or_null(NAME)
	if old != null:
		People.skeleton(person).remove_child(old)
		old.free()


func _process(_delta: float) -> void:
	if is_instance_valid(_neck):
		_hang()
	else:
		queue_free()


func _hang() -> void:
	var from := _hand.global_transform * _hand.get_bone_global_pose(_held_by).origin
	var to := _neck.global_transform * _neck.get_bone_global_pose(_tied_to).origin
	to += Vector3.UP * NECK_UP
	var way := to - from
	if way.length() < 0.01:
		return
	var side := Vector3.UP.cross(way).normalized()
	if side == Vector3.ZERO:
		side = Vector3.RIGHT
	global_transform = Transform3D(Basis(side, Vector3.UP, way), from)
