extends Node3D
## Shows on the island what a power is about to do, and says there what became of it (#509): a
## soft ring on the ground, or a glow around somebody or a place.

const Frames := preload("res://client/look/frames.gd")

const WARM := Color("ffd267")
## The ring of a gift, and the room around a person, in metres.
const SPOT := Vector3(2.4, 5.0, 2.4)
## Where the ring is in its picture, as a share of the way from the middle to the edge.
const RING_AT := 0.83
const PULSES := 2.6
const PIXELS := 96
## The answer stands on paper above somebody or a place, for so many seconds, and then fades. For a
## spot it stands beside it, so that one sees what falls there. Where the spot isn't in the picture,
## it stands at the bottom.
const SAYS_FOR := 7.0
const FADES_FOR := 1.2
const ABOVE := 1.9
const BESIDE := 1.7
const INK := Color("3b2f25")
const FONT_SIZE := 18
const WIDEST := 420.0
const EDGE := 12.0
const FROM_BELOW := 90.0
const WAITS := "…"
const NO_ANSWER := "No answer came."
const GIVES_UP := 15.0


## What the sim said about one use, or that it hasn't yet.
class Answer:
	extends RefCounted
	var label: Label
	var where: Callable  # () -> Vector3, because people walk on
	var is_beside := false
	var seconds := 0.0
	var is_waiting := true


static var _picture: Texture2D

var _ring := Decal.new()
var _papers := CanvasLayer.new()
var _seconds := 0.0
var _answers: Dictionary[String, Answer] = {}  # by the id of the message


func _init() -> void:
	_ring.texture_albedo = _ring_picture()
	_ring.texture_emission = _ring.texture_albedo
	_ring.modulate = WARM
	_ring.upper_fade = 0.3
	_ring.lower_fade = 0.3
	_ring.visible = false
	add_child(_ring)
	_papers.layer = 0  # under the windows
	add_child(_papers)


func _process(delta: float) -> void:
	_seconds += delta
	var pulse := 0.5 + 0.5 * sin(_seconds * PULSES)
	_ring.albedo_mix = lerpf(0.55, 0.85, pulse)
	_ring.emission_energy = lerpf(0.35, 0.8, pulse)
	for id: String in _answers.keys():
		_show(id, delta)


## Around what's at `at` and takes up `room`.
func mark(at: Vector3, room := SPOT) -> void:
	_ring.position = at
	_ring.size = room
	_ring.visible = true


## Around a spot, as far as the power goes: `reach` in metres, or 0 for one that only drops
## something there.
func mark_spot(at: Vector3, reach: float) -> void:
	if reach <= 0.0:
		mark(at)
		return
	var wide := reach * 2.0 / RING_AT
	mark(at, Vector3(wide, maxf(SPOT.y, wide), wide))  # high enough for a hill in it


func clear() -> void:
	_ring.visible = false


func is_marking() -> bool:
	return _ring.visible


## A use is on its way to the sim. `where` gives the spot it's for, and the answer stands above
## that or `beside` it.
func wait_for(id: String, where: Callable, beside := false) -> void:
	var answer := Answer.new()
	answer.is_beside = beside
	answer.where = where
	answer.label = Label.new()
	answer.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	answer.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	answer.label.add_theme_stylebox_override("normal", Frames.box("paper"))
	answer.label.add_theme_color_override("font_color", INK)
	answer.label.add_theme_font_size_override("font_size", FONT_SIZE)
	_papers.add_child(answer.label)
	_write(answer.label, WAITS)
	_answers[id] = answer
	_show(id, 0.0)


## The sim has answered. Does nothing when nobody waits for it.
func say(id: String, text: String) -> void:
	if id in _answers:
		_write(_answers[id].label, text)
		_answers[id].is_waiting = false
		_answers[id].seconds = 0.0


## Everything that's said right now, for tests.
func texts() -> Array:
	return _answers.values().map(func(answer: Answer) -> String: return answer.label.text)


func forget() -> void:
	for answer: Answer in _answers.values():
		answer.label.queue_free()
	_answers.clear()
	clear()


func _show(id: String, delta: float) -> void:
	var answer := _answers[id]
	answer.seconds += delta
	if answer.is_waiting:
		if answer.seconds > GIVES_UP:
			say(id, NO_ANSWER)
	elif answer.seconds > SAYS_FOR:
		answer.label.queue_free()
		_answers.erase(id)
		return
	var spot: Vector3 = answer.where.call()
	answer.label.reset_size()
	if answer.is_beside:
		answer.label.position = _place_beside(answer.label.size, spot)
	else:
		answer.label.position = _place_for(answer.label.size, spot + Vector3.UP * ABOVE)
	var left := SAYS_FOR - answer.seconds
	answer.label.modulate.a = 1.0 if answer.is_waiting else clampf(left / FADES_FOR, 0.0, 1.0)


## On as many lines as it needs, and no wider than it has to be.
static func _write(label: Label, text: String) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.custom_minimum_size.x = 0.0
	label.text = text
	if label.get_combined_minimum_size().x > WIDEST:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = WIDEST
		label.size = Vector2(WIDEST, 0.0)  # it only knows its lines once it's that wide
		label.get_line_count()
	label.reset_size()


## Where a paper of this size goes on the screen.
func _place_for(size: Vector2, at: Vector3) -> Vector2:
	var screen := get_viewport().get_visible_rect().size
	var below := Vector2(screen.x / 2.0, screen.y - FROM_BELOW)
	var camera := get_viewport().get_camera_3d()
	if camera != null and not camera.is_position_behind(at):
		var there := camera.unproject_position(at)
		if Rect2(Vector2.ZERO, screen).has_point(there):
			below = there
	var most := (screen - size - Vector2.ONE * EDGE).max(Vector2.ONE * EDGE)
	return (below - Vector2(size.x / 2.0, size.y)).clamp(Vector2.ONE * EDGE, most)


## Right of the spot, or left of it when there's no room. What falls comes from straight above.
func _place_beside(size: Vector2, spot: Vector3) -> Vector2:
	var screen := get_viewport().get_visible_rect().size
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(spot):
		return _place_for(size, spot)
	var there := camera.unproject_position(spot)
	if not Rect2(Vector2.ZERO, screen).has_point(there):
		return _place_for(size, spot)
	var off := camera.unproject_position(spot + camera.global_basis.x * BESIDE).x - there.x
	var left := there.x + off
	if left + size.x > screen.x - EDGE:
		left = there.x - off - size.x
	var most := (screen - size - Vector2.ONE * EDGE).max(Vector2.ONE * EDGE)
	return Vector2(left, there.y - size.y / 2.0).clamp(Vector2.ONE * EDGE, most)


## A soft ring with a little light in it.
static func _ring_picture() -> Texture2D:
	if _picture == null:
		var image := Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
		for i in PIXELS * PIXELS:
			var pixel := Vector2i(i % PIXELS, i / PIXELS)
			var off := (Vector2(pixel) + Vector2(0.5, 0.5)).distance_to(Vector2.ONE * PIXELS / 2.0)
			var far := off / (PIXELS / 2.0)
			var ring := smoothstep(0.68, 0.80, far) * (1.0 - smoothstep(0.86, 0.98, far))
			var strong := maxf(ring, 0.22 * (1.0 - smoothstep(0.7, 0.9, far)))
			image.set_pixelv(pixel, Color(strong, strong, strong, strong))
		_picture = ImageTexture.create_from_image(image)
	return _picture
