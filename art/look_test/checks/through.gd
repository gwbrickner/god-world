extends SceneTree
## Writes down where every bone is at 16 moments of each movement and gesture, for through.py.
##   godot --headless --path art/look_test -s res://checks/through.gd -- <file.json>

const MOMENTS := 16
const BODIES: Array[String] = ["adult", "elder", "child", "small_child"]


func _init() -> void:
	var palette := Palette.new("summer")
	var people := People.new(ModelSet.new(Paints.new(palette)), palette)
	var found := {}
	for body in BODIES:
		var root := Node3D.new()
		get_root().add_child(root)
		var bones := People.skeleton(people.place(root, {"size": body}, Vector3.ZERO))
		var always: Dictionary = people.data["bodies"].get(body, {})
		var names: Array[String] = []
		for bone in bones.get_bone_count():
			names.append(bones.get_bone_name(bone))
		var moves := {}
		for doing: String in people.moves.data:
			var ways: Array[String] = [doing]
			if people.moves.data[doing]["based"] == "sit":
				ways.append(doing + "@0.00")
			for way in ways:
				moves[way] = []
				for i in MOMENTS:
					Poser.put(bones, people.moves.moment(way, float(i) / MOMENTS), always)
					moves[way].append(_places(bones, bones.get_bone_pose))
		for word: String in people.gestures.data:
			if people.gestures.data[word].get("grown", false) and "child" in body:
				continue
			for holds: String in ["none", "right", "left"]:
				var mirrored: bool = people.gestures.data[word]["hands"] == 1 and holds == "right"
				var way := {
					"word": word, "body": body, "holds": holds, "size": 1.0, "left": mirrored
				}
				var name := "%s@%s" % [word, holds]
				moves[name] = []
				for i in MOMENTS:
					Poser.put(bones, people.gestures.moment(way, (i + 0.5) / MOMENTS), always)
					moves[name].append(_places(bones, bones.get_bone_pose))
		found[body] = {"bones": names, "rest": _places(bones, bones.get_bone_rest), "moves": moves}
	var animals := Animals.new(ModelSet.new(Paints.new(palette)), palette)
	for kind: String in animals.data:
		var root := Node3D.new()
		get_root().add_child(root)
		var bones := People.skeleton(animals.place(root, {"kind": kind}, Vector3.ZERO))
		var moves := {}
		for word in animals.moves.words(kind):
			moves[word] = []
			for i in MOMENTS:
				var now := animals.moves.moment(kind, word, float(i) / MOMENTS)
				var bent := animals.moves.bend(kind, bones, now)
				for bone in bones.get_bone_count():
					bones.set_bone_pose_rotation(bone, bent["turns"][bone])
					if bones.get_bone_parent(bone) < 0:
						var rest := bones.get_bone_rest(bone).origin
						bones.set_bone_pose_position(bone, rest + bent["place"])
				moves[word].append(_places(bones, bones.get_bone_pose))
		var names := range(bones.get_bone_count()).map(bones.get_bone_name)
		found[kind] = {
			"bones": names,
			"rest": _places(bones, bones.get_bone_rest),
			"moves": moves,
			"animal": true
		}
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(found))
	print("through: ready")
	quit()


## Each bone's three axes and its place, in the model's space, one number after another.
func _places(bones: Skeleton3D, own: Callable) -> Array[float]:
	var places: Array[float] = []
	for bone in bones.get_bone_count():
		var place: Transform3D = own.call(bone)
		var parent := bones.get_bone_parent(bone)
		while parent >= 0:
			place = own.call(parent) * place
			parent = bones.get_bone_parent(parent)
		for axis: Vector3 in [place.basis.x, place.basis.y, place.basis.z, place.origin]:
			places.append_array([axis.x, axis.y, axis.z])
	return places
