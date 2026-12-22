extends RefCounted
## The sea around the island: waves, foam, glitter, and rings around posts. It finds the shore by
## itself, from what's behind it in the picture, so nothing has to be told where the shore is.
##   sea_mesh.material_override = water.sea()
##   add_child(water.rings([foot_of_a_post], [0.12]))
##   water.show_look(mood_now, to_sun)     # when the season, the hour or the weather changes

const Palette := preload("res://client/look/palette.gd")

const RING := 1.5
const LIFTS := 0.02
const SEEN := 40.0
## The posts of places that stand in the sea, in the model's own metres, and how thick they are.
const POSTS := {
	"fishing_spot":
	[Vector2(-0.57, -0.35), Vector2(0.57, -0.35), Vector2(-0.57, -1.62), Vector2(0.57, -1.62)],
}
const POST := 0.085

var _palette: Palette
var _sea := ShaderMaterial.new()
var _ring := ShaderMaterial.new()


func _init(palette: Palette) -> void:
	_palette = palette
	_sea.shader = load("res://client/look/shaders/water.gdshader")
	_ring.shader = load("res://client/look/shaders/ring.gdshader")
	recolor()


func sea() -> ShaderMaterial:
	return _sea


## The season has changed.
func recolor() -> void:
	var deep := _palette.color("clothes_cool").lerp(_palette.color("sky"), 0.18)
	_sea.set_shader_parameter("deep", deep)
	_sea.set_shader_parameter("shallow", deep.lerp(_palette.color("sky"), 0.5))
	_sea.set_shader_parameter("foam", _palette.color("snow"))
	_sea.set_shader_parameter("glint", _palette.color("wall_lit").lerp(_palette.color("snow"), 0.5))
	_ring.set_shader_parameter("foam", _palette.color("snow"))


## The heights of the land as a picture, a point for each of `points` to a side, and how wide it
## is in metres. Then the foam follows the land's shape and not its triangles.
func follow(heights: Texture2D, points: int, wide: float) -> void:
	_sea.set_shader_parameter("height_map", heights)
	_sea.set_shader_parameter("height_points", points)
	_sea.set_shader_parameter("height_area", wide)


## `glitter` is 1 in the sun and 0 at night and under clouds.
func shine(to_sun: Vector3, glitter: float) -> void:
	_sea.set_shader_parameter("to_sun", to_sun)
	_sea.set_shader_parameter("glitter", glitter)


## The rings of a place that has posts in the sea. `level` is the height of the water.
func rings_of(kind: String, place: Transform3D, level: float) -> MultiMeshInstance3D:
	var places: Array[Vector3] = []
	var thick: Array[float] = []
	for post: Vector2 in POSTS.get(kind, []):
		var at := place * Vector3(post.x, 0.0, post.y)
		places.append(Vector3(at.x, level, at.z))
		thick.append(POST * place.basis.get_scale().x)
	return rings(places, thick) if places else null


## Rings around things that stand in the water, at the height of the water. `thick` is the radius
## of each.
func rings(places: Array[Vector3], thick: Array[float]) -> MultiMeshInstance3D:
	var square := PlaneMesh.new()
	square.size = Vector2.ONE
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = square
	many.instance_count = places.size()
	for i in places.size():
		var wide := RING + thick[i] * 2.0
		var at := places[i] + Vector3.UP * LIFTS
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(wide, 1.0, wide)), at))
		many.set_instance_custom_data(i, Color(fposmod(i * 0.618, 1.0), thick[i] * 2.0 / wide, 0.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = _ring
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SEEN
	# Over the sea, which is see-through too.
	_ring.render_priority = 1
	return node
