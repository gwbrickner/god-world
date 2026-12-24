extends RefCounted
## What stands around a house, by rule: it tells who lives there without a word (#556). Nobody
## places anything by hand, and it's the same on every device. Small things stand by the wall.
## A washing line and a vegetable patch need ground of their own, and only get it where nobody
## walks, builds or grows anything. See the table in docs/plans/art-in-the-world.md.

const ModelSet := preload("res://client/look/model_set.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const YARD := "Yard"
## So many things, and flowers on top.
const LEAST := 4
const MOST := 8
## By the wall there's only so much room.
const MOST_BY_WALL := 6
## How far from the wall small things stand, in metres. People walk farther out.
const OUT := 0.45
const CHILDREN: Array[String] = ["child", "small_child"]
const CUTS_WOOD: Array[String] = ["woodcutter", "builder"]
const FIRE_WOOD_IN: Array[String] = ["autumn", "winter"]
## So far up or down from the house or the well the land may be, in metres.
const LAND_MOVES := 8.0
## Farther away than this, small things aren't drawn, in metres.
const SEEN := 55.0

## Which part of a model to show, for those that have several, and how it's turned next to a
## wall on the right-hand side, so that its long side lies along it. Then the model's name, if
## that's another one.
const THINGS := {
	"woodpile": ["", 0.0],
	"chopping_block": ["", 20.0],
	"stone": ["stack", 90.0],
	"food": ["basket", 0.0],
	"fish": ["fish", 0.0, "food"],
	"crops": ["crops", 0.0, "food"],
	"berries": ["berries", 0.0, "food"],
	"mushrooms": ["mushrooms", 0.0, "food"],
	"nuts": ["nuts", 0.0, "food"],
	"tool": ["stack", 90.0],
	"fibre": ["stack", 0.0],
	"yarrow": ["", 0.0],
	"fern": ["", 40.0],
	"toys": ["", 90.0],
	"net": ["", 90.0],
	"drying_fish": ["", 90.0],
	"books": ["", 90.0],
	"farm_tools": ["", 90.0],
	"bread_basket": ["", 90.0],
	"barrel": ["", 0.0],
	"bench": ["", 90.0],
	"crate": ["", 12.0],
	"crate_02": ["", 0.0],
}
## What needs ground of its own: how wide and how deep that is, in metres, with room around it.
const WASHING := "clothesline"
const CLOTHES := "cloth_"  # and the number of the piece
const PATCH := "vegetables"
const BIG_PATCH := "big vegetables"  # with a fence, for a family with children
const CART := "cart"  # beside a store
const PIECES := "goods_"  # and a number, of what fills up piece by piece
const GROUND := {
	CART: Vector2(2.4, 1.6),
	WASHING: Vector2(4.2, 1.8),
	PATCH: Vector2(3.2, 2.6),
	BIG_PATCH: Vector2(4.4, 4.2)
}
## Between that ground and the wall.
const WALK := 0.9
## What somebody's trade leaves by their wall, the most telling first.
const BY_TRADE := {
	"woodcutter": ["chopping_block"],
	"builder": ["chopping_block"],
	"stonecutter": ["stone"],
	"toolmaker": ["tool"],
	"fisher": ["net", "drying_fish"],
	"farmer": ["farm_tools", "crops"],
	"healer": ["yarrow", "fern"],
	"scholar": ["books"],
	"baker": ["bread_basket"],
}
## And what a gatherer has brought home.
const GATHERED := {
	"spring": "berries", "summer": "berries", "autumn": "mushrooms", "winter": "nuts"
}
## In front of the door while somebody there mourns, so far to its side, in metres.
const CANDLES := "candles"
const BY_THE_DOOR := 0.85
## What hangs on the walls: a cloth in the family's colour beside the door, and a healer's herbs
## under the eaves. So high up, in metres.
const CLOTH := "family_cloth"
const HERBS := "herbs"
const CLOTH_UP := 1.55
const HERBS_UP := 1.75
## What anybody may have, when their life doesn't say enough.
const FILLERS: Array[String] = ["barrel", "bench", "crate", "crate_02"]

## Where small things can stand: which side of the house, and how far along it from its middle.
const SPOTS := [
	["right", -1.0], ["left", -1.0], ["back", 1.1], ["back", -1.1], ["right", 1.0], ["left", 1.0]
]
## At a store both sides belong to its stacks (stocks.gd).
const BEHIND := [["back", 1.1], ["back", -1.1]]
const TURNS := {"right": 0.0, "back": 90.0, "left": 180.0}
## The same for what needs ground: which side, and how far along.
const PLOTS := [
	["back", 0.0], ["right", -0.6], ["left", -0.6], ["back", 2.6], ["back", -2.6], ["right", 1.6]
]
## At the front corners of a house, quiet ones, in the half of the year when they flower.
const FLOWERS: Array[String] = ["daisies", "clover", "yarrow", "cornflowers"]
const FLOWER_IN: Array[String] = ["spring", "summer"]
const CORNER := 0.35
const WINDOW := 0.5  # so far behind the front its windows are at most
## At the door of a house where nobody lives.
const WEEDS := 9
const WEED := "tall_grass"
## A store and the well get so many of the fillers.
const AT_PLACES := 3
const WELL := "well"


## What this house has around it: names of models, or weeds for an empty one. The most telling
## things come first. A house that has only stood for so many `days` gets one more each day.
static func things_for(id: String, model: ViewModel, season: String, days := INF) -> Array[String]:
	var found: Array[String] = []
	if id not in model.homes:
		if id in model.stores:
			return _at_a_store(id) + ([CART] as Array[String])
		return _by_luck(id).slice(0, AT_PLACES) if id == WELL else found
	var residents: Array = model.homes[id].get("residents", [])
	if residents.is_empty():
		for i in WEEDS:
			found.append(WEED)
		return found
	var trades := {}
	var bodies := {}
	var mourns := false
	for resident: String in residents:
		if resident in model.villagers:
			trades[model.villagers[resident].trade] = true
			bodies[model.villagers[resident].looks.get("body", "")] = true
			mourns = mourns or model.villagers[resident].mourns
	var has_children := CHILDREN.any(func(body: String) -> bool: return body in bodies)
	var cuts_wood := CUTS_WOOD.any(func(trade: String) -> bool: return trade in trades)
	if residents.size() > 1:
		found.append(WASHING)
	if has_children:
		found.append(BIG_PATCH)
	elif _luck(id, PATCH) < 5:
		found.append(PATCH)
	if cuts_wood or season in FIRE_WOOD_IN:
		found.append("woodpile")
	for number in 2:  # one thing of each trade first
		for trade: String in BY_TRADE:
			var left: Array = BY_TRADE[trade]
			if trade in trades and number < left.size() and left[number] not in found:
				found.append(left[number])
	if "gatherer" in trades:
		found.append(GATHERED.get(season, "food"))
	if "healer" in trades or model.homes[id].get("food", 0) > 0:
		found.append("food")
	if has_children:
		found.append("toys")
	if "elder" in bodies:
		found.append("bench")
	found = _filled(id, found)
	if days < found.size():
		found = found.slice(0, 1 + int(days))
	if season in FLOWER_IN:
		# A family has the same ones wherever they live.
		var family: String = family_of(residents, model)
		found.append(FLOWERS[_luck(family, "flowers") % FLOWERS.size()])
	if days >= 1.0:
		found.append(CLOTH)
	if "healer" in trades:
		found.append(HERBS)
	if mourns:
		found.append(CANDLES)
	return found


static func family_of(residents: Array, model: ViewModel) -> String:
	for resident: String in residents:
		if resident in model.villagers:
			return model.villagers[resident].family
	return ""


## Some of the fillers on top, more for one house and fewer for another.
static func _filled(id: String, telling: Array[String]) -> Array[String]:
	var found: Array[String] = []
	var small := 0
	for thing in telling:
		if thing in GROUND or small < MOST_BY_WALL:
			found.append(thing)
			small += int(thing not in GROUND)
	var wanted := LEAST + _luck(id, "number") % (MOST - LEAST)
	for thing in _by_luck(id):
		if found.size() < wanted and small < MOST_BY_WALL and thing not in found:
			found.append(thing)
			small += 1
	return found.slice(0, MOST)


## There's room for two behind it, and the cats want a crate to lie on (cats.gd).
static func _at_a_store(id: String) -> Array[String]:
	var found := _by_luck(id)
	var crates := found.filter(func(thing: String) -> bool: return thing.begins_with("crate"))
	found.erase(crates[0])
	found.push_front(crates[0])
	return found.slice(0, BEHIND.size())


## The fillers in another order for each house.
static func _by_luck(id: String) -> Array[String]:
	var found := FILLERS.duplicate()
	found.sort_custom(
		func(one: String, other: String) -> bool: return (id + one).hash() < (id + other).hash()
	)
	return found


static func _luck(id: String, what: String) -> int:
	return (id + what).hash() % 10


## Puts it there, and takes away what's there from before if it's something else. `is_free` says
## whether ground on the island, a Rect2, belongs to nobody. What finds no ground is left out.
## Returns the ground that's taken, where no plants should grow.
static func set_out(
	house: PlacedModel,
	id: String,
	things: Array[String],
	models: ModelSet,
	is_free: Callable,
	spots := SPOTS
) -> Array[Rect2]:
	var walls := _walls_of(house)
	var plots := _plots(house, id, things, is_free)
	var taken: Array[Rect2] = []
	for thing: String in plots:
		taken.append(_ground_of(house, plots[thing], GROUND[thing]))
	var old := house.get_node_or_null(YARD)
	if old != null:
		if old.get_meta("things") == things and old.get_meta("plots") == plots:
			return taken
		house.remove_child(old)
		old.free()
	var yard := Node3D.new()
	yard.name = YARD
	yard.set_meta("things", things)
	yard.set_meta("plots", plots)
	house.add_child(yard)
	var first := id.hash() % spots.size()
	var small := 0
	for i in things.size():
		if things[i] == WEED:
			_put_weed(yard, walls, i, models)
		elif things[i] in FLOWERS:
			_put_flowers(yard, walls, things[i], models)
		elif things[i] == CANDLES:
			_put_candles(yard, house, walls, models)
		elif things[i] == CLOTH:
			var beside := _door_of(house, walls) + _side_without_windows(house, walls) * BY_THE_DOOR
			var cloth := models.place(yard, CLOTH, Vector3(beside, CLOTH_UP, walls.end.z))
			cloth.name = CLOTH
			show_only(cloth, "")
		elif things[i] == HERBS:
			var there := Vector3(walls.position.x, HERBS_UP, walls.get_center().z)
			show_only(models.place(yard, HERBS, there, -90.0), "")
		elif things[i] in plots:
			_put_big(yard, things[i], plots[things[i]], models)
		elif things[i] in THINGS and small < spots.size():
			var spot: Array = spots[(first + small) % spots.size()]
			var about: Array = THINGS[things[i]]
			var name: String = about[2] if about.size() > 2 else things[i]
			var thing := models.place(yard, name, _at(walls, spot), about[1] + TURNS[spot[0]])
			thing.set_meta("kind", things[i])  # a cat may want to lie on it
			show_only(thing, about[0])
			small += 1
	return taken


## Where each big thing goes: its middle and turn, seen from the house. It's the first of the
## plots that's free, and which one is tried first is up to the house.
static func _plots(
	house: PlacedModel, id: String, things: Array[String], is_free: Callable
) -> Dictionary:
	var found := {}
	var used: Array[Rect2] = []
	var first := (id + "plots").hash() % 3
	for thing in things:
		if thing not in GROUND:
			continue
		for i in PLOTS.size():
			var plot: Array = PLOTS[(first + i) % 3 if i < 3 else i]
			var at := _plot_at(_walls_of(house), plot, GROUND[thing])
			var ground := _ground_of(house, at, GROUND[thing])
			var is_used := used.any(func(other: Rect2) -> bool: return other.intersects(ground))
			if not is_used and is_free.call(ground):
				found[thing] = at
				used.append(ground)
				break
	return found


## A well has no walls, and then it's all of it.
static func _walls_of(house: PlacedModel) -> AABB:
	return house.walls() if "walls" in house.parts() else house.size()


static func _plot_at(walls: AABB, plot: Array, room: Vector2) -> Transform3D:
	var middle := walls.get_center()
	var out := WALK + room.y / 2.0
	match plot[0]:
		"right":
			var right := Vector3(walls.end.x + out, 0.0, middle.z + plot[1])
			return Transform3D(Basis(Vector3.UP, PI / 2.0), right)
		"left":
			var left := Vector3(walls.position.x - out, 0.0, middle.z + plot[1])
			return Transform3D(Basis(Vector3.UP, -PI / 2.0), left)
	var back := Vector3(middle.x + plot[1], 0.0, walls.position.z - out)
	return Transform3D(Basis(Vector3.UP, PI), back)


static func _ground_of(house: PlacedModel, at: Transform3D, room: Vector2) -> Rect2:
	var box := AABB(Vector3(-room.x / 2.0, 0.0, -room.y / 2.0), Vector3(room.x, 1.0, room.y))
	var there := house.transform * (at * box)
	return Rect2(there.position.x, there.position.z, there.size.x, there.size.z)


static func _put_big(yard: Node3D, thing: String, at: Transform3D, models: ModelSet) -> void:
	var turn := rad_to_deg(at.basis.get_euler().y)
	if thing == CART:
		var cart := models.place(yard, thing, at.origin, turn)
		cart.name = CART
		show_only(cart, "")
		show_pieces(cart, 0)  # nobody has loaded it
		return
	if thing == WASHING:
		var line := models.place(yard, thing, at.origin, turn)
		line.name = WASHING
		show_only(line, "")
		return
	var is_big := thing == BIG_PATCH
	show_only(models.place(yard, PATCH, at.origin, turn, 1.2 if is_big else 1.0), "")
	if not is_big:
		return
	# A fence on three sides. On the house's side it's open.
	var half: Vector2 = GROUND[BIG_PATCH] / 2.0 - Vector2(0.15, 0.15)
	for along: float in [-1.0, 1.0]:
		for piece: Array in [
			[Vector3(along, 0.0, half.y), 0.0],
			[Vector3(-half.x, 0.0, along), 90.0],
			[Vector3(half.x, 0.0, along), 90.0]
		]:
			var fence := models.place(yard, "fence", at * (piece[0] as Vector3), turn + piece[1])
			show_only(fence, "whole")


## As many pieces as people live there. Nobody leaves them out in the rain or the snow, and then
## it's none. `around` is a yard.
static func hang_washing(around: Node, pieces: int) -> void:
	var line := around.get_node_or_null(WASHING) as Node3D
	if line == null:
		return
	for mesh: MeshInstance3D in ModelSet.meshes(line):
		if mesh.name.begins_with(CLOTHES):
			mesh.visible = mesh.name.left(-5).trim_prefix(CLOTHES).to_int() <= pieces


## The first so many of a thing's pieces.
static func show_pieces(thing: Node3D, count: int) -> void:
	for mesh: MeshInstance3D in ModelSet.meshes(thing):
		if mesh.name.begins_with(PIECES):
			mesh.visible = mesh.name.left(-5).trim_prefix(PIECES).to_int() <= count


static func pieces_of(thing: Node3D) -> int:
	var numbers := ModelSet.meshes(thing).map(
		func(mesh: MeshInstance3D) -> int:
			return (
				mesh.name.left(-5).trim_prefix(PIECES).to_int()
				if mesh.name.begins_with(PIECES)
				else 0
			)
	)
	return 0 if numbers.is_empty() else numbers.max()


## Only one of its parts, or all of them for "". Small things end sooner than houses do, and only
## the finest of them cast a shadow.
static func show_only(thing: Node3D, part: String) -> void:
	for mesh: MeshInstance3D in ModelSet.meshes(thing):
		mesh.set_instance_shader_parameter("lit", 0.0)
		# Each stands on the land under it, also while that moves. Its node stays where it is.
		mesh.set_instance_shader_parameter("follows_land", 1.0)
		mesh.extra_cull_margin = LAND_MOVES
		mesh.visible = part.is_empty() or mesh.name.left(-5) == part
		if mesh.name.ends_with("_lod2"):
			mesh.visibility_range_end = maxf(SEEN, mesh.visibility_range_begin + 5.0)
		if not mesh.name.ends_with("_lod0"):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _at(walls: AABB, spot: Array) -> Vector3:
	var middle := walls.get_center()
	match spot[0]:
		"right":
			return Vector3(walls.end.x + OUT, 0.0, middle.z + spot[1])
		"left":
			return Vector3(walls.position.x - OUT, 0.0, middle.z + spot[1])
	return Vector3(middle.x + spot[1], 0.0, walls.position.z - OUT)


static func _put_flowers(yard: Node3D, walls: AABB, flower: String, models: ModelSet) -> void:
	for side: float in [walls.position.x - OUT, walls.end.x + OUT]:
		var at := Vector3(side, 0.0, walls.end.z - CORNER)
		show_only(models.place(yard, flower, at, side * 50.0, 0.9), "")


static func _put_candles(yard: Node3D, house: PlacedModel, walls: AABB, models: ModelSet) -> void:
	var at := Vector3(_door_of(house, walls) + BY_THE_DOOR, 0.0, walls.end.z + CORNER)
	show_only(models.place(yard, CANDLES, at), "")


static func _door_of(house: PlacedModel, walls: AABB) -> float:
	var door := house.door()
	return walls.get_center().x if door == null else door.position.x


## -1 or 1: on which side of the door the next window in front is farther away.
static func _side_without_windows(house: PlacedModel, walls: AABB) -> float:
	var middle := _door_of(house, walls)
	var back := house.global_transform.affine_inverse()
	var nearest := {-1.0: INF, 1.0: INF}
	for window in house.work_spots("light"):
		var at := back * window.origin
		if at.z > walls.end.z - WINDOW:
			var side := signf(at.x - middle)
			nearest[side] = minf(nearest.get(side, INF), absf(at.x - middle))
	return -1.0 if nearest[-1.0] >= nearest[1.0] else 1.0


## In the family's colour, by its number in the palette. `around` is a yard.
static func colour_cloth(around: Node, colour: int) -> void:
	var cloth := around.get_node_or_null(CLOTH) as Node3D
	if cloth != null:
		for mesh: MeshInstance3D in ModelSet.meshes(cloth):
			mesh.set_instance_shader_parameter("own_accent", colour)


static func _put_weed(yard: Node3D, walls: AABB, i: int, models: ModelSet) -> void:
	var across := (i % 5 - 2) * 0.36
	var at := Vector3(walls.get_center().x + across, 0.0, walls.end.z + 0.2 + 0.3 * (i / 5))
	models.place(yard, WEED, at, i * 77.0, 1.0 + 0.2 * (i % 3))
