extends Node3D
## What grows by itself: grass, flowers, bushes, stones and single trees. Where they could grow
## comes from the world's id, once and for all. What people build or tread on only takes some of
## them away, and they come back when it's gone. So the same world looks the same everywhere.

## Single trees have grown, or made way for something.
signal trees_changed

## Everything has grown that would, after a change.
signal settled

const Carpet := preload("res://client/carpet.gd")
const Forest := preload("res://client/forest.gd")
const Hills := preload("res://client/hills.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const ViewModel := preload("res://client/view_model.gd")
const WildThings := preload("res://client/wild_things.gd")

## Drawn together in squares this wide, so that what's out of view costs nothing.
const SQUARE := 14.0
const FADES_AT := 70.0
## After a change, squares are looked at for so long in one frame, in milliseconds, and at least
## one of them. All of them at once would be seen.
const LOOKS_FOR := 3.0
## The map of where nothing grows, in cells to a side and metres for each.
const WIDE := 256
const CELL := 0.5

## How many of each there could be. Open land is calm, and the edges of the island are fuller.
const CLUMPS := 900
## The artist's bigger clumps, in groups of up to so many.
const BIG_CLUMPS := {"grass_02": 15000, "grass_03": 4500}
const BIG_CLUMP := 6
const DRIFTS := 110
const FLOWERS := 90
## Drifts of each kind of flower group, and how many groups are in one.
const FLOWER_DRIFTS := 27
const IN_A_DRIFT := Vector2i(9, 26)
const YARROW := 150
const PEBBLES := 130
const SHORE_CLUMPS := 220
const CLOVER := 90
const BUSHES := 46
const ROCKS := 30
const TREES := 34
## Trees keep to the outer part of the island, and this far from anything.
const TREES_FROM := 0.52
const TREE_ROOM := 3.2
const LEAVES_PER_TREE := 60
const BY_A_WALL := 260
const BY_A_FENCE := 150

## How green they stay in autumn. Otherwise grass would turn as red as the leaves.
const LATE := {"bush": 0.55, "grass": 0.7, "tall_grass": 0.45, "dune_grass": 0.45}
const TREE_FILES: Array[String] = ["tree", "tree_02", "tree_03"]
const FLOWER_KINDS: Array[String] = ["daisy", "poppy", "buttercup", "daisy"]
const ROOTS: Array[String] = ["roots", "roots_02"]
const ALWAYS := {
	"bush": 1.0,
	"rock": 1.0,
	"rock_02": 1.0,
	"pebbles": 1.0,
	"moss": 1.0,
	"moss_02": 1.0,
	"roots": 1.0,
	"roots_02": 1.0,
}
const ROCK_KINDS: Array[String] = ["rock", "rock_02"]
## The colours of the flowers in the palette.
const BLOOMS := {
	"daisy": "snow",
	"poppy": "clothes_warm",
	"buttercup": "lamplight",
	"daisies": "snow",
	"poppies": "clothes_warm",
	"buttercups": "lamplight",
	"cornflowers": "clothes_cool",
}
const FLOWER_GROUPS: Array[String] = ["daisies", "poppies", "buttercups", "cornflowers"]
const FLAT_THINGS: Array[String] = ["grass", "clover", "fallen_leaf", "dune_grass", "pebbles"]
## The same for what's so small and dense that it ends sooner.
const LOW_THINGS: Array[String] = ["grass_02", "grass_03", "moss", "moss_02", "leaf_drift"]
const LOW_FADES_AT := 52.0
## Nothing grows closer to a stream than this. The artist's reeds do.
const FROM_STREAM := 0.6
## Their simpler versions come this much sooner than the engine would take them: there are
## 18,000 of these, and most stand far away.
const LOW_DETAIL := 0.5
## Never closer to the water's level than this.
## The picture of the flower drifts, in pixels to a side.
const BLOOM_WIDE := 128
## Plants go along with the land in the shader, so far from where the engine has them.
const LAND_MOVES := 8.0
const ABOVE_SEA := 0.35
const SHORE_FROM := 0.65


## One plant that could grow somewhere.
class Plant:
	extends RefCounted
	var kind := ""
	var at := Vector2.ZERO
	var turn := 0.0
	var size := 1.0
	var room := 0.0  # how far from anything it has to be
	var is_by_a_tree := false  # one of the app's own


## Less than 1 on weaker graphics cards.
var thickness := 1.0
## The trees and bushes that the sim knows. With them the app has no trees of its own (#727).
var wild_things: WildThings

var _carpets: Array[Carpet] = [
	Carpet.new(Carpet.HIGH), Carpet.new(Carpet.LOW), Carpet.new(Carpet.TUFT)
]
var _library: ModelLibrary
var _hills: Hills
var _seed := ""
var _radius := 0.0
var _all: Dictionary[Vector2i, Array] = {}  # square -> the plants that could be there
var _trees: Array[Plant] = []
var _beside: Dictionary[String, Array] = {}  # place id -> the plants along its walls
var _taken := PackedByteArray()
var _blocked := PackedByteArray()  # the same without the walls: grass comes right up to them
var _to_do := {}  # squares where something is different, for the next frames
var _stale := {}  # squares to draw again even with the same plants
var _news := []  # what grow() was told, until there's time for it
var _thinking := -1  # the task that thinks of the plants
var _areas := {}  # everything that was in the way last time
var _drawn: Dictionary[Vector2i, Array] = {}  # square -> its MultiMeshInstance3Ds
var _drawn_trees: Dictionary[Plant, Node3D] = {}
var _kept: Dictionary[Vector2i, Array] = {}  # square -> the plants that are drawn there
var _beside_walls := {}  # place id -> the footprint that its plants were put along
var _low := PackedByteArray()  # where there's sea or beach
var _hills_version := -1
var _has_wilds := false
var _has_other_trees := false
var _look := {}
var _drift_spots := []  # for each drift of flowers, some spots in it
var _grass_spots := []
var _bloom: Image  # the drifts of flowers, seen from above
var _meshes := {}


func _init(hills: Hills) -> void:
	_hills = hills
	wild_things = WildThings.new(hills)
	wild_things.trees_changed.connect(trees_changed.emit)
	add_child(wild_things)
	for carpet in _carpets:
		add_child(carpet)


## The grass is thick only around the camera.
func follow(camera: Camera3D) -> void:
	for carpet in _carpets:
		carpet.follow(camera, _hills.height_at(camera.position.x, camera.position.z))
		carpet.visible = carpet.visible and not _taken.is_empty()


## Once a frame: what the sim has of trees and bushes.
func go_wild(model: ViewModel, camera: Camera3D, bodies: Dictionary, shapes: Dictionary) -> void:
	if _has_wilds != model.wilds.is_there():
		_has_wilds = model.wilds.is_there()
		for square: Vector2i in _all.keys() + _trees.map(_square_of_plant):
			_to_do[square] = true
	wild_things.go(model, camera.position, bodies, shapes)


static func _square_of_plant(plant: Plant) -> Vector2i:
	return _square_of(plant.at)


## Whether it's open ground: no building, no path and no water.
func is_free(at: Vector2) -> bool:
	return not _taken.is_empty() and not _is_marked(_taken, at)


## Spots among the flowers of each drift, where they still grow.
func flower_drifts() -> Array:
	return _drift_spots.map(func(spots: Array) -> Array: return spots.filter(is_free))


## The middles of the drifts of high grass, where it still grows.
func high_grass() -> Array:
	return _grass_spots.filter(is_free)


## Where the single trees stand.
func trees_at() -> Array[Vector2]:
	var found: Array[Vector2] = []
	for tree: Plant in _drawn_trees:
		found.append(tree.at)
	for woods: Array in wild_things.trees().values():
		for tree: Array in woods:
			found.append(tree[0])
	return found


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_wait_for_thinking()


## Forgets everything: another world, or another library. Thinking of all the plants takes a
## while, so it's done on the side.
func start(library: ModelLibrary, world: String, radius: float) -> void:
	_wait_for_thinking()
	_clear()
	_library = library
	wild_things.start(library)
	_seed = world
	_radius = radius
	_meshes.clear()
	_beside.clear()
	_all.clear()
	_trees.clear()
	_drift_spots.clear()
	_grass_spots.clear()
	_hills_version = -1
	_to_do.clear()
	_news = []
	for carpet in _carpets:
		carpet.use_library(library)
	_bloom = Image.create_empty(BLOOM_WIDE, BLOOM_WIDE, false, Image.FORMAT_RGBA8)
	if not _look.is_empty():
		show_season(_look)  # the carpets have new paint
	if library.people() != null:  # the models are there
		_thinking = WorkerThreadPool.add_task(_think_of_plants)


func _wait_for_thinking() -> void:
	if _thinking >= 0:
		WorkerThreadPool.wait_for_task_completion(_thinking)
		_thinking = -1


## `walls` are the footprints of buildings by place id, `fences` those of what has a fence, and
## `busy` every spot except the walls where nothing grows. `woods` has the trees of each wood:
## where they stand and how thick they are. It shows over the next frames.
func grow(walls: Dictionary, busy: Array[Rect2], fences := {}, woods := {}) -> void:
	_news = [walls, busy, fences, woods.merged(wild_things.trees())]


## Only the squares around what's different are looked at again.
func _hear_news() -> void:
	_library.materials().mark_flowers(ImageTexture.create_from_image(_bloom), WIDE * CELL)
	var walls: Dictionary = _news[0]
	var busy: Array[Rect2] = _news[1]
	var fences: Dictionary = _news[2]
	var woods: Dictionary = _news[3]
	_news = []
	if _all.is_empty():
		return
	var edges := walls.merged(fences).merged(woods)
	for id: String in _beside.keys():
		if id not in edges or _beside_walls[id] != edges[id]:
			_beside.erase(id)
	for id: String in edges:
		if id not in _beside:
			_beside[id] = (
				_under_trees(id, edges[id])
				if id in woods
				else _along_edges(id, edges[id], id in fences)
			)
			_beside_walls[id] = edges[id]
	_to_do.merge(_mark_taken(walls, busy))


func _process(_delta: float) -> void:
	if _thinking >= 0:
		if not WorkerThreadPool.is_task_completed(_thinking):
			return
		_wait_for_thinking()
	if not _news.is_empty():
		_hear_news()
	elif not _to_do.is_empty():
		var until := Time.get_ticks_usec() + int(LOOKS_FOR * 1000.0)
		while not _to_do.is_empty():
			_look_at_squares([_to_do.keys()[0]])
			if Time.get_ticks_usec() >= until:
				break


## Everything that would come with the next frames, at once.
func finish() -> void:
	_wait_for_thinking()
	wild_things.finish()
	if not _news.is_empty():
		_hear_news()
	_look_at_squares(_to_do.keys())


## Draws these squares again if something else grows there now.
func _look_at_squares(squares: Array) -> void:
	var by_square: Dictionary[Vector2i, Array] = {}
	for square: Vector2i in squares:
		_to_do.erase(square)
		by_square[square] = _all.get(square, []).filter(_can_grow)
	for plants: Array in _beside.values():
		for plant: Plant in plants:
			var square := _square_of(plant.at)
			if square in by_square and not _is_marked(_blocked, plant.at):
				by_square[square].append(plant)
	for square: Vector2i in by_square:
		if square in _stale or _kept.get(square, []) != by_square[square]:
			_stale.erase(square)
			_clear_square(square)
			_draw_square(square, by_square[square])
			_kept[square] = by_square[square]
	for tree in _trees:
		if _square_of(tree.at) not in by_square:
			continue
		var can_grow := _can_grow(tree) and not _has_wilds
		if can_grow and tree not in _drawn_trees:
			_draw_tree(tree)
			_has_other_trees = true
		elif can_grow:
			_drawn_trees[tree].position = _place_of(tree).origin
		elif tree in _drawn_trees:
			_drawn_trees[tree].queue_free()
			_drawn_trees.erase(tree)
			_has_other_trees = true
	if _to_do.is_empty():
		settled.emit()
	if _has_other_trees and _to_do.is_empty():  # once, because it's work to mark the ground
		_has_other_trees = false
		trees_changed.emit()
	if not _look.is_empty():
		_show_shares(squares)


## Fewer tufts and flowers in autumn, and nearly none in winter.
func show_season(look: Dictionary) -> void:
	_look = look
	var share := _thickness()
	if _library != null:
		for carpet in _carpets:
			carpet.show_share(look["tufts"] * share)
		_library.materials().ground().set_shader_parameter("in_bloom", look["flowers"] * share)
	_show_shares(_drawn.keys())


func _thickness() -> float:
	return thickness * (_library.materials().strength("plants") if _library != null else 1.0)


func _show_shares(squares: Array) -> void:
	var shares := _shares(_look)
	var share := _thickness()
	for square: Vector2i in squares:
		for many: MultiMeshInstance3D in _drawn.get(square, []):
			var shown: float = shares.get(many.get_meta("kind"), shares["flowers"]) * share
			many.multimesh.visible_instance_count = roundi(many.multimesh.instance_count * shown)


## How many there are of a kind right now, for tests.
func count(kind: String) -> int:
	var found := 0
	for square: Vector2i in _drawn:
		for many: MultiMeshInstance3D in _drawn[square]:
			if many.get_meta("kind") == kind:
				found += many.multimesh.instance_count
	return _drawn_trees.size() if kind == "tree" else found


## How much of each kind there is in this light. What's not here grows like flowers.
static func _shares(look: Dictionary) -> Dictionary:
	var green: float = 1.0 - look.get("parched", 0.0)
	var tufts: float = look["tufts"]
	var not_bare: float = 1.0 - look["bare"]
	return (
		{
			"flowers": look["flowers"] * lerpf(0.4, 1.0, green),
			"grass": tufts * lerpf(0.1, 1.0, green),  # single green tufts stand out in a drought
			"grass_02": tufts * lerpf(0.4, 1.0, green),
			"grass_03": tufts * lerpf(0.4, 1.0, green),
			"dune_grass": tufts,
			# In snow its stalks don't show, and the ears would hang in the air.
			"tall_grass": tufts * not_bare * lerpf(0.4, 1.0, green),
			"fern": not_bare,
			"fern_02": not_bare,
			"toadstools": not_bare,
			"fallen_leaf": look["litter"],
			"leaf_drift": look["litter"],
			"fallen_branch": look.get("branches", 0.0),
		}
		. merged(ALWAYS)
	)


func _think_of_plants() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = ("plants" + _seed).hash()
	for i in TREES:
		var tree := _plant("tree", _somewhere(random, TREES_FROM), 0.9, 1.15, random)
		tree.kind = TREE_FILES[random.randi() % TREE_FILES.size()]
		tree.room = TREE_ROOM
		var is_free := _trees.all(
			func(other: Plant) -> bool: return other.at.distance_to(tree.at) > TREE_ROOM
		)
		if is_free:
			_trees.append(tree)
			for leaf in LEAVES_PER_TREE:
				var off := Vector2.from_angle(random.randf() * TAU) * absf(random.randfn(0.0, 1.7))
				_add_by_a_tree(_plant("fallen_leaf", tree.at + off, 0.7, 1.3, random))
			for tuft in 40:
				var off := Vector2.from_angle(random.randf() * TAU) * random.randf_range(0.45, 1.5)
				_add_by_a_tree(_plant("grass", tree.at + off, 0.5, 1.05, random))
			for plant in _under_tree(tree.at, random):
				_add_by_a_tree(plant)
	for i in CLUMPS:
		_clump("grass", _somewhere(random), random.randi_range(7, 15), 0.42, random)
	for i in DRIFTS:
		var middle := _somewhere(random, 0.22)
		var way := Vector2.from_angle(random.randf() * TAU)
		_grass_spots.append(middle)
		for n in random.randi_range(18, 40):
			var off := way * random.randfn(0.0, 1.7) + way.orthogonal() * random.randfn(0.0, 0.55)
			_add(_plant("tall_grass", middle + off, 0.7, 1.3, random))
	for i in FLOWERS:
		var kind := FLOWER_KINDS[random.randi() % FLOWER_KINDS.size()]
		_clump(kind, _somewhere(random), random.randi_range(7, 18), 0.6, random)
	for kind: String in BIG_CLUMPS:
		var left: int = BIG_CLUMPS[kind]
		while left > 0:
			var number := random.randi_range(1, BIG_CLUMP)
			_clump(kind, _somewhere(random), number, 0.55, random)
			left -= number
	for kind in FLOWER_GROUPS:
		for i in FLOWER_DRIFTS:
			_flower_drift(kind, _somewhere(random, 0.2), random)
	for i in YARROW:
		_add(_plant("yarrow", _somewhere(random, 0.6), 0.8, 1.3, random))
	for i in SHORE_CLUMPS:
		var kind := "tall_grass" if i % 3 else "dune_grass"
		_clump(kind, _somewhere(random, 0.86), random.randi_range(5, 12), 0.5, random)
	for i in PEBBLES:
		_add(_plant("pebbles", _somewhere(random), 0.6, 1.3, random))
	for i in CLOVER:
		_add(_plant("clover", _somewhere(random), 0.8, 1.6, random))
	for i in BUSHES:
		var bush := _plant("bush", _somewhere(random, 0.35), 0.8, 1.8, random)
		bush.room = 1.2
		_add(bush)
	for i in ROCKS:
		var rock := _plant(ROCK_KINDS[i % 2], _somewhere(random, 0.4), 0.7, 1.6, random)
		rock.room = 0.8
		_add(rock)
	# Mixed, so that a season can show only some of them and leave no bare spots.
	for square: Vector2i in _all:
		_mix(_all[square], random)


## Grass along a wall, and high grass with flowers along a fence.
func _along_edges(id: String, walls: Rect2, is_fence: bool) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = ("walls" + _seed + id).hash()
	var found := []
	for i in BY_A_FENCE if is_fence else BY_A_WALL:
		var side := random.randi() % 4
		var along := random.randf()
		var out := 0.08 + absf(random.randfn(0.0, 0.28))
		var at := walls.position + walls.size * Vector2(along, 0.0) - Vector2(0.0, out)
		match side:
			1:
				at = walls.position + Vector2(walls.size.x * along, walls.size.y + out)
			2:
				at = walls.position + Vector2(-out, walls.size.y * along)
			3:
				at = walls.position + Vector2(walls.size.x + out, walls.size.y * along)
		var grass := "tall_grass" if is_fence and i % 2 else "grass"
		var kind := grass if i % 9 else FLOWER_KINDS[random.randi() % FLOWER_KINDS.size()]
		if is_fence and i % 14 == 1:
			kind = "yarrow"
		elif not is_fence and i % 26 == 1:
			kind = "moss" if i % 4 else "moss_02"
		found.append(_plant(kind, at, 0.7, 1.3 if i % 7 else 1.9, random))
	return found


## What grows in the shade of a tree. The tree's own place says what, so that it's still the same
## when another one is gone.
func _under_tree(at: Vector2, random: RandomNumberGenerator) -> Array[Plant]:
	var found: Array[Plant] = []
	for i in random.randi_range(3, 7):
		var way := Vector2.from_angle(random.randf() * TAU) * random.randf_range(0.9, 2.8)
		found.append(_plant("fern" if i % 3 else "fern_02", at + way, 1.0, 1.7, random))
	for i in 2:
		var way := Vector2.from_angle(random.randf() * TAU) * random.randf_range(0.5, 1.4)
		found.append(_plant("moss" if i else "moss_02", at + way, 0.8, 1.5, random))
	for i in 5:
		var way := Vector2.from_angle(random.randf() * TAU) * random.randf_range(0.5, 2.6)
		found.append(_plant("leaf_drift", at + way, 0.8, 1.4, random))
	if random.randf() < 0.35:
		var way := Vector2.from_angle(random.randf() * TAU) * random.randf_range(0.6, 1.3)
		found.append(_plant("toadstools", at + way, 0.9, 1.4, random))
	if random.randf() < 0.5:
		var way := Vector2.from_angle(random.randf() * TAU) * random.randf_range(1.2, 2.6)
		found.append(_plant("fallen_branch", at + way, 0.9, 1.5, random))
	return found


## The same for a wood, with the roots of its trees. They stay when a tree is felled.
func _under_trees(id: String, trees: Array) -> Array:
	var found := []
	for tree: Array in trees:
		var random := RandomNumberGenerator.new()
		random.seed = ("wood%s%s%s" % [_seed, id, tree[0]]).hash()
		found.append_array(_under_tree(tree[0], random))
		var roots := _plant(ROOTS[random.randi() % 2], tree[0], 1.0, 1.0, random)
		roots.size = tree[1] / Forest.TRUNK
		found.append(roots)
	return found


## Somewhere on the island. `from` is how much of it is left out in the middle.
func _somewhere(random: RandomNumberGenerator, from := 0.0) -> Vector2:
	var out := sqrt(lerpf(from * from, 1.0, random.randf())) * _radius
	return Vector2.from_angle(random.randf() * TAU) * out


func _clump(
	kind: String, middle: Vector2, number: int, spread: float, random: RandomNumberGenerator
) -> void:
	for i in number:
		var off := Vector2(random.randfn(0.0, spread), random.randfn(0.0, spread))
		_add(_plant(kind, middle + off, 0.6, 1.35, random))


## Many groups of flowers in a long bow.
func _flower_drift(kind: String, middle: Vector2, random: RandomNumberGenerator) -> void:
	var way := Vector2.from_angle(random.randf() * TAU)
	var bend := random.randf_range(-0.12, 0.12)
	var spots := []
	_drift_spots.append(spots)
	for i in random.randi_range(IN_A_DRIFT.x, IN_A_DRIFT.y):
		var along := random.randfn(0.0, 2.2)
		var off := way * along + way.orthogonal() * (random.randfn(0.0, 0.9) + bend * along * along)
		_add(_plant(kind, middle + off, 0.8, 1.3, random))
		_paint_bloom(middle + off, kind)
		spots.append(middle + off)


func _paint_bloom(at: Vector2, kind: String) -> void:
	for i in 5:  # a group is wider than a point
		_paint_dab(at + Vector2.from_angle(TAU * i / 5.0) * 0.45, kind)


func _paint_dab(at: Vector2, kind: String) -> void:
	var pixel := Vector2i(((at / (WIDE * CELL) + Vector2(0.5, 0.5)) * BLOOM_WIDE).floor())
	if not Rect2i(0, 0, BLOOM_WIDE, BLOOM_WIDE).has_point(pixel):
		return
	var before := _bloom.get_pixelv(pixel)
	var color := _library.materials().palette.color(BLOOMS[kind])
	var strong := (1.0 - before.a) * 0.3
	_bloom.set_pixelv(
		pixel,
		Color(
			before.r + color.r * strong,
			before.g + color.g * strong,
			before.b + color.b * strong,
			before.a + strong
		)
	)


static func _plant(
	kind: String, at: Vector2, small: float, large: float, random: RandomNumberGenerator
) -> Plant:
	var plant := Plant.new()
	plant.kind = kind
	plant.at = at
	plant.turn = random.randf() * TAU
	plant.size = random.randf_range(small, large)
	return plant


func _add(plant: Plant) -> void:
	_all.get_or_add(_square_of(plant.at), []).append(plant)


func _add_by_a_tree(plant: Plant) -> void:
	plant.is_by_a_tree = true
	_add(plant)


static func _square_of(at: Vector2) -> Vector2i:
	return Vector2i((at / SQUARE).floor())


static func _mix(plants: Array, random: RandomNumberGenerator) -> void:
	for i in range(plants.size() - 1, 0, -1):
		var j := random.randi() % (i + 1)
		var kept: Plant = plants[i]
		plants[i] = plants[j]
		plants[j] = kept


## Returns the squares where something is different now.
func _mark_taken(walls: Dictionary, busy: Array[Rect2]) -> Dictionary:
	var squares := {}
	if _hills_version != _hills.version:
		_hills_version = _hills.version
		_find_low_ground()
		for square: Vector2i in _all.keys() + _kept.keys():
			squares[square] = true
			_stale[square] = true  # every plant stands at another height
	var areas := {}
	for area: Rect2 in walls.values() + busy:
		areas[area] = true
	for area: Rect2 in areas.keys() + _areas.keys():
		if area in areas and area in _areas:
			continue
		var low := _square_of(area.position - Vector2.ONE * TREE_ROOM)
		var high := _square_of(area.end + Vector2.ONE * TREE_ROOM)
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				squares[Vector2i(x, y)] = true
	_areas = areas
	_blocked = _low.duplicate()
	for area in busy:
		_mark(_blocked, area)
	_taken = _blocked.duplicate()
	for area: Rect2 in walls.values():
		_mark(_taken, area)
	for carpet in _carpets:
		carpet.set_land(_taken, WIDE * CELL)
	return squares


static func _mark(map: PackedByteArray, area: Rect2) -> void:
	var low := _cell_of(area.position + Vector2(CELL, CELL) / 2.0)
	var high := _cell_of(area.end - Vector2(CELL, CELL) / 2.0)
	for row in range(maxi(low.y, 0), mini(high.y + 1, WIDE)):
		for column in range(maxi(low.x, 0), mini(high.x + 1, WIDE)):
			map[row * WIDE + column] = 1


func _find_low_ground() -> void:
	_low.resize(WIDE * WIDE)
	_low.fill(0)
	for i in _low.size():
		var at := (Vector2(i % WIDE, i / WIDE) + Vector2(0.5, 0.5)) * CELL - _half()
		var out := at.length()
		if out > _radius * SHORE_FROM:  # only bays and the beach are low
			_low[i] = int(_is_low(at))
		else:
			_low[i] = int(_hills.off_stream(at) < FROM_STREAM)


func _is_low(at: Vector2) -> bool:
	return (
		at.length() > _radius
		or _hills.height_at(at.x, at.y) < Hills.SEA_LEVEL + ABOVE_SEA
		or _hills.off_stream(at) < FROM_STREAM
	)


## The land has come to rest there. The plants went along by themselves, but some may stand in
## water now, or water has become land. Returns whether that's so, and then grow() is needed.
func look_for_water(area: Rect2) -> bool:
	if _low.is_empty():
		return false
	var squares := {}
	var low := _cell_of(area.position)
	var high := _cell_of(area.end)
	for row in range(maxi(low.y, 0), mini(high.y + 1, WIDE)):
		for column in range(maxi(low.x, 0), mini(high.x + 1, WIDE)):
			var at := (Vector2(column, row) + Vector2(0.5, 0.5)) * CELL - _half()
			var is_low := int(_is_low(at))
			if _low[row * WIDE + column] != is_low:
				_low[row * WIDE + column] = is_low
				squares[_square_of(at)] = true
	_to_do.merge(squares)
	return not squares.is_empty()


static func _half() -> Vector2:
	return Vector2(WIDE, WIDE) * CELL / 2.0


static func _cell_of(at: Vector2) -> Vector2i:
	return Vector2i(((at + _half()) / CELL).floor())


func _can_grow(plant: Plant) -> bool:
	if _is_marked(_taken, plant.at) or plant.is_by_a_tree and _has_wilds:
		return false
	if plant.room == 0.0:
		return true
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0) * plant.room
		if _is_marked(_taken, plant.at + way) or _is_marked(_taken, plant.at + way / 2.0):
			return false
	return true


static func _is_marked(map: PackedByteArray, at: Vector2) -> bool:
	var cell := _cell_of(at)
	if cell.x < 0 or cell.y < 0 or cell.x >= WIDE or cell.y >= WIDE:
		return true
	return map[cell.y * WIDE + cell.x] == 1


func _draw_square(square: Vector2i, plants: Array) -> void:
	var kinds := {}
	for plant: Plant in plants:
		kinds.get_or_add(plant.kind, []).append(plant)
	for kind: String in kinds:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _mesh_of(kind)
		many.instance_count = kinds[kind].size()
		for i in many.instance_count:
			many.set_instance_transform(i, _place_of(kinds[kind][i]))
		var drawn := MultiMeshInstance3D.new()
		drawn.multimesh = many
		drawn.set_meta("kind", kind)
		if kind in FLAT_THINGS:
			drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			drawn.visibility_range_end = FADES_AT
		elif kind in LOW_THINGS:
			drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			drawn.visibility_range_end = LOW_FADES_AT
			drawn.lod_bias = LOW_DETAIL
		drawn.set_instance_shader_parameter("lit", 0.0)
		drawn.set_instance_shader_parameter("follows_land", 1.0)
		drawn.extra_cull_margin = LAND_MOVES
		drawn.set_instance_shader_parameter("sways", ModelSet.sway(kind))
		drawn.set_instance_shader_parameter("late", LATE.get(kind, 0.0))
		add_child(drawn)
		_drawn.get_or_add(square, []).append(drawn)


func _place_of(plant: Plant) -> Transform3D:
	var turned := Basis(Vector3.UP, plant.turn).scaled(Vector3.ONE * plant.size)
	return Transform3D(
		turned, Vector3(plant.at.x, _hills.height_at(plant.at.x, plant.at.y), plant.at.y)
	)


func _mesh_of(kind: String) -> Mesh:
	if kind not in _meshes:
		_meshes[kind] = _library.model_set().shared_mesh(kind)
	return _meshes[kind]


func _draw_tree(tree: Plant) -> void:
	var at := _place_of(tree).origin
	var turn := rad_to_deg(tree.turn)
	_drawn_trees[tree] = _library.model_set().place(self, tree.kind, at, turn, tree.size)
	# They're made for the thickest one.
	var thick: float = Forest.TRUNKS[tree.kind] / Forest.TRUNK
	var roots := ROOTS[tree.kind.length() % 2]
	_library.model_set().place(_drawn_trees[tree], roots, Vector3.ZERO, 0.0, thick)
	for mesh: MeshInstance3D in ModelSet.meshes(_drawn_trees[tree]):
		mesh.set_instance_shader_parameter("follows_land", 1.0)
		mesh.extra_cull_margin = LAND_MOVES


func _clear_square(square: Vector2i) -> void:
	for many: Node3D in _drawn.get(square, []):
		many.queue_free()
	_drawn.erase(square)


func _clear() -> void:
	for square: Vector2i in _drawn.keys():
		_clear_square(square)
	_kept.clear()
	_areas.clear()
	for tree: Node3D in _drawn_trees.values():
		tree.queue_free()
	_drawn_trees.clear()
