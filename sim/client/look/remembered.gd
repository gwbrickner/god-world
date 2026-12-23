extends Node3D
## The stars that remember: everybody who died has a small group of stars, in the shape of what
## they did all their life. A couple's stars are next to each other. Whoever points at a group sees
## the lines between its stars, and it's brightest on the day that they died.
##   var stars := Remembered.new(palette)
##   add_child(stars)
##   stars.show_dead([{"id": "hanne", "trade": "farmer", "partner": "jory"}])   # the oldest first
##   stars.set_night(1.0)                                # the look's `stars`: 0 by day or in clouds
##   var id := stars.at(camera, mouse)                   # "" for nobody
##   stars.point_at(id)
## For somebody whose light is still on its way (farewell.gd): `stars.expect(id)` before
## `show_dead`, and `stars.welcome(id)` when it's there.

const Palette := preload("res://client/look/palette.gd")

const SHADER := "res://client/look/shaders/remembered.gdshader"
## How far a group reaches from its middle, and how far apart two of them are, in degrees.
const REACH := 3.4
const APART := 9.5
const BESIDE := 8.0
## Not behind the hills, and not where nobody looks.
const LOWEST := 16.0
const HIGHEST := 58.0
## So many find room. After that the oldest ones go out.
const MOST := 90
const TRIES := 60
## In degrees.
const STAR := 1.35
const LINE := 0.10
## How bright: any night, their day, and while somebody points at it.
const ALWAYS := 0.72
const THEIR_DAY := 1.55
const POINTED_AT := 1.7
const LINES := 0.36
## How new stars light up: how bright they get, and for how long.
const WELCOME := 2.6
const WELCOME_SECONDS := 5.0
const LINES_ON_THEIR_DAY := 0.17

## Each is its stars, from -1 to 1 with y up, and which of them are joined.
const SHAPES := {
	"house":
	[
		[[-0.7, -0.8], [0.7, -0.8], [0.7, 0.1], [0.0, 0.9], [-0.7, 0.1]],
		[[0, 1], [1, 2], [2, 3], [3, 4], [4, 0], [2, 4]]
	],
	"axe":
	[
		[[-0.6, -1.0], [0.15, 0.35], [0.4, 0.85], [0.95, 0.15], [0.75, -0.25]],
		[[0, 1], [1, 2], [2, 3], [3, 4], [4, 1]]
	],
	"wheat":
	[
		[
			[0.0, -1.0],
			[0.0, -0.3],
			[0.0, 0.25],
			[0.0, 0.95],
			[-0.5, 0.05],
			[0.5, 0.05],
			[-0.45, 0.6],
			[0.45, 0.6]
		],
		[[0, 1], [1, 2], [2, 3], [1, 4], [1, 5], [2, 6], [2, 7]]
	],
	"fish":
	[
		[[-1.0, 0.0], [-0.25, 0.5], [0.45, 0.0], [-0.25, -0.5], [1.0, 0.5], [1.0, -0.5]],
		[[0, 1], [1, 2], [2, 3], [3, 0], [2, 4], [4, 5], [5, 2]]
	],
	"hammer":
	[
		[[0.0, -1.0], [0.0, 0.45], [-0.7, 0.45], [-0.7, 0.9], [0.7, 0.9], [0.7, 0.45]],
		[[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 1]]
	],
	"key":
	[
		[
			[-0.9, 0.0],
			[-0.45, 0.45],
			[0.0, 0.0],
			[-0.45, -0.45],
			[0.55, 0.0],
			[0.95, 0.0],
			[0.95, -0.5],
			[0.55, -0.45]
		],
		[[0, 1], [1, 2], [2, 3], [3, 0], [2, 4], [4, 5], [5, 6], [4, 7]]
	],
	"flower":
	[
		[[0.0, -1.0], [0.0, 0.0], [-0.65, 0.3], [-0.3, 0.95], [0.3, 0.95], [0.65, 0.3]],
		[[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 1]]
	],
	"book":
	[
		[[0.0, -0.6], [0.0, 0.45], [-0.95, 0.7], [-0.95, -0.4], [0.95, 0.7], [0.95, -0.4]],
		[[0, 1], [1, 2], [2, 3], [3, 0], [1, 4], [4, 5], [5, 0]]
	],
	"basket":
	[
		[[-0.9, 0.05], [-0.55, -0.8], [0.55, -0.8], [0.9, 0.05], [0.0, 0.95]],
		[[0, 1], [1, 2], [2, 3], [3, 0], [0, 4], [4, 3]]
	],
	"cup":
	[
		[[-0.7, 0.75], [-0.45, -0.75], [0.35, -0.75], [0.6, 0.75], [1.0, 0.3], [0.8, -0.25]],
		[[0, 1], [1, 2], [2, 3], [3, 0], [3, 4], [4, 5], [5, 2]]
	],
	"heart":
	[
		[[0.0, -0.95], [-0.9, 0.2], [-0.5, 0.85], [0.0, 0.4], [0.5, 0.85], [0.9, 0.2]],
		[[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 0]]
	],
	"bird":
	[
		[[-1.0, 0.55], [-0.3, 0.2], [0.05, -0.25], [0.45, 0.3], [1.0, 0.75], [0.15, -0.85]],
		[[0, 1], [1, 2], [2, 3], [3, 4], [2, 5]]
	],
	"boat":
	[
		[[-0.95, -0.35], [-0.5, -0.85], [0.5, -0.85], [0.95, -0.35], [0.0, -0.35], [0.0, 0.95]],
		[[0, 1], [1, 2], [2, 3], [3, 4], [4, 0], [4, 5], [5, 3]]
	],
	"kite":
	[
		[[0.35, 0.95], [-0.25, 0.45], [0.05, -0.2], [0.75, 0.25], [-0.3, -0.6], [-0.1, -1.0]],
		[[0, 1], [1, 2], [2, 3], [3, 0], [2, 4], [4, 5]]
	],
}
## What stays of a trade. Everybody else has one of the others: a child a kite.
const TRADES := {
	"builder": "house",
	"woodcutter": "axe",
	"farmer": "wheat",
	"fisher": "fish",
	"stonecutter": "hammer",
	"toolmaker": "key",
	"healer": "flower",
	"scholar": "book",
	"gatherer": "basket",
	"baker": "cup",
}
const OTHERS: Array[String] = ["heart", "bird", "boat"]
const CHILD := "kite"
const GROWN := 16

## Where each group's middle is: id -> direction.
var ways: Dictionary[String, Vector3] = {}

var _dead: Array = []
var _pointed_at := ""
var _first: Dictionary[String, Vector2i] = {}  # id -> its first star and its first line
var _stars := MultiMeshInstance3D.new()
var _lines := MultiMeshInstance3D.new()
var _paint := ShaderMaterial.new()
var _expected: Dictionary[String, float] = {}  # id -> seconds since its light came, or -1
var _figures := []  # [stars, lines] as they were put up: a MultiMesh can't be read without a screen


func _init(palette: Palette) -> void:
	_paint.shader = load(SHADER)
	_paint.set_shader_parameter("star_color", palette.color("lamplight-light"))
	for many: MultiMeshInstance3D in [_stars, _lines]:
		many.multimesh = MultiMesh.new()
		many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		many.multimesh.use_custom_data = true
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		many.multimesh.mesh = quad
		many.material_override = _paint
		many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# It's all round the camera, wherever that is.
		many.custom_aabb = AABB(-Vector3.ONE * 1e5, Vector3.ONE * 2e5)
		add_child(many)
	set_night(0.0)
	set_process(false)


func _process(delta: float) -> void:
	for id: String in _expected.keys():
		if _expected[id] >= 0.0:
			_expected[id] += delta
			if _expected[id] >= WELCOME_SECONDS:
				_expected.erase(id)
	_shine()
	set_process(_expected.values().any(func(since: float) -> bool: return since >= 0.0))


## Their stars stay dark until `welcome`.
func expect(id: String) -> void:
	_expected[id] = -1.0
	_shine()


## Their light has come: their stars flare up, with the lines between them, and calm down.
func welcome(id: String) -> void:
	_expected[id] = 0.0
	set_process(true)


## Everybody who died, the oldest death first. Each has an `id`, and may have a `partner`, a
## `trade`, an `age` and `is_their_day`. The same people always get the same places.
func show_dead(dead: Array) -> void:
	_dead = dead.slice(-MOST)
	var gone := ways.keys().filter(
		func(id: String) -> bool:
			return not _dead.any(func(one: Dictionary) -> bool: return one["id"] == id)
	)
	for id: String in gone:
		ways.erase(id)
	for one: Dictionary in _dead:
		if one["id"] not in ways:
			ways[one["id"]] = _free_way(one)
	_put_up()


func set_night(share: float) -> void:
	visible = share > 0.01
	_paint.set_shader_parameter("night", share)


## Whose stars are there on the screen, or "".
func at(camera: Camera3D, on_screen: Vector2) -> String:
	if not visible:
		return ""
	var way := camera.project_ray_normal(on_screen)
	var best := ""
	var nearest := deg_to_rad(REACH * 1.15)
	for id in ways:
		var off := way.angle_to(ways[id])
		if off < nearest:
			nearest = off
			best = id
	return best


## Its lines show and it shines. "" for nobody.
func point_at(id: String) -> void:
	if id != _pointed_at:
		_pointed_at = id
		_shine()


## Where a name can stand on the screen: under the group. Only for one that the camera sees.
func under(camera: Camera3D, id: String) -> Vector2:
	var low := ways[id].slerp(
		Vector3.DOWN, deg_to_rad(REACH * 1.3) / ways[id].angle_to(Vector3.DOWN)
	)
	return camera.unproject_position(camera.global_position + low * 100.0)


static func shape_of(one: Dictionary) -> String:
	if int(one.get("age", GROWN)) < GROWN:
		return CHILD
	return TRADES.get(one.get("trade", ""), OTHERS[absi(hash(one["id"])) % OTHERS.size()])


## Next to their partner, or else anywhere that's far enough from everybody. The first tries are
## as good as any, so it depends on the name alone while there's room.
func _free_way(one: Dictionary) -> Vector3:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(one["id"])
	var partner: String = one.get("partner", "")
	if ways.has(partner):
		var start := luck.randf() * TAU
		for i in 12:
			var turn := start + TAU * i / 12.0
			var beside := _beside(ways[partner], Vector2(cos(turn), sin(turn)) * BESIDE)
			if _room_at(beside) >= BESIDE - 0.1 and _is_seen(beside):
				return beside
	var best := Vector3.UP
	var most := -1.0
	for i in TRIES:
		var high := asin(lerpf(sin(deg_to_rad(LOWEST)), sin(deg_to_rad(HIGHEST)), luck.randf()))
		var way := Vector3(0.0, sin(high), -cos(high)).rotated(Vector3.UP, luck.randf() * TAU)
		var room := _room_at(way)
		if room > APART:
			return way
		if room > most:
			most = room
			best = way
	return best


## How far away the nearest other group is, in degrees.
func _room_at(way: Vector3) -> float:
	var nearest := 180.0
	for other: Vector3 in ways.values():
		nearest = minf(nearest, rad_to_deg(way.angle_to(other)))
	return nearest


static func _is_seen(way: Vector3) -> bool:
	var high := rad_to_deg(asin(way.y))
	return high > LOWEST and high < HIGHEST


## So many degrees to the right and up, seen from the ground.
static func _beside(way: Vector3, degrees: Vector2) -> Vector3:
	var right := way.cross(Vector3.UP).normalized()
	var up := right.cross(way)
	var off := Vector2(deg_to_rad(degrees.x), deg_to_rad(degrees.y))
	return (way + right * tan(off.x) + up * tan(off.y)).normalized()


func _put_up() -> void:
	var stars: Array[Transform3D] = []
	var lines: Array[Transform3D] = []
	_first.clear()
	for one: Dictionary in _dead:
		var id: String = one["id"]
		_first[id] = Vector2i(stars.size(), lines.size())
		var shape: Array = SHAPES[shape_of(one)]
		var luck := RandomNumberGenerator.new()
		luck.seed = hash(id) + 1
		# Nobody's axe is quite like another one's.
		var lean := deg_to_rad(luck.randf_range(-14.0, 14.0))
		var spots: Array[Vector3] = []
		for point: Array in shape[0]:
			var off := Vector2(point[0], point[1]) * REACH
			off += Vector2(luck.randf_range(-1.0, 1.0), luck.randf_range(-1.0, 1.0)) * REACH * 0.07
			spots.append(_beside(ways[id], off.rotated(lean)))
			stars.append(_facing(spots[-1], Vector3.UP, STAR * luck.randf_range(0.78, 1.15)))
		for join: Array in shape[1]:
			lines.append(_between(spots[join[0]], spots[join[1]]))
	_fill(_stars.multimesh, stars)
	_fill(_lines.multimesh, lines)
	_figures = [stars, lines]
	_shine()


static func _fill(many: MultiMesh, all: Array[Transform3D]) -> void:
	many.instance_count = all.size()
	for i in all.size():
		many.set_instance_transform(i, all[i])


static func _facing(way: Vector3, up: Vector3, wide: float) -> Transform3D:
	var right := way.cross(up).normalized()
	var size := deg_to_rad(wide)
	return Transform3D(Basis(right * size, right.cross(way) * size, -way * size), way)


## It ends a little before both stars.
static func _between(a: Vector3, b: Vector3) -> Transform3D:
	var middle := (a + b).normalized()
	var along := b - a
	var long := maxf(along.length() - deg_to_rad(STAR * 0.75), 0.001)
	var across := middle.cross(along).normalized() * deg_to_rad(LINE)
	return Transform3D(Basis(along.normalized() * long, across, -middle * 0.01), middle)


## How bright somebody's stars are right now.
func brightness(id: String) -> float:
	for one: Dictionary in _dead:
		if one["id"] == id:
			return _glow(one).x
	return 0.0


## How bright their stars are, and the lines between them.
func _glow(one: Dictionary) -> Vector2:
	var id: String = one["id"]
	var glow := Vector2(ALWAYS, 0.0)
	if one.get("is_their_day", false):
		glow = Vector2(THEIR_DAY, LINES_ON_THEIR_DAY)
	if id == _pointed_at:
		glow = Vector2(POINTED_AT, LINES)
	if id in _expected:
		var since := _expected[id]
		var flares := smoothstep(0.0, 0.5, since)
		var new := Vector2(WELCOME * flares, LINES * smoothstep(0.2, 1.4, since))
		glow = new.lerp(glow, smoothstep(0.8, WELCOME_SECONDS, since))
	return glow


func _shine() -> void:
	for one: Dictionary in _dead:
		var id: String = one["id"]
		var glow := _glow(one)
		var shape: Array = SHAPES[shape_of(one)]
		for i in shape[0].size():
			var twinkle := fposmod(hash(id) * 0.001 + i * 0.37, 1.0)
			_stars.multimesh.set_instance_custom_data(
				_first[id].x + i, Color(glow.x, twinkle, 0.0, 0.0)
			)
		for i in shape[1].size():
			_lines.multimesh.set_instance_custom_data(
				_first[id].y + i, Color(glow.y, 0.0, 1.0, 0.0)
			)
