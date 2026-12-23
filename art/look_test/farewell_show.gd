class_name FarewellShow
extends Node3D
## Shows farewell.gd in the look test: an old man on a bench in the evening, and two who see it.

## The view, how many seconds after his eyes fell shut, and the time of day.
const MOMENTS := [
	["farewell", 0.0, "dusk"],
	["farewell", 3.4, "dusk"],
	["farewell", 6.4, "dusk"],
	["farewell_up", 10.6, "dusk"],
	["farewell_up", 15.3, "night"],
	["farewell", 14.0, "dusk"],
]
const WHO := {
	"skin": 2,
	"hair_colour": "hair_elder",
	"top": "path",
	"family": "clothes_cool",
	"cut": "tunic",
	"hair": "hair_ring",
	"hat": "brim_hat",
	"with": "none",
	"size": "elder",
	"beard": true,
	"doing": "drift_off"
}
const TURN := -14.0
const NAME := "the old man"
const WAY := Vector3(0.45, 0.62, -0.70)
## Where they stand, which way they look, and their colour.
const NEAR := [
	[Vector3(-3.0, 0.0, -1.6), 62.0, "clothes_warm"], [Vector3(-3.7, 0.0, -0.7), 74.0, "green"]
]

var _people: People
var _palette: Palette
var _camera: Camera3D
var _stars: Remembered
var _farewell: Farewell
var _person: Node3D


func _init(people: People, palette: Palette, camera: Camera3D, stars: Remembered) -> void:
	_people = people
	_palette = palette
	_camera = camera
	_stars = stars


func _ready() -> void:
	for one: Array in NEAR:
		var who := {"skin": 3, "top": "wall_lit", "family": one[2], "hat": "cap", "with": "none"}
		who.merge({"trade": "", "gesture": "look_up", "gesture_at": 0.5})
		_people.place(self, who, one[0], one[1])
	show_at(0.0)


## His own stars, in a place that the camera sees. They're dark until his light is there.
static func star(stars: Remembered) -> Dictionary:
	stars.ways[NAME] = WAY.normalized()
	stars.expect(NAME)
	return {"id": NAME, "trade": "fisher", "age": 71}


## One moment of that evening.
func show_at(seconds: float) -> void:
	if _farewell:
		_farewell.free()
		_person.free()
	_person = _people.place(self, WHO, Vector3(0.0, Farewell.BENCH, 0.0), TURN)
	for i in 2:
		await get_tree().process_frame
	_farewell = Farewell.new(_people, _palette)
	add_child(_farewell)
	_farewell.camera = _camera
	_farewell.begin(_person, WHO, WAY)
	_farewell.stop_at(seconds)
	if seconds > Farewell.SECONDS:
		_stars.welcome(NAME)
		_stars.set_process(false)
		_stars._process(seconds - Farewell.SECONDS)
	for i in 6:
		await RenderingServer.frame_post_draw


## All moments on one page.
static func page(pictures: Array[Image], small: Vector2i) -> Image:
	var rows := ceili(pictures.size() / 2.0)
	var made := Image.create_empty(small.x * 2, small.y * rows, false, Image.FORMAT_RGB8)
	for i in pictures.size():
		pictures[i].convert(Image.FORMAT_RGB8)
		pictures[i].resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
		var corner := Vector2i(i % 2, i / 2) * small
		made.blit_rect(pictures[i], Rect2i(Vector2i.ZERO, small), corner)
	return made
