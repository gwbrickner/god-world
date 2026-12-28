extends RefCounted
## Where somebody stands who works at something, and which way they look. The sim keeps people
## outside the circle around a place, where hands reach nothing. So the app lets them step up
## to it: to one of the spots that the model marks for work, or to its edge.

const Forest := preload("res://client/forest.gd")
const Gate := preload("res://client/gate.gd")
const Hills := preload("res://client/hills.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const WayIn := preload("res://client/way_in.gd")

## Farther than this nobody goes from where the sim has them.
const MOST := 4.5
## Into a building with walls they only go from the front: this far to either side of it.
const FRONT := deg_to_rad(60.0)
const WALLS := "walls"
## Where only one spot is marked, a second one works beside the first, this far away, in metres.
const SECOND := 0.95
const GRAVE_NEAR := 4.0
## A field's own part, and how far inside its edge people stand.
const SOIL := "turned soil"
const IN_FIELD := 1.1
## Its rows, in metres: how far apart, how far to either side somebody goes along theirs, and how
## far with each step. They take one every so many game minutes.
const ROW := 0.95
const ROW_REACH := 1.5
const ROW_STEP := 0.6
const MOVES_ON := 3
## Parts that only a place with a fence around it has: a field and a pen.
const FENCED: Array[String] = [SOIL, "shelter"]
## A tree where somebody is already counts as this much farther away.
const SHARED := 100.0
## At the water: how far from the side of the place, and from the waterline.
const BESIDE := 0.7
## When the sea is out, people look for shells where it was, going to and fro like in a field: how
## far from the usual waterline the first of them is, and how far apart, in metres.
const BEACH := "shell_beach"
const COMBS := "comb_beach"
const FIRST_OUT := 0.7
const OUT_APART := 0.8
const MOST_OUT := 4
const DAMP := 0.05  # so much higher than the water their feet are
const DRY_FEET := 0.35
const WADES := 0.2  # how finely the waterline is looked for


## `at` is on the island, `level` how high they stand there if it isn't on the ground, and
## `facing` the turn of somebody who looks at their work.
class Stand:
	extends RefCounted
	var at := Vector2.ZERO
	var level := NAN
	var gate: WayIn  # the way in, or null
	var facing := 0.0
	var doing := ""  # what they do there, if it isn't what the sim says
	var seat := 0.0  # how high they sit, in metres
	var goes_along := false  # it moves, and whoever is there moves with it


var _taken := {}  # place id -> number of the spot -> villager id


## Somebody isn't working there any more, if they were.
func leave(id: String) -> void:
	for spots: Dictionary in _taken.values():
		for spot: int in spots.keys():
			if spots[spot] == id:
				spots.erase(spot)


## Next to what `place` is drawn as. `place` is as in world_static or a project, and `away` how
## far from it hands need them.
func stand_at(id: String, from: Vector2, place: Dictionary, shape: Node3D, away: float) -> Stand:
	if shape is Forest and not shape.trees().is_empty():
		return _at_a_tree(id, from, place["id"], shape, away)
	var model := shape as PlacedModel
	var spot := -1 if model == null else _free_spot(id, from, place["id"], model)
	_take(id, place["id"], spot)
	if spot >= 0:
		var there := model.work_spots()[spot]
		var stand := Stand.new()
		stand.at = _flat(there.origin)
		stand.level = there.origin.y
		stand.facing = atan2(there.basis.z.x, there.basis.z.z)
		# On the shore the work is out in the water, whatever the spot says.
		if not is_nan(model.shore):
			stand.facing = facing(Vector2.ZERO, -_flat(model.basis.z))
		stand.gate = _gate_of(place, model)
		return stand
	if model != null and not is_nan(model.shore):
		return _at_the_water(from, model)
	var second := _beside_the_first(id, from, place["id"], model)
	if second != null:
		return second
	return beside(from, _edge(from, place, shape), away)


## On the side of the first one that's closer to the middle, so that it's still at the work. Null
## for a building with walls or a fence, or for whoever is a third there.
func _beside_the_first(id: String, from: Vector2, place_id: String, model: PlacedModel) -> Stand:
	var spots: Array[Transform3D] = [] if model == null else model.work_spots()
	var taken: Dictionary = _taken.get(place_id, {})
	if spots.size() != 1 or 0 not in taken or taken.get(1, id) != id:
		return null
	if ([WALLS] + FENCED).any(func(part: String) -> bool: return part in model.parts()):
		return null
	var first := spots[0]
	var side := first.basis.x.normalized()
	if side.dot(model.global_position - first.origin) < 0.0:
		side = -side
	var stand := Stand.new()
	stand.at = _flat(first.origin + side * SECOND)
	if from.distance_to(stand.at) > MOST:
		return null
	_take(id, place_id, 1)
	stand.level = first.origin.y
	stand.facing = atan2(first.basis.z.x, first.basis.z.z)
	return stand


## In front of the sea with dry feet, next to where the first one is.
func _at_the_water(from: Vector2, model: PlacedModel) -> Stand:
	var side := signf(model.to_local(Vector3(from.x, 0.0, from.y)).x)
	var out := (side if side != 0.0 else 1.0) * (model.size().end.x - BESIDE)
	var there := model.transform * Vector3(out, 0.0, model.shore + DRY_FEET)
	var stand := Stand.new()
	stand.at = _flat(there)
	stand.facing = facing(Vector2.ZERO, -_flat(model.basis.z))
	return stand


## On the sand right in front of the water, on the straight way to a shoal, so that the line falls
## into the sea and not onto the beach.
static func before_a_shoal(
	from: Vector2, shoal: Vector2, height_at: Callable, sea_is_down: float
) -> Stand:
	var stand := Stand.new()
	stand.at = from
	var way := from.direction_to(shoal)
	var length := minf(from.distance_to(shoal), MOST)
	for i in floori(length / WADES):
		var next := from + way * (i + 1) * WADES
		var water := next + way * DRY_FEET
		if height_at.call(water.x, water.y) < Hills.SEA_LEVEL - sea_is_down:
			break
		stand.at = next
	stand.facing = facing(from, shoal)
	return stand


## Null while there's no room between the usual waterline and the one there is.
func on_wet_sand(
	id: String, shape: Node3D, height_at: Callable, sea_is_down: float, tick: int
) -> Stand:
	var model := shape as PlacedModel
	if model == null or is_nan(model.shore):
		return null
	var half := model.size().end.x - BESIDE
	var steps := maxi(floori(2.0 * half / ROW_STEP), 1)
	var turn := posmod(tick / MOVES_ON + absi(id.hash()) % 100, 2 * steps)
	var gone := turn if turn < steps else 2 * steps - turn
	var rows := 0
	var there: Array[Vector2] = []
	for row in MOST_OUT:
		var out := model.shore - FIRST_OUT - row * OUT_APART
		var at := _flat(model.transform * Vector3(gone * ROW_STEP - half, 0.0, out))
		if height_at.call(at.x, at.y) < Hills.SEA_LEVEL - sea_is_down + DAMP:
			break
		there.append(at)
		rows += 1
	if rows == 0:
		return null
	var row := _free_row(id, 0.0, BEACH, rows)
	_take(id, BEACH, row)
	var along := _flat(model.basis.x) * (1.0 if turn < steps else -1.0)
	var stand := Stand.new()
	stand.at = there[row]
	stand.facing = facing(Vector2.ZERO, along)
	stand.doing = COMBS
	return stand


static func is_field(shape: Node3D) -> bool:
	return shape is PlacedModel and SOIL in (shape as PlacedModel).parts()


## Crops are inside the fence, so that's where hands are needed. Each has a row of their own, goes
## along it bit by bit while they work, and turns round at the end.
func in_a_field(id: String, from: Vector2, place: Dictionary, shape: Node3D, tick: int) -> Stand:
	var half := Vector2(place["w"], place["d"]) / 2.0 - Vector2(IN_FIELD, IN_FIELD)
	var middle := _flat(shape.position)
	var off := (from - middle).clamp(-half, half)
	var row := _free_row(id, off.y + half.y, place["id"], floori(2.0 * half.y / ROW) + 1)
	_take(id, place["id"], row)
	var reach := minf(ROW_REACH, half.x)
	var steps := maxi(floori(2.0 * reach / ROW_STEP), 1)
	var turn := posmod(tick / MOVES_ON + absi(id.hash()) % 100, 2 * steps)
	var gone := turn if turn < steps else 2 * steps - turn
	var start := clampf(off.x, reach - half.x, half.x - reach) - reach
	var stand := Stand.new()
	stand.at = middle + Vector2(start + gone * ROW_STEP, row * ROW - half.y)
	stand.facing = facing(Vector2.ZERO, Vector2.RIGHT if turn < steps else Vector2.LEFT)
	stand.gate = _gate_of(place, shape)
	return stand


## Theirs, or the closest one where nobody is. With more people than rows, two share one.
func _free_row(id: String, off: float, place_id: String, count: int) -> int:
	var taken: Dictionary = _taken.get(place_id, {})
	var best := 0
	var shortest := INF
	for row in count:
		if taken.get(row) == id:
			return row
		var distance := absf(row * ROW - off) + (SHARED if row in taken else 0.0)
		if distance < shortest:
			best = row
			shortest = distance
	return best


static func _gate_of(place: Dictionary, model: PlacedModel) -> Gate:
	if not FENCED.any(func(part: String) -> bool: return part in model.parts()):
		return null
	return Gate.new(model, Vector2(place["w"], place["d"]))


## The closest tree that still stands and that nobody else is at. When there are more people than
## trees, two share one. They keep theirs until it's a stump.
func _at_a_tree(id: String, from: Vector2, place_id: String, forest: Forest, away: float) -> Stand:
	var taken: Dictionary = _taken.get(place_id, {})
	var trees := forest.trees()
	var best := -1
	var shortest := INF
	for number in trees:
		if taken.get(number) == id:
			best = number
			break
		var distance := from.distance_to(trees[number])
		distance += SHARED if number in taken else 0.0
		if distance < shortest:
			best = number
			shortest = distance
	if best not in taken:
		_take(id, place_id, best)
	return beside(from, trees[best], away + forest.trunk(best))


## Up to a point, but never past it, and never back from it.
static func beside(from: Vector2, point: Vector2, away: float) -> Stand:
	var stand := Stand.new()
	var back := from - point
	var distance := back.length()
	stand.at = from if distance <= away else point + back / distance * away
	stand.facing = facing(from, point)
	return stand


static func facing(from: Vector2, to: Vector2) -> float:
	return atan2(to.x - from.x, to.y - from.y)


func _take(id: String, place_id: String, spot: int) -> void:
	if spot >= 0 and _taken.get(place_id, {}).get(spot) == id:
		return
	leave(id)
	if spot >= 0:
		_taken.get_or_add(place_id, {})[spot] = id


## The one they have already, or the closest that nobody has. -1 for none.
func _free_spot(id: String, from: Vector2, place_id: String, model: PlacedModel) -> int:
	var taken: Dictionary = _taken.get(place_id, {})
	var spots := model.work_spots()
	var out := from - _flat(model.position)
	var is_behind := absf(angle_difference(model.rotation.y, atan2(out.x, out.y))) > FRONT
	if WALLS in model.parts() and is_behind:
		return -1
	var best := -1
	var shortest := MOST
	for i in spots.size():
		if taken.get(i) == id:
			return i
		var distance := from.distance_to(_flat(spots[i].origin))
		if i not in taken and distance < shortest:
			best = i
			shortest = distance
	return best


## The closest point of a building's footprint, or of the room a place takes up.
static func _edge(from: Vector2, place: Dictionary, shape: Node3D) -> Vector2:
	var middle := _flat(shape.position)
	if "w" not in place and not shape is PlacedModel:
		return middle + (from - middle).limit_length(place["radius"])
	var half: Vector2
	if "w" in place:
		half = Vector2(place["w"], place["d"]) / 2.0
		if absf(sin(shape.rotation.y)) > 0.5:
			half = Vector2(half.y, half.x)
	else:
		var room := shape.transform * (shape as PlacedModel).size()
		half = Vector2(room.size.x, room.size.z) / 2.0
	return middle + (from - middle).clamp(-half, half)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
