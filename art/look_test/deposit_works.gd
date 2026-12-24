class_name DepositWorks
extends RefCounted
## Moves what people have built on a big deposit (#727): the crane in the quarry, the clay mill, and
## the mine's cart. All of it goes by how far somebody has walked, and stands still without them.
##   var works := DepositWorks.new(building)   # with the parts of quarry_crane, clay_works or mine
##   works.go(metres)                          # each frame: how far they've walked since the last
##   works.stand()                             # where they are, in the building's own space
##   works.doing()                             # and their movement: walk, grind or pull

## The crane. deposits.py has the same numbers, with y and z the other way round.
const AXLE := Vector3(-2.60, 1.30, 0.30)
const WHEEL := 1.07
const MAST := Vector3(-2.60, 0.0, -0.75)
const TIP := 3.72
const HOOK := 0.98
## How far one block's way is, in metres that somebody walks in the wheel.
const ROUND := 16.0
## How high it's lifted over the rock, and how far the arm swings then, to the pile.
const LIFTS := 2.35
const PILE := 0.46
const SWINGS := deg_to_rad(-60.0)
## Share of a round -> how high, and how far it has swung.
const WAY: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.05, 0.0, 0.0),
	Vector3(0.42, LIFTS, 0.0),
	Vector3(0.62, LIFTS, 1.0),
	Vector3(0.76, PILE, 1.0),
	Vector3(0.80, PILE, 1.0),
	Vector3(0.86, 1.5, 1.0),
	Vector3(0.95, 1.5, 0.0),
	Vector3(1.0, 0.0, 0.0),
]
const LETS_GO := 0.78
## A block lies on the pile until this far into the next round. The next one is cut from here on.
const TAKEN := 0.30
const CUT := 0.84

## The clay mill: how far from its middle they push.
const PUSHES_AT := 0.80

## The mine's cart: how far it goes in, and where its bow is, from the end of the track.
const GOES_IN := 2.3
const BOW := Vector3(1.80, 0.03, 2.52)
const PUSHES_BEHIND := 0.30

var _building: Node3D
var _parts: Dictionary[String, Array] = {}  # part -> its levels of detail
var _second: Array[Node3D] = []
var _walked := 0.0


func _init(building: Node3D) -> void:
	_building = building
	for mesh: Node in building.find_children("*_lod*", "Node3D", true, false):
		var part := mesh.name.left(mesh.name.rfind("_lod"))
		if part not in _parts:
			_parts[part] = []
		_parts[part].append(mesh)
	# While one block lies on the pile, the next one is on its way.
	for mesh: Node3D in _parts.get("load", []):
		var other: Node3D = mesh.duplicate()
		mesh.get_parent().add_child(other)
		_second.append(other)
	go(0.0)


func go(metres: float) -> void:
	_walked += metres
	if "wheel" in _parts:
		_show_crane()
	elif "bar" in _parts:
		var middle: Vector3 = _spot("mill").origin
		_turn("bar", middle, Vector3.UP, _walked / PUSHES_AT)
	elif "cart" in _parts:
		_show_cart()


## Which movement goes with it.
func doing() -> String:
	if "wheel" in _parts:
		return "walk"
	return "grind" if "bar" in _parts or _is_going_in() else "pull"


## Where whoever moves it stands. The first of them, if two push the clay mill.
func stand() -> Transform3D:
	if "wheel" in _parts:
		return _spot("tread")
	if "bar" in _parts:
		var middle: Vector3 = _spot("mill").origin
		var turn := Basis(Vector3.UP, _walked / PUSHES_AT)
		var from := _spot("push")
		return Transform3D(turn * from.basis, middle + turn * (from.origin - middle))
	var bow := BOW + Vector3.FORWARD * _in()
	if _is_going_in():
		return Transform3D(Basis(Vector3.UP, PI), bow + Vector3.BACK * PUSHES_BEHIND)
	return Transform3D(Basis.IDENTITY, bow)


## How high the hook is, and how far the arm has swung, at a share of a round.
static func hook_at(share: float) -> Vector2:
	for i in range(1, WAY.size()):
		if share <= WAY[i].x:
			var t := smoothstep(WAY[i - 1].x, WAY[i].x, share)
			return Vector2(WAY[i - 1].y, WAY[i - 1].z).lerp(Vector2(WAY[i].y, WAY[i].z), t)
	return Vector2.ZERO


func _show_crane() -> void:
	# Whoever walks in it goes to the right, so its foot goes to the left.
	_turn("wheel", AXLE, Vector3.BACK, -_walked / WHEEL)
	var rounds := _walked / ROUND
	var share := fposmod(rounds, 1.0)
	var hook := hook_at(share)
	_turn("jib", MAST, Vector3.UP, hook.y * SWINGS)
	var hangs := _swung(hook.y) * Transform3D(Basis.IDENTITY, Vector3.UP * hook.x)
	_place("hook", hangs)
	_place("sling", hangs)
	_show("sling", share < LETS_GO)
	# The rope is as long as from the tip down to the hook.
	var long := (TIP - HOOK - hook.x) / (TIP - HOOK)
	var shorter := Transform3D(
		Basis.from_scale(Vector3(1.0, long, 1.0)), Vector3.UP * TIP * (1.0 - long)
	)
	_place("rope", _swung(hook.y) * shorter)
	var is_odd := posmod(floori(rounds), 2) == 1
	_show_block(_parts["load"], share + (1.0 if is_odd else 0.0))
	_show_block(_second, share + (0.0 if is_odd else 1.0))


## One block's way: `at` is 0 when the crane takes it, and 1 a round later.
func _show_block(block: Array, at: float) -> void:
	var hook := hook_at(minf(at, LETS_GO))
	var size := 1.0 - smoothstep(1.0 + TAKEN, 1.0 + TAKEN + 0.03, at)
	if at > 1.0 + CUT:
		hook = Vector2.ZERO
		size = smoothstep(1.0 + CUT, 1.0 + CUT + 0.05, at)
	var place := _swung(hook.y) * Transform3D(Basis.IDENTITY, Vector3.UP * hook.x)
	for mesh: Node3D in block:
		var foot := (mesh as MeshInstance3D).mesh.get_aabb().get_center() * Vector3(1, 0, 1)
		var small := Basis.from_scale(Vector3.ONE * maxf(size, 0.01))
		mesh.transform = place * Transform3D(small, foot - small * foot)
		mesh.visible = size > 0.0


static func _swung(share: float) -> Transform3D:
	var turn := Basis(Vector3.UP, share * SWINGS)
	return Transform3D(turn, MAST - turn * MAST)


func _show_cart() -> void:
	var there := Transform3D(Basis.IDENTITY, Vector3.FORWARD * _in())
	_place("cart", there)
	# It's filled in the dark, and emptied at the end of the track.
	var size := 0.0 if _is_going_in() else smoothstep(0.0, 0.15, _in())
	for ore: MeshInstance3D in _parts["ore"]:
		var foot := ore.mesh.get_aabb().get_center()
		foot.y = ore.mesh.get_aabb().position.y
		var small := Basis.from_scale(Vector3.ONE * maxf(size, 0.01))
		ore.transform = there * Transform3D(small, foot - small * foot)
		ore.visible = size > 0.0


## How far the cart is in the tunnel, in metres.
func _in() -> float:
	return pingpong(_walked, GOES_IN)


func _is_going_in() -> bool:
	return fposmod(_walked, GOES_IN * 2.0) < GOES_IN


func _turn(part: String, middle: Vector3, axis: Vector3, angle: float) -> void:
	var turn := Basis(axis, angle)
	_place(part, Transform3D(turn, middle - turn * middle))


func _place(part: String, at: Transform3D) -> void:
	for mesh: Node3D in _parts.get(part, []):
		mesh.transform = at


func _show(part: String, is_shown: bool) -> void:
	for mesh: Node3D in _parts.get(part, []):
		mesh.visible = is_shown


func _spot(name: String) -> Transform3D:
	return (_building.find_child(name, true, false) as Node3D).transform
