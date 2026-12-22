class_name AnimalChecks
extends RefCounted
## Checks that every kind of animal keeps its feet on the ground: in every movement, when it
## starts another one halfway, and on a slope. moves_show.gd runs it without a window.

const SLOPE := 20.0
## How far off a foot may be, as a share of how long the animal's legs are, but never less than
## half a centimetre.
const MOST := 0.12
const LEAST := 0.005

var _animals: Animals


func _init(animals: Animals) -> void:
	_animals = animals


func run(parent: Node3D) -> void:
	var moves := _animals.moves
	if moves.known("sheep", "juggle") != AnimalMoves.QUIET:
		push_error("an unknown word has to be a quiet stand")
	for kind: String in _animals.data:
		var model := _animals.place(parent, {"kind": kind}, Vector3.ZERO)
		var player: AnimationPlayer = model.get_node(AnimalMoves.PLAYER)
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var most := maxf(_leg(model) * MOST, LEAST)
		_check_changes(model, kind, most)
		_check_slope(model, kind, most)
		for doing: String in ["walk", "run"]:
			var speed: float = moves.metres(model, kind, doing) / moves.move(kind, doing)["seconds"]
			print("moves: a %s %ss at %.2f metres a second" % [kind, doing, speed])
			if speed <= 0.0:
				push_error("%s, %s: it doesn't get ahead" % [kind, doing])
		model.free()


func _check_changes(model: Node3D, kind: String, most: float) -> void:
	var player: AnimationPlayer = model.get_node(AnimalMoves.PLAYER)
	var words := _animals.moves.words(kind)
	var bones := People.skeleton(model)
	var paws: Paws = bones.get_node(Paws.NAME)
	bones.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var flat := func(_x: float, _z: float) -> float: return 0.0
	paws.checks = true
	var worst := 0.0
	var pair := ""
	for from in words:
		for to in words:
			for start: float in [0.3, 0.75]:
				_animals.moves.play(model, kind, from, start)
				player.advance(1.0)
				_animals.moves.play(model, kind, to)
				for step in 6:
					player.advance(0.1)
					bones.advance(0.1)
					# Otherwise it waits for the end of the frame.
					bones.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
					var low: float = _feet(model, flat).min()
					low = paws.after if paws.active else low
					if low < worst:
						worst = low
						pair = "%s to %s" % [from, to]
	_tell(kind, "between two movements", -worst, most, pair)


## On a slope, how far each foot is from as high as it's lifted on flat ground.
func _check_slope(model: Node3D, kind: String, most: float) -> void:
	var player: AnimationPlayer = model.get_node(AnimalMoves.PLAYER)
	var slope := func(x: float, _z: float) -> float: return x * tan(deg_to_rad(SLOPE))
	var worst := 0.0
	var who := ""
	for doing in _animals.moves.words(kind):
		_animals.moves.play(model, kind, doing)
		player.advance(1.0)
		for i in 24:
			player.advance(0.13)
			model.transform = Transform3D.IDENTITY
			var lifted := _feet(model, func(_x: float, _z: float) -> float: return 0.0)
			_animals.stand_on(model, kind, slope, 45.0 * (i % 8))
			var leaning := _feet(model, slope)
			for foot in lifted.size():
				var off := absf(leaning[foot] * cos(deg_to_rad(SLOPE)) - lifted[foot])
				if off > worst:
					worst = off
					who = doing
	model.transform = Transform3D.IDENTITY
	_tell(kind, "on a slope", worst, most, who)


func _tell(kind: String, where: String, off: float, most: float, who: String) -> void:
	print("moves: %s %s, a foot is off by %.3f (%s)" % [kind, where, off, who])
	if off > most:
		push_error("%s, %s: a foot is off by %.3f %s" % [kind, who, off, where])


func _leg(model: Node3D) -> float:
	var bones := People.skeleton(model)
	return bones.get_bone_global_rest(_legs(bones)[0]).origin.y


func _legs(bones: Skeleton3D) -> Array:
	return range(bones.get_bone_count()).filter(
		func(bone: int) -> bool: return bones.get_bone_name(bone).begins_with("leg")
	)


## How high each foot is over the ground, its toes or its heel, whichever is lower.
func _feet(model: Node3D, ground: Callable) -> Array[float]:
	var bones := People.skeleton(model)
	var toes: Vector2 = AnimalMoves.TOES[model.get_meta("kind")]
	var found: Array[float] = []
	for leg: int in _legs(bones):
		var low := INF
		for foot in Paws.ends(bones, leg, toes):
			var at := bones.global_transform * foot
			low = minf(low, at.y - ground.call(at.x, at.z))
		found.append(low)
	return found
