extends MultiMeshInstance3D
## Many small things that fly for some seconds: the hail he sends, or straw from a torn roof (#725).
## Each one's way is a function of the time alone, so a picture can stop it anywhere.


## Where one starts, how fast it goes, and when it begins, in metres and seconds.
class Bit:
	extends RefCounted
	var from := Vector3.ZERO
	var push := Vector3.ZERO
	var starts := 0.0
	var ground := 0.0
	var size := 1.0


## The air slows them down by this share in a second, and they're pulled down so fast.
var slows := 0.0
var falls := 9.8
## How much of its speed one has left when it bounces.
var bounces := 0.0
var seconds := 1.0

var _bits: Array[Bit] = []
var _time := 0.0


func _init(mesh: Mesh, paint: Material, bits: Array[Bit], lasts: float) -> void:
	_bits = bits
	seconds = lasts
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = bits.size()
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ready() -> void:
	show_at(_time)


func _process(delta: float) -> void:
	_time += delta
	show_at(_time)
	if is_over():
		set_process(false)


func is_over() -> bool:
	return _time >= seconds


## All of them lie there already.
func skip() -> void:
	_time = seconds
	set_process(false)
	if is_inside_tree():
		show_at(_time)


## Only this share of them, for what melts.
func show_share(share: float) -> void:
	multimesh.visible_instance_count = ceili(clampf(share, 0.0, 1.0) * _bits.size())


func show_at(time: float) -> void:
	for i in _bits.size():
		var bit := _bits[i]
		var at := place_of(bit, time)
		var turn := Vector3(0.0, i * 2.3, 0.0)
		if at.y > bit.ground:
			turn += Vector3(5.0, 3.5, 0.0) * time
		var size := Vector3.ONE * (bit.size if time >= bit.starts else 0.0001)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_euler(turn).scaled(size), at))


## It falls, bounces once if it does, and lies still where it comes down again.
func place_of(bit: Bit, time: float) -> Vector3:
	var since := maxf(time - bit.starts, 0.0)
	var down := -bit.push.y
	var high := bit.from.y - bit.ground
	var lands := (sqrt(down * down + 2.0 * falls * high) - down) / falls
	var up := (down + falls * lands) * bounces
	var after := clampf(since - lands, 0.0, 2.0 * up / falls)
	var going := minf(since, lands) + after
	var along := going if slows <= 0.0 else (1.0 - exp(-going * slows)) / slows
	var at := bit.from + bit.push * along
	var fallen := minf(since, lands)
	at.y = bit.from.y - down * fallen - falls / 2.0 * fallen * fallen
	at.y += up * after - falls / 2.0 * after * after
	return at
