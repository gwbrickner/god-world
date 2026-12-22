class_name GestureShow
extends Node3D
## Everybody makes a gesture, over and over: alone, for two, sitting, walking and with their
## hands full. moves_show.gd shows it when G is pressed.

const AT := Vector3(60.0, 0.0, 0.0)
const ACROSS := 8
const APART := Vector2(1.75, 2.9)
const REST := 1.1
const SEAT := 0.42
## The gestures again, on top of something else: who, what they do, what they hold, the gesture.
const BUSY := [
	["adult", "walk", "none", "wave"],
	["adult", "carry", "logs", "nod"],
	["elder", "sit", "none", "laugh"],
	["child", "sit", "none", "yawn"],
	["adult", "chop", "axe", "wipe_brow"],
	["adult", "stand", "pick", "shrug"],
	["elder", "stand", "stick", "wave"],
	["child", "stand", "toy", "cheer"],
]
## Who does it with whom.
const PAIRS := {
	"hug": ["adult", "child"],
	"hold_hands": ["elder", "adult"],
	"propose": ["adult", "adult"],
	"kiss": ["adult", "adult"],
}
const SIZES: Array[String] = ["adult", "adult", "elder", "child"]
const CLOTHES: Array[String] = ["clothes_cool", "green", "red", "orange", "roof"]

var _people: People
var _models: ModelSet
var _name: Callable
var _all := []


## `name_tag` writes a name over somebody: called with the place, the text and how high.
func _init(people: People, models: ModelSet, name_tag: Callable) -> void:
	_people = people
	_models = models
	_name = name_tag


func _ready() -> void:
	position = AT
	for word: String in _people.gestures.data:
		if word in PAIRS:
			_show_pair(word)
		else:
			_show(word, SIZES[_all.size() % SIZES.size()], "stand", "none")
	for busy: Array in BUSY:
		_show(busy[3], busy[0], busy[1], busy[2])


func _process(delta: float) -> void:
	if not visible:
		return
	for one: Dictionary in _all:
		one["wait"] -= delta
		if one["wait"] > 0.0:
			continue
		var word: String = one["word"]
		one["wait"] = float(_people.gestures.data[word]["seconds"]) + REST
		var models: Array = one["models"]
		for i in models.size():
			var other: Node3D = models[1 - i] if models.size() > 1 else null
			var own: String = "nod" if word == "propose" and i == 1 else word
			_people.gestures.play(models[i], own, one["bodies"][i], other)


func look(camera: Camera3D, turn: float) -> void:
	var middle := AT + Vector3(0.0, 0.3, 0.4)
	camera.look_at_from_position(middle + Vector3(sin(turn) * 14.5, 8.0, cos(turn) * 14.5), middle)


func _show(word: String, body: String, doing: String, holds: String) -> void:
	var spot := _spot(word if doing == "stand" and holds == "none" else "%s, %s" % [doing, word])
	var seated := doing == "sit"
	if seated:
		_models.place(spot, "bench", Vector3.ZERO)
	var up := SEAT if seated else 0.0
	var model := _people.place(spot, _who(body, doing, holds), Vector3(0.0, up, 0.0))
	_all.append({"word": word, "models": [model], "bodies": [body], "wait": _all.size() * 0.13})


func _show_pair(word: String) -> void:
	var spot := _spot(word)
	var bodies: Array = PAIRS[word]
	var models: Array[Node3D] = []
	for i in 2:
		models.append(_people.place(spot, _who(bodies[i], "stand", "none", i), Vector3(i, 0, 0)))
		models[i].position.x -= 0.5
	var places := _people.gestures.places(word, models[0], models[1])
	for i in 2:
		models[i].position = places[i][0]
		models[i].rotation_degrees.y = places[i][1]
	_all.append({"word": word, "models": models, "bodies": bodies, "wait": _all.size() * 0.13})


func _who(body: String, doing: String, holds: String, more := 0) -> Dictionary:
	var number := _all.size() + more
	return {
		"size": body,
		"trade": "",
		"doing": doing,
		"with": holds,
		"cut": "dress" if number % 2 else "tunic",
		"hair": "hair_braids" if number % 2 else "hair_short",
		"skin": number % 5,
		"top": CLOTHES[number % CLOTHES.size()],
		"start": fposmod(number * 0.37, 1.0),
	}


func _spot(text: String) -> Node3D:
	var place := _all.size()
	var rows := ceili(float(_people.gestures.data.size() + BUSY.size()) / ACROSS)
	var spot := Node3D.new()
	add_child(spot)
	spot.position = Vector3(
		(place % ACROSS - (ACROSS - 1) * 0.5) * APART.x,
		0.0,
		(place / ACROSS - (rows - 1) * 0.5) * APART.y
	)
	_name.call(spot, text, 1.38)
	return spot
