extends RefCounted
## Butterflies, bees, fireflies and fish that jump. They're only there to look alive, and mean
## nothing. Each kind is one mesh, one material and one draw, however many there are, and the
## graphics card moves them.
##   var life := SmallLife.new(models, palette)
##   add_child(life.butterflies([over_some_flowers, over_others]))
##   var out := SmallLife.who("summer", 720, "clear")   # and then, every frame:
##   life.show(out, delta)

## Never more than two kinds at once: what's out, by season, hour and weather. The hours are in
## minutes of the day.
const Palette := preload("res://client/look/palette.gd")
const Paints := preload("res://client/look/paints.gd")
const ModelSet := preload("res://client/look/model_set.gd")

const BEE_DAY := Vector2(480, 690)
const DAY := Vector2(690, 1110)
const FISH_DAWN := Vector2(300, 480)
const FISH_EVENING := Vector2(1110, 1185)
const EVENING := Vector2(1185, 1440)
const EARLY := 60.0
const BIRD_DAY := Vector2(345, 1170)
const KINDS: Array[String] = ["butterflies", "bees", "birds", "fish", "fireflies"]
## How long they take to come and to go, in seconds. In fast time the day flies past, and they
## stay away.
const COMES := 4.0
## Places in the palette for wings.
const WINGS: Array[String] = ["snow", "roof-straw", "sky", "orange"]
## How far a butterfly wanders from its place, how high above it it settles, and from how far away
## they're still drawn.
const ROAM := 1.3
const PERCH := 0.34
const SEEN := 26.0
const FIREFLIES_SEEN := 48.0
## The same for bees, which stay closer to their flowers.
const BEE_ROAM := 0.75
const BEE_PERCH := 0.30
const BEES_SEEN := 16.0
## How far around its place a fish jumps, and how far over the water its rings lie.
const FISH_ROAM := 3.5
const FISH_SEEN := 60.0
const RINGS_LIFT := 0.02
## Fireflies for each place.
const LIGHTS := 6
const SPREAD := 2.6

var shares := {"butterflies": 0.0, "bees": 0.0, "birds": 0.0, "fish": 0.0, "fireflies": 0.0}

var _models: ModelSet
var _palette: Palette
var _glow: ShaderMaterial
var _splash: ShaderMaterial
var _shown := {"butterflies": [], "bees": [], "fish": [], "fireflies": []}


func _init(models: ModelSet, palette: Palette) -> void:
	_models = models
	_palette = palette


## Which kinds are out: 1 or 0 for each. `weather` is the game's word, and `is_fast` when time
## runs faster than normal.
static func who(season: String, minute: float, weather: String, is_fast := false) -> Dictionary:
	var out := {"butterflies": 0.0, "bees": 0.0, "birds": 0.0, "fish": 0.0, "fireflies": 0.0}
	if is_fast or weather not in ["clear", "cloudy", "fog"]:
		return out
	var is_warm := season in ["spring", "summer"]
	out["birds"] = float(minute > BIRD_DAY.x and minute < BIRD_DAY.y)
	# Bees in the morning, and butterflies from late morning on.
	out["bees"] = float(is_warm and minute > BEE_DAY.x and minute <= BEE_DAY.y)
	out["butterflies"] = float(is_warm and minute > DAY.x and minute < DAY.y)
	# Fish jump when nothing else is out over the flowers.
	var is_early := minute > FISH_DAWN.x and minute <= FISH_DAWN.y
	var is_late := minute > FISH_EVENING.x and minute <= FISH_EVENING.y
	out["fish"] = float(season != "winter" and (is_early or is_late))
	out["fireflies"] = float(season == "summer" and (minute > EVENING.x or minute < EARLY))
	return out


## Goes on toward what `who` said, slowly enough that nothing pops.
func show(out: Dictionary, delta: float) -> void:
	for kind: String in KINDS:
		shares[kind] = move_toward(shares[kind], out[kind], delta / COMES)
	for kind: String in _shown:
		for node: MultiMeshInstance3D in _shown[kind]:
			if is_instance_valid(node):
				node.visible = shares[kind] > 0.0
				node.set_instance_shader_parameter("here", smoothstep(0.0, 1.0, shares[kind]))


## One butterfly around each of these places, which are on the ground among flowers. Three or
## four of them are enough for a drift of flowers.
func butterflies(places: Array[Vector3], start := 1) -> MultiMeshInstance3D:
	var many := _many(_models.shared_mesh("butterfly", "butterfly"), places.size())
	var random := RandomNumberGenerator.new()
	random.seed = start
	for i in places.size():
		var size := random.randf_range(0.85, 1.2)
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), places[i]))
		var wings := _column(WINGS[(i + start) % WINGS.size()])
		many.set_instance_custom_data(i, Color(wings, random.randf(), ROAM / size, PERCH / size))
	var node := _node(many, "butterflies", SEEN)
	node.custom_aabb = _around(places, Vector3(ROAM + 0.4, 1.6, ROAM + 0.4))
	node.set_instance_shader_parameter("catches_snow", 0.0)
	return node


## One bee around each of these places, which are on the ground among flowers.
func bees(places: Array[Vector3], start := 1) -> MultiMeshInstance3D:
	var many := _many(_models.shared_mesh("bee", "bee"), places.size())
	var random := RandomNumberGenerator.new()
	random.seed = start
	for i in places.size():
		var size := random.randf_range(0.9, 1.15)
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), places[i]))
		var numbers := Color(0.0, random.randf(), BEE_ROAM / size, BEE_PERCH / size)
		many.set_instance_custom_data(i, numbers)
	var node := _node(many, "bees", BEES_SEEN)
	node.custom_aabb = _around(places, Vector3(BEE_ROAM + 0.3, 1.2, BEE_ROAM + 0.3))
	node.set_instance_shader_parameter("catches_snow", 0.0)
	return node


## A fish that jumps now and then around each of these places, which are on the surface of the
## sea, at least FISH_ROAM from the shore. Its rings are the node's child.
func fish(places: Array[Vector3], start := 1) -> MultiMeshInstance3D:
	if _splash == null:
		_splash = ShaderMaterial.new()
		_splash.shader = load("res://client/look/shaders/splash.gdshader")
		_splash.set_shader_parameter("foam", _palette.color("snow"))
		_splash.render_priority = 1  # over the sea, which is see-through too
	var square := PlaneMesh.new()
	square.size = Vector2.ONE
	var many := _many(_models.shared_mesh("fish_jumping", "fish"), places.size())
	var rings := _many(square, places.size())
	var random := RandomNumberGenerator.new()
	random.seed = start
	for i in places.size():
		var numbers := Color(0.0, random.randf(), FISH_ROAM, 0.0)
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, places[i]))
		many.set_instance_custom_data(i, numbers)
		var over := places[i] + Vector3.UP * RINGS_LIFT
		rings.set_instance_transform(i, Transform3D(Basis.IDENTITY, over))
		rings.set_instance_custom_data(i, numbers)
	var node := _node(many, "fish", FISH_SEEN)
	node.custom_aabb = _around(places, Vector3(FISH_ROAM + 1.0, 1.0, FISH_ROAM + 1.0))
	node.set_instance_shader_parameter("catches_snow", 0.0)
	var under := _node(rings, "fish", FISH_SEEN)
	under.material_override = _splash
	under.custom_aabb = _around(places, Vector3(FISH_ROAM + 2.0, 0.3, FISH_ROAM + 2.0))
	node.add_child(under)
	return node


## A few fireflies around each of these places on the ground: the edge of a wood, high grass.
func fireflies(places: Array[Vector3], start := 1) -> MultiMeshInstance3D:
	if _glow == null:
		_glow = ShaderMaterial.new()
		_glow.shader = load("res://client/look/shaders/firefly.gdshader")
		var glow := _palette.color("lamplight").lerp(_palette.color("near_hills"), 0.25)
		_glow.set_shader_parameter("glow_color", glow)
	var square := QuadMesh.new()
	square.size = Vector2.ONE * 2.0
	var many := _many(square, places.size() * LIGHTS)
	var random := RandomNumberGenerator.new()
	random.seed = start
	for i in many.instance_count:
		var way := random.randf() * TAU
		var far := sqrt(random.randf()) * SPREAD
		var at := places[i / LIGHTS] + Vector3(cos(way) * far, 0.0, sin(way) * far)
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
	var node := _node(many, "fireflies", FIREFLIES_SEEN)
	node.material_override = _glow
	node.custom_aabb = _around(places, Vector3(SPREAD + 1.4, 1.4, SPREAD + 1.4))
	return node


func _column(paint: String) -> int:
	var name := paint.get_slice("-", 0)
	var suffix := paint.trim_prefix(name)
	return _palette.order.find(name) * Paints.SUFFIXES.size() + Paints.SUFFIXES.find(suffix)


func _many(mesh: Mesh, count: int) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	return many


func _node(many: MultiMesh, kind: String, seen: float) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("here", 0.0)
	node.visible = false
	node.visibility_range_end = seen
	node.visibility_range_end_margin = seen * 0.2
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_shown[kind].append(node)
	return node


## The room that all of them take: they move in the shader, and the engine can't know it.
func _around(places: Array[Vector3], more: Vector3) -> AABB:
	var box := AABB(places[0], Vector3.ZERO)
	for place in places:
		box = box.expand(place)
	box.position -= Vector3(more.x, 0.3, more.z)
	box.size += Vector3(more.x * 2.0, more.y + 0.3, more.z * 2.0)
	return box
