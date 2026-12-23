extends RefCounted
## How people stand with each other, on top of what they're doing and for as long as it's so:
## friends look at each other now and then, a couple blushes, rivals fold their arms, somebody who
## grieves lowers their head, and whoever comforts them lays a hand on their arm. stances.json says
## how, and StanceLayer lays it over the movement.
##
## In stances.json angles are forward, sideways and tilted, in degrees, and go on top of the
## movement's own. `to` tilts the head towards the other one. For the share `looks` of about `every`
## seconds they look at each other, `gaze` of the way, and then `then` counts. `in_turn` ones look
## when the other doesn't, and `away` turns the head the other way until then. `slow` takes longer.
## `apart` and `turn` are for places(): how far from each other, and how far each turns from the
## other one's face, so 90 is side by side. `grown` ones are only for adults and elders with each
## other: never by or with a child.

const People := preload("res://client/look/people.gd")
const Moves := preload("res://client/look/moves.gd")
const Gestures := preload("res://client/look/gestures.gd")
const StanceLayer := preload("res://client/look/stance_layer.gd")
const Poser := preload("res://client/look/poser.gd")

const FILE := "res://client/look/stances.json"
## Whether a smile gets a mouth. The art bible has none, so it's off until Graeson says yes.
static var has_mouths := false

var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))

var _moves: Moves
var _gestures: Gestures
var _unknown := {}


func _init(moves: Moves, gestures: Gestures) -> void:
	_moves = moves
	_gestures = gestures


## Somebody stands like this from now on, with or without `other`. "" lets go of it. It may be
## called as often as you like: only a change does something.
func hold(model: Node3D, word: String, other: Node3D = null) -> void:
	if word != "" and not data.has(word):
		if not _unknown.has(word):
			_unknown[word] = true
			push_warning("There's no stance for '%s'" % word)
		word = ""
	if word != "" and data[word].get("grown", false):
		if not Gestures.is_grown(model) or (other != null and not Gestures.is_grown(other)):
			word = ""
	var layer := layer_of(model)
	if layer == null:
		if word == "":
			return
		layer = StanceLayer.new()
		layer.name = StanceLayer.NAME
		layer.model = model
		layer.stances = self
		var bones := People.skeleton(model)
		bones.add_child(layer)
		# Before gestures, which cover it, and before the feet.
		bones.move_child(layer, 0)
	layer.hold(word, data.get(word, {}), other)


static func layer_of(model: Node3D) -> StanceLayer:
	return People.skeleton(model).get_node_or_null(StanceLayer.NAME) as StanceLayer


## How far from each other two people stand, in metres from middle to middle. The bigger one needs
## more of it.
func apart(word: String, one: Node3D, other: Node3D) -> float:
	var sizes := [_tall(one), _tall(other)]
	return float(data[word].get("apart", 0.8)) * (sizes.max() * 0.75 + sizes.min() * 0.25)


## Where two people should stand for it, and which way they face: [[place, turn], [place, turn]],
## with the turn in degrees, as near as can be to where they are and to where they look.
func places(word: String, one: Node3D, other: Node3D) -> Array:
	var way := other.position - one.position
	way.y = 0.0
	way = way.normalized() if way.length() > 0.01 else Vector3.BACK
	var middle := (one.position + other.position) * 0.5
	var half := apart(word, one, other) * 0.5
	var turn := rad_to_deg(atan2(way.x, way.z))
	var open: float = data[word].get("turn", 0.0)
	# Both open to the side that they already look at more.
	if (one.basis.z + other.basis.z).dot(Vector3.UP.cross(way)) < 0.0:
		open = -open
	return [[middle - way * half, turn + open], [middle + way * half, turn + 180.0 - open]]


## What somebody's body can do of it while they do something: StanceLayer asks when that changes.
func leaves(model: Node3D, doing: String) -> Dictionary:
	var move: Dictionary = _moves.data.get(doing.get_slice("@", 0), {})
	var lies: bool = move.has("lies")
	var works: bool = move.get("with", "none") not in ["none", "load"]
	var word := doing.get_slice("@", 0)
	var hands := {"left": false, "right": false}
	if not lies and not works and word in ["stand", "talk", "think", "mourn", "sit"]:
		var full := _gestures.holds(model)
		hands = {"left": full not in ["left", "both"], "right": full not in ["right", "both"]}
	return {
		# Whoever mourns bows already.
		"body": not lies and word not in ["run", "mourn"],
		"eyes": not lies and not move.get("eyes_shut", false) and word != "run",
		"hands": hands,
		"stands": move.get("stands", true),
	}


func _tall(model: Node3D) -> float:
	return Poser.size_of(People.skeleton(model)) * model.scale.y
