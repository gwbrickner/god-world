extends Node3D
## The cats that live at a store (#630). The sim only says how many there are. By day they lie on
## a barrel or by the wall and wash themselves, and at night, when the mice come out, they go
## round the store. Where each one is comes from the store, its number and the clock alone, so
## it's the same on every device.

const Animals := preload("res://client/look/animals.gd")
const Beast := preload("res://client/beast.gd")
const PenLife := preload("res://client/pen_life.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")
const Yard := preload("res://client/yard.gd")

## More than so many at one store don't show.
const MOST := 4
## How far from the wall they go, in metres, and how fast, by day and at night.
const OUT := 0.95
const BY_DAY := 0.5
const AT_NIGHT := 0.9
const EVENING := 20.5
const MORNING := 5.0
## So many minutes of the game they stay somewhere, by day and at night.
const STAYS := 100
const PROWLS := 9
## What they can lie on, and how high that is.
const PERCHES := {"barrel": 0.93, "crate": 0.58}
const RESTS: Array[String] = ["sleep", "lie", "sit", "wash", "sleep", "stretch"]
const STAND := "stand"
## A cat is up there from the first distance to its middle on, and on the ground from the second,
## where the way around the store is. In between it hops.
const HOP := Vector2(0.18, 0.5)

## "store/number" -> Beast.
var beasts: Dictionary[String, Beast] = {}

var _seen_snapshot := -1
var _visit := -1
var _perches := {}  # cat -> what there is at its store to lie on, as in _find_perches()


func forget() -> void:
	for beast: Beast in beasts.values():
		beast.queue_free()
	beasts.clear()
	_seen_snapshot = -1
	_visit = -1


## Once a frame. `shapes` is what's drawn for each place.
func go(
	delta: float, model: ViewModel, camera: Camera3D, animals: Animals, shapes: Dictionary
) -> void:
	if _seen_snapshot != model.snapshot_version:
		_seen_snapshot = model.snapshot_version
		_meet(model, animals, shapes)
		_visit = model.visit
	for id in beasts:
		beasts[id].go(delta, _height_at.bind(_perches.get(id, []), model), camera)


func _meet(model: ViewModel, animals: Animals, shapes: Dictionary) -> void:
	var there := {}
	for store: String in model.cats:
		var shape := shapes.get(store) as PlacedModel
		if shape == null:
			continue
		for i in mini(int(model.cats[store]), MOST):
			var id := "%s/%d" % [store, i]
			there[id] = true
			_tell(id, i, shape, model, animals)
	for id: String in beasts.keys():
		if id not in there:
			beasts[id].queue_free()
			beasts.erase(id)
			_perches.erase(id)


func _tell(id: String, i: int, store: PlacedModel, model: ViewModel, animals: Animals) -> void:
	var is_new := id not in beasts
	if is_new:
		var looks := {"kind": "cat", "coat": absi((id + " coat").hash()) % 12}
		beasts[id] = Beast.new(animals, looks, id)
		add_child(beasts[id])
	var beast := beasts[id]
	if model.is_fast() and not is_new and _visit == model.visit:
		beast.route.clear()
		beast.doing = STAND
		return
	var is_night := model.hour() >= EVENING or model.hour() < MORNING
	var turn := (model.tick + absi(id.hash()) % STAYS) / (PROWLS if is_night else STAYS)
	var luck := PenLife.luck([id, turn])
	var around := walk_around(store)
	var spot := (luck % 97) / 97.0
	var goal := on_walk(around, spot)
	var perches := _find_perches(store)
	_perches[id] = perches
	if is_night:
		beast.doing = "sit" if luck % 3 == 0 else STAND
	else:
		beast.doing = RESTS[luck % RESTS.size()]
		# Every other one lies on something of its own, if there's enough.
		if i % 2 == 0 and i / 2 < perches.size():
			goal = perches[(i / 2 + model.tick / STAYS) % perches.size()][0]
	beast.speed = AT_NIGHT if is_night else BY_DAY
	if is_new or _visit != model.visit:
		beast.put(goal, luck % 628 / 100.0)
	elif beast.goal().distance_to(goal) > 0.05:
		beast.route = way_around(around, beast.at, goal)


## Barrels and crates by the wall: [where on the island, how high] for each.
static func _find_perches(store: PlacedModel) -> Array:
	var found := []
	var yard := store.get_node_or_null(Yard.YARD)
	if yard == null:
		return found
	for thing: Node3D in yard.get_children():
		for kind: String in PERCHES:
			if thing.has_meta("kind") and thing.get_meta("kind") == kind:
				var at := store.transform * thing.position
				found.append([Vector2(at.x, at.z), PERCHES[kind]])
	return found


static func _height_at(x: float, z: float, perches: Array, model: ViewModel) -> float:
	var up := 0.0
	for perch: Array in perches:
		var off := Vector2(x, z).distance_to(perch[0])
		up = maxf(up, perch[1] * (1.0 - smoothstep(HOP.x, HOP.y, off)))
	return model.hills.height_at(x, z) + up


## The four corners of the way around a store, on the island.
static func walk_around(store: PlacedModel) -> Array[Vector2]:
	var box := store.walls().grow(OUT)
	var found: Array[Vector2] = []
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at := Vector3(
			box.position.x + box.size.x * corner.x, 0.0, box.position.z + box.size.z * corner.y
		)
		var there := store.transform * at
		found.append(Vector2(there.x, there.z))
	return found


## A spot on that way, from 0 to 1 for once around.
static func on_walk(corners: Array[Vector2], share: float) -> Vector2:
	var at := fposmod(share, 1.0) * 4.0
	return corners[int(at) % 4].lerp(corners[(int(at) + 1) % 4], fmod(at, 1.0))


## From one spot at a store to another, along the way around it and never through a wall.
static func way_around(corners: Array[Vector2], from: Vector2, to: Vector2) -> Array[Vector2]:
	var start := _closest_share(corners, from)
	var end := _closest_share(corners, to)
	var forward := fposmod(end - start, 1.0)
	var step := 1 if forward <= 0.5 else -1
	var found: Array[Vector2] = [on_walk(corners, start)]
	var corner := floori(start * 4.0) + (1 if step > 0 else 0)
	var left := forward if step > 0 else 1.0 - forward
	var gone := absf(corner / 4.0 - start)
	while gone < left:
		found.append(corners[posmod(corner, 4)])
		corner += step
		gone += 0.25
	found.append(on_walk(corners, end))
	if found[-1].distance_to(to) > 0.02:
		found.append(to)
	return found


static func _closest_share(corners: Array[Vector2], at: Vector2) -> float:
	var best := 0.0
	var nearest := INF
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var on := Geometry2D.get_closest_point_to_segment(at, a, b)
		if on.distance_to(at) < nearest:
			nearest = on.distance_to(at)
			best = (i + a.distance_to(on) / maxf(a.distance_to(b), 0.01)) / 4.0
	return best
