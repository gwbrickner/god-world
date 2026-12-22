extends Node3D
## Shows on the island what a power is about to do, and says there what became of it (#509): a
## soft ring on the ground, or a glow around somebody or a place.

const Names := preload("res://client/names.gd")

const WARM := Color("ffd267")
## The ring of a gift, and the room around a person, in metres.
const SPOT := Vector3(2.4, 5.0, 2.4)
const PULSES := 2.6
const PIXELS := 96
## The answer rises a little and fades, in metres and seconds.
const SAYS_FOR := 7.0
const FADES_FOR := 1.2
const RISES := 0.5
const ABOVE := 1.9
const WIDE := 760.0
const FONT_SIZE := 42
const WAITS := "…"
const NO_ANSWER := "No answer came."
const GIVES_UP := 15.0


## What the sim said about one use, or that it hasn't yet.
class Answer:
	extends RefCounted
	var label: Label3D
	var where: Callable  # () -> Vector3, because people walk on
	var seconds := 0.0
	var is_waiting := true


static var _picture: Texture2D

var _ring := Decal.new()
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


func clear() -> void:
	_ring.visible = false


func is_marking() -> bool:
	return _ring.visible


## A use is on its way to the sim. `where` gives the spot it's for.
func wait_for(id: String, where: Callable) -> void:
	var answer := Answer.new()
	answer.where = where
	answer.label = Names.label(WAITS)
	answer.label.visible = true
	answer.label.font_size = FONT_SIZE
	answer.label.width = WIDE
	answer.label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	answer.label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(answer.label)
	_answers[id] = answer
	_show(id, 0.0)


## The sim has answered. Does nothing when nobody waits for it.
func say(id: String, text: String) -> void:
	if id in _answers:
		_answers[id].label.text = text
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
	var share := 0.0 if answer.is_waiting else answer.seconds / SAYS_FOR
	var at: Vector3 = answer.where.call()
	answer.label.position = at + Vector3.UP * (ABOVE + RISES * share)
	var left := SAYS_FOR - answer.seconds
	answer.label.modulate.a = 1.0 if answer.is_waiting else clampf(left / FADES_FOR, 0.0, 1.0)
	answer.label.outline_modulate.a = answer.label.modulate.a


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
