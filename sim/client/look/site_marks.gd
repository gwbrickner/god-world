extends Node3D
## What one sees of a building before anybody has worked on it: bare earth, pegs with a string
## around it, and the first posts, which lie there ready once the goods have come. For a footprint
## of any size, from the pieces in models/site_marks.glb.
##   var marks := SiteMarks.new(models, Vector2(project["w"], project["d"]), id, height_at)
##   shape.add_child(marks)
##   marks.show_ready(0.4)     # so much of the wood has come and isn't built in yet
##   marks.show_string(false)  # once the walls stand

const ModelSet := preload("res://client/look/model_set.gd")

const MODEL := "site_marks"
## The string goes around it this far out, and longer sides have a peg in between.
const OUT := 0.32
const LONGEST := 3.4
const STRING_HIGH := 0.31
## How far it hangs through, for each metre between two pegs.
const SLACK := 0.018
## How long string.glb is, and how much of a line goes past each piece's end, so there's no gap.
const PIECE := 0.51
const PIECES := 4
## Posts lie in a row from the front to the back.
const POSTS := 3
const POST_LONG := 2.5
const POST_APART := 0.42
const SEEN_UP_TO := 70.0

var _models: ModelSet
var _size: Vector2
var _height_at: Callable
var _luck := RandomNumberGenerator.new()
var _string := Node3D.new()
var _posts: Array[Node3D] = []
var _meshes := {}


## `height_at` says how high the ground is over the middle of the site, for a spot from there. Leave
## it out where it's level.
func _init(models: ModelSet, size: Vector2, key: String, height_at := Callable()) -> void:
	_models = models
	_size = size
	_height_at = height_at
	_luck.seed = hash(key)
	name = "SiteMarks"


func _ready() -> void:
	var earth := _piece(self, "earth", Vector2.ZERO)
	earth.scale = Vector3(_size.x / 2.0 + 0.15, 1.0, _size.y / 2.0 + 0.15)
	add_child(_string)
	var pegs := pegs_around(_size)
	for i in pegs.size():
		var peg := _piece(_string, "peg", pegs[i])
		# Hammered in by hand.
		peg.rotation_degrees = Vector3(
			_luck.randf_range(-5.0, 5.0), _luck.randf_range(0.0, 90.0), _luck.randf_range(-5.0, 5.0)
		)
		_tie(pegs[i], pegs[(i + 1) % pegs.size()])
	var begun := _piece(_string, "begun", Vector2(_size.x / 2.0 - 0.45, _size.y / 2.0 - 0.35))
	begun.rotation.y = _luck.randf_range(-0.6, 0.6)
	# A small site has short posts.
	var long := minf(1.0, (_size.x - 0.2) / POST_LONG)
	for i in POSTS:
		var row := (i - (POSTS - 1) / 2.0) * minf(POST_APART, _size.y / (POSTS + 1.0))
		var post := _piece(self, "post", Vector2(_luck.randf_range(-0.08, 0.08) * long, row))
		post.rotation.y = _luck.randf_range(-0.07, 0.07) + (PI if i % 2 else 0.0)
		post.scale = Vector3(long, 1.0, 1.0)
		_posts.append(post)
	show_ready(0.0)


## How much of what it takes lies there and isn't built in yet, from 0 to 1.
func show_ready(share: float) -> void:
	for i in _posts.size():
		_posts[i].visible = share > i / float(POSTS)


## The pegs and the string, which nobody needs any more once the walls stand.
func show_string(is_shown: bool) -> void:
	_string.visible = is_shown


## Where the pegs of a site stand, all the way around, seen from its middle.
static func pegs_around(size: Vector2) -> PackedVector2Array:
	var half := size / 2.0 + Vector2.ONE * OUT
	var corners := [
		Vector2(-half.x, half.y), Vector2(half.x, half.y), Vector2(half.x, -half.y), -half
	]
	var pegs := PackedVector2Array()
	for i in 4:
		var from: Vector2 = corners[i]
		var to: Vector2 = corners[(i + 1) % 4]
		var parts := ceili(from.distance_to(to) / LONGEST)
		for part in parts:
			pegs.append(from.lerp(to, part / float(parts)))
	return pegs


func _on_ground(spot: Vector2) -> Vector3:
	var high: float = _height_at.call(spot) if _height_at.is_valid() else 0.0
	return Vector3(spot.x, high, spot.y)


func _piece(parent: Node3D, part: String, spot: Vector2) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = _mesh(MODEL, part + "_lod0")
	piece.position = _on_ground(spot)
	if part != "earth":
		piece.visibility_range_end = SEEN_UP_TO
	parent.add_child(piece)
	return piece


## The string from one peg to the next hangs through a little.
func _tie(from: Vector2, to: Vector2) -> void:
	var up := Vector3.UP * STRING_HIGH
	var a := _on_ground(from) + up
	var b := _on_ground(to) + up
	var hangs := a.distance_to(b) * SLACK
	var last := a
	for i in PIECES:
		var share := (i + 1.0) / PIECES
		var next := a.lerp(b, share) + Vector3.DOWN * hangs * 4.0 * share * (1.0 - share)
		var piece := MeshInstance3D.new()
		piece.mesh = _mesh("string", "")
		piece.visibility_range_end = SEEN_UP_TO
		_string.add_child(piece)
		var along := (next - last).normalized()
		var side := along.cross(Vector3.UP).normalized()
		piece.basis = Basis(along * last.distance_to(next) / PIECE * 1.03, side.cross(along), side)
		piece.position = (last + next) / 2.0
		last = next


## Every peg has the same one.
func _mesh(model: String, part: String) -> Mesh:
	if model + part not in _meshes:
		_meshes[model + part] = _models.shared_mesh(model, "", part)
	return _meshes[model + part]
