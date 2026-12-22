extends Node3D
## Somebody dreams what the god sent them: over their roof hangs a small cloud with a moon on it,
## a few stars go round it, and a little light falls on the roof. For the night.
##   var dream := Dream.new(models, palette)
##   house.add_child(dream)
##   dream.position.y = top_of_the_roof
##   dream.end()          # they wake up: it gets smaller and takes itself away

const Palette := preload("res://client/look/palette.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Ray := preload("res://client/look/ray.gd")

const OVER := 0.9
const SIZE := 1.35
const STARS := 5
const ROUND := 1.5
const SECONDS_ROUND := 34.0
const BREATH := 7.0
const COMES := 3.0
const SEEN := 70.0
const LIGHT := 0.55
## How far down the light reaches, past the ridge of the roof.
const DOWN := 1.6

var _palette: Palette
var _all := Node3D.new()
var _stars: Array[Node3D] = []
var _ray: Ray
var _time := 0.0
var _here := 0.0
var _goal := 1.0


func _init(models: ModelSet, palette: Palette) -> void:
	_palette = palette
	add_child(_all)
	var cloud := models.place(_all, "dream_cloud", Vector3.ZERO, 0.0, SIZE)
	# The night shines on the cloud as it does on people, so it isn't lost in the dark.
	for part: MeshInstance3D in ModelSet.meshes(cloud):
		if part.name.begins_with("body"):
			part.set_instance_shader_parameter("person", 1.0)
	for i in STARS:
		var big := 1.3 + 0.9 * fposmod(i * 0.62, 1.0)
		_stars.append(models.place(_all, "dream_star", Vector3.ZERO, 0.0, big))
		for part: MeshInstance3D in ModelSet.meshes(_stars[i]):
			part.visibility_range_end = SEEN
	for part: MeshInstance3D in ModelSet.meshes(_all):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.set_instance_shader_parameter("catches_snow", 0.0)
	_ray = Ray.new(_palette, 2.2, OVER + DOWN)
	_ray.position.y = -DOWN
	add_child(_ray)
	_show()


func _process(delta: float) -> void:
	_time += delta
	_here = move_toward(_here, _goal, delta / COMES)
	_show()
	if _here == 0.0 and _goal == 0.0:
		queue_free()


## They wake up.
func end() -> void:
	_goal = 0.0


## Holds one moment, for a picture.
func stop_at(seconds: float) -> void:
	set_process(false)
	_time = seconds
	_here = clampf(seconds / COMES, 0.0, 1.0)
	_show()


func _show() -> void:
	var big := smoothstep(0.0, 1.0, _here)
	_all.visible = big > 0.0
	_all.scale = Vector3.ONE * maxf(big, 0.001)
	_all.position.y = OVER + 0.06 * sin(_time / BREATH * TAU)
	_all.rotation.y = 0.35 * sin(_time * 0.09)
	for i in STARS:
		var way := TAU * (float(i) / STARS + _time / SECONDS_ROUND)
		var high := 0.45 + 0.30 * sin(i * 2.1) + 0.05 * sin(_time * 0.7 + i)
		_stars[i].position = Vector3(cos(way) * ROUND, high, sin(way) * ROUND * 0.7)
		_stars[i].rotation = Vector3(0.0, -way + 1.0, 0.25 * sin(_time * 0.5 + i))
	_ray.strong = big * LIGHT
