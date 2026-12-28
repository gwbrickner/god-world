extends RefCounted
## What grows and lies anywhere on the island (#727, decision 0068): trees, bushes, mushrooms. A
## thing isn't a place. It has a number that's never used again, a kind (content/wilds/), a spot, a
## size and what's left of it. New ones come up by the world's own luck where their kind grows, and
## once a day they grow, wither or come back.

const Ageing := preload("res://ageing.gd")
const Calendar := preload("res://calendar.gd")
const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const Place := preload("res://place.gd")
const WildHarvest := preload("res://wild_harvest.gd")

## What a thing is, as an array, because there are hundreds. DAY is since when it has its size.
const KIND := 0
const X := 1
const Z := 2
const SIZE := 3
const LEFT := 4
const DAY := 5

const TREE := "tree"
const FOREST := "forest_1"

## The news has it when less than this share of the wood stands, and again from this one on.
const THIN := 0.5
const GROWN_BACK := 0.75

const LOGS := "logs"
const FELLED := "felled"
const PICKED := "picked"
const WITHERED := "withered"
const CLEARED := "cleared"

## Without a `wilds` in the config, as in some tests.
const USUAL := {"on": true, "forest": {"distance": 70, "radius": 42}, "rain_days": 3}

## In metres: trees stand at least this far apart, and other things from each other.
const TREE_ROOM := 2.4
const ROOM := 1.2
## Near a tree is this close, and open ground this far from the next one.
const NEAR_TREE := 5.0
const OPEN := 4.0
const NEAR_WATER := 4.0
const SHORE := 9.0
## A shoal swims so far from the beach, where the water is deep enough, in a belt this wide.
const AT_SEA := 5.0
const SEA_WIDE := 2.5
## At least so many swim along this much of the shore on both sides of the old fishing spot, in
## metres, so that whoever has always fished there still can.
const AT_HOME := 2
const HOME_SHORE := 55.0
const HOME := "fishing_spot"
const HILLS := 230
## A seedling comes up this far from a grown one.
const SEED_FLIES := 9.0
const PLACE_ROOM := 1.5

const STEP := 1.0 / 1024.0
const MOST_TRODDEN := 40

## Every so many cells, for how much ground there is. Not a divisor of a row, or it sees stripes.
const LOOKS_AT := 37

## To find what's near a spot, all of it lies in squares of so many metres.
const DRAWER := 6.0

## So many tries for a spot before nothing comes up today.
const TRIES := 12
const TRIES_AT_FIRST := 40

## The clients that are connected know everything older.
const MOST_GONE := 5000

var is_on := false
## Number -> [kind's number, x, z, size's number, units left, day].
var things := {}
## The kinds in the order of their numbers.
var kinds: Array = []
## Goes up with every change, so that a client server knows when to look.
var version := 0
## Kind id -> how many there are when nobody harvests.
var usual := {}
## How many logs the trees had when the world was made.
var full := 0
## Whether it was told that the forest is thin, and not yet that it has grown back.
var is_thin := false
## Finds what people can take.
var harvest := WildHarvest.new()
## The forest's middle.
var forest := Vector2.ZERO

var _rules: Dictionary
var _next := 0
## Number -> the version it changed at last, and [number, why, by, version] of what's gone.
var _changed := {}
var _gone: Array = []
var _chopped := {}  # a tree's number -> the minutes that somebody chopped at it
var _numbers := {}  # kind id -> its number
var _at := {}  # drawer -> numbers of what's in it, to find what's near a spot


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = USUAL.merged(config.get("wilds", {}), true)
	is_on = _rules["on"]
	kinds = Content.load_all_if_any("wilds")
	kinds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	for i in kinds.size():
		_numbers[kinds[i]["id"]] = i


func is_made() -> bool:
	return not usual.is_empty()


## For a new world, or one from before there was any: everything that grows, in all its sizes.
func make(world: RefCounted) -> void:
	if not is_on or kinds.is_empty() or not world.ground.is_made():
		return
	_place_the_forest(world)
	# Trees first, because other things grow under them.
	var others := kinds.filter(func(kind: Dictionary) -> bool: return not is_tree_kind(kind))
	for kind: Dictionary in kinds.filter(is_tree_kind) + others:
		if "grows" in kind:
			_make_kind(kind, world)
	full = 0
	for number: int in things:
		full += int(things[number][LEFT]) if is_tree(number) else 0
	harvest.recount(world)


## All of one kind that a new world has, or an older one that gets to know this kind.
func _make_kind(kind: Dictionary, world: RefCounted) -> void:
	usual[kind["id"]] = roundi(kind["per_hectare"] * _hectares_for(kind, world))
	if not _is_its_time(kind, world) and not kind.get("stays", false):
		return
	for i in usual[kind["id"]]:
		var spot := _spot_for(kind, "first %d" % i, TRIES_AT_FIRST, true, world)
		if spot == Vector2.INF:
			continue
		# Trees of every size, more of the big ones.
		var luck := Ageing.roll(kind["id"], "size %d" % i, world)
		var size := int(sqrt(luck) * kind["sizes"].size())
		var number := add(kind["id"], spot, size, world)
		if _is_over(kind, world):
			things[number][LEFT] = 0
		if is_tree_kind(kind):
			var days: int = kind["sizes"][mini(size + 1, kind["sizes"].size() - 1)]["after_days"]
			things[number][DAY] -= int(Ageing.roll(kind["id"], "age %d" % i, world) * days)


## On the side where the old forest is, or else anywhere.
func _place_the_forest(world: RefCounted) -> void:
	var old := world.entities.get("forest_1") as Place
	var way := Ageing.roll("wilds", "forest", world) * TAU
	if old != null:
		way = old.position.angle()
	forest = Vector2.from_angle(way) * _rules["forest"]["distance"]


## Once a day, at midnight.
func step(world: RefCounted) -> void:
	if not is_made() or world.calendar.minute_of_day(world.tick) != 0:
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	var counts := {}
	for number: int in things.keys():
		var thing: Array = things[number]
		var kind: Dictionary = kinds[thing[KIND]]
		var days: int = today - thing[DAY]
		var goes: bool = not is_tree_kind(kind) and not kind.get("stays", false)
		if days >= kind.get("gone_after_days", INF) or goes and _is_over(kind, world):
			remove(number, WITHERED)
			continue
		if kind.get("stays", false):
			_follow_the_season(number, kind, world)
		counts[kind["id"]] = counts.get(kind["id"], 0) + 1
		var sizes: Array = kind["sizes"]
		var next: int = thing[SIZE] + 1
		if next < sizes.size() and days >= sizes[next]["after_days"]:
			var was_whole: bool = thing[LEFT] >= sizes[thing[SIZE]]["units"]
			thing[SIZE] = next
			thing[DAY] = today
			thing[LEFT] = int(sizes[next]["units"]) if was_whole else thing[LEFT]
			_note(number)
	for kind: Dictionary in kinds:
		if "grows" in kind and kind["id"] not in usual:
			_make_kind(kind, world)  # the game has learned a new one since
			continue
		var missing: int = usual.get(kind["id"], 0) - counts.get(kind["id"], 0)
		if "grows" in kind and _is_at_sea(kind):
			missing = maxi(missing, AT_HOME - _at_home(kind, world))
		if missing <= 0 or "again_days" not in kind or not _is_its_time(kind, world):
			continue
		# Each missing one has its chance today. The part of one that's left over is luck.
		var share: float = missing / float(kind["again_days"])
		var luck := Ageing.roll(kind["id"], "again %d" % today, world)
		var coming := int(share) + int(luck < share - int(share))
		if _is_at_sea(kind):
			coming = maxi(coming, AT_HOME - _at_home(kind, world))
		for i in coming:
			var spot := _spot_for(kind, "day %d, %d" % [today, i], TRIES, false, world)
			if spot != Vector2.INF:
				add(kind["id"], spot, 0, world)
	_tell_of_the_forest(world)
	harvest.recount(world)


## Once when it gets thin, and once when it has grown back.
func _tell_of_the_forest(world: RefCounted) -> void:
	var share: float = harvest.share_left(world)
	var line := ""
	if not is_thin and share < THIN:
		line = "The forest is getting thin"
	elif is_thin and share >= GROWN_BACK:
		line = "The forest has grown back"
	if line.is_empty():
		return
	is_thin = not is_thin
	world.happenings.tell("land", line, [], world, {"where": FOREST})


## A bush is full on the first day of each of its seasons, and bare when they're over.
func _follow_the_season(number: int, kind: Dictionary, world: RefCounted) -> void:
	var thing: Array = things[number]
	var now: int = thing[LEFT]
	if _is_over(kind, world):
		now = 0
	elif world.calendar.day(world.tick) == 1:
		now = int(kind["sizes"][thing[SIZE]]["units"])
	if now != thing[LEFT]:
		thing[LEFT] = now
		_note(number)


func is_tree(number: int) -> bool:
	return is_tree_kind(kind_of(number))


## How many times as much a tree gives when it's tall: 1 for a tall one, 4.5 for a young one.
func worth_of_tall(number: int) -> float:
	return float(kind_of(number)["sizes"][-1]["units"]) / maxi(things[number][LEFT], 1)


## A minute at a tree. Returns whether it falls now.
func chop(number: int, minutes: float) -> bool:
	var so_far: float = _chopped.get(number, 0.0) + minutes
	_chopped[number] = snappedf(so_far, STEP)
	return so_far >= things[number][LEFT] * float(kind_of(number)["minutes_per_unit"])


## Takes so many units. Returns how many there were. Whoever takes the last one leaves nothing, and
## a tree is felled whole first, see fell().
func take(number: int, count: int, by := "") -> int:
	if number not in things:
		return 0
	var thing: Array = things[number]
	var taken := mini(count, thing[LEFT])
	thing[LEFT] -= taken
	if thing[LEFT] <= 0 and not kind_of(number).get("stays", false):
		remove(number, PICKED, by)
	elif taken > 0:
		_note(number)
	return taken


## A tree falls. What it leaves lies on its spot: its logs, and a stump. Returns the logs' number.
func fell(number: int, by: String, world: RefCounted) -> int:
	var tree: Array = things[number]
	var kind: Dictionary = kinds[tree[KIND]]
	var logs := -1
	remove(number, FELLED, by)
	for left: String in kind.get("leaves", []):
		var new := add(left, Vector2(tree[X], tree[Z]), 0, world)
		if left == LOGS:
			things[new][LEFT] = tree[LEFT]
			logs = new
	return logs


func remove(number: int, why: String, by := "") -> void:
	_at[_drawer(spot_of(number))].erase(number)
	things.erase(number)
	_changed.erase(number)
	_chopped.erase(number)
	version += 1
	_gone.append([number, why, by, version])
	if _gone.size() > MOST_GONE:
		_gone.pop_front()


## Whatever stands on a plot goes. Returns what it had, item -> units.
func clear(at: Vector2, radius: float) -> Dictionary:
	var had := {}
	for number: int in within(at, radius):
		var thing: Array = things[number]
		var item: String = kinds[thing[KIND]]["item"]
		if thing[LEFT] > 0:
			had[item] = had.get(item, 0) + thing[LEFT]
		remove(number, CLEARED)
	return had


func spot_of(number: int) -> Vector2:
	return Vector2(things[number][X], things[number][Z])


func kind_of(number: int) -> Dictionary:
	return kinds[things[number][KIND]]


## The numbers of what's within so many metres.
func within(at: Vector2, radius: float) -> Array[int]:
	var found: Array[int] = []
	var from := _drawer(at - Vector2(radius, radius))
	var to := _drawer(at + Vector2(radius, radius))
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for number: int in _at.get(Vector2i(x, z), []):
				var thing: Array = things[number]
				if Vector2(thing[X], thing[Z]).distance_to(at) <= radius:
					found.append(number)
	return found


static func _drawer(spot: Vector2) -> Vector2i:
	return Vector2i(floori(spot.x / DRAWER), floori(spot.y / DRAWER))


## All of it, for a client that knows nothing.
func describe() -> Dictionary:
	var known_as := []
	for kind: Dictionary in kinds:
		var sizes: Array = kind["sizes"].map(func(s: Dictionary) -> String: return s["id"])
		known_as.append({"id": kind["id"], "label": kind["label"], "sizes": sizes})
	return {"kinds": known_as, "things": things.keys().map(_row)}


## What's different since a version, or {}.
func changes_since(known: int) -> Dictionary:
	var body := {}
	var different := _changed.keys().filter(func(n: int) -> bool: return _changed[n] > known)
	if not different.is_empty():
		body["things"] = different.map(_row)
	var gone := _gone.filter(func(one: Array) -> bool: return one[3] > known)
	if not gone.is_empty():
		body["gone"] = gone.map(
			func(one: Array) -> Dictionary:
				var about := {"number": one[0], "why": one[1]}
				return about if one[2].is_empty() else about.merged({"by": one[2]})
		)
	return body


func save_state() -> Dictionary:
	if not is_made():
		return {}
	var rows := {}
	for number: int in things:
		var thing: Array = things[number].duplicate()
		thing[KIND] = kinds[thing[KIND]]["id"]  # its number may be another in a later version
		rows[str(number)] = thing
	return {
		"next": _next,
		"forest": [forest.x, forest.y],
		"usual": usual,
		"things": rows,
		"chopped": _chopped,
		"full": full,
		"is_thin": is_thin
	}


## {} for a world from before #727. It gets its things from make().
func load_state(saved: Dictionary) -> void:
	things.clear()
	usual.clear()
	_changed.clear()
	_gone.clear()
	_at.clear()
	_chopped.clear()
	version += 1
	if saved.is_empty():
		return
	_next = int(saved["next"])
	full = int(saved.get("full", 0))
	is_thin = saved.get("is_thin", false)
	forest = Vector2(saved["forest"][0], saved["forest"][1])
	for id: String in saved["usual"]:
		usual[id] = int(saved["usual"][id])
	for text: String in saved.get("chopped", {}):
		_chopped[int(text)] = float(saved["chopped"][text])
	for text: String in saved["things"]:
		var row: Array = saved["things"][text]
		if row[KIND] not in _numbers:
			continue  # a kind that the game no longer has
		var number := int(text)
		things[number] = [
			_numbers[row[KIND]], row[X], row[Z], int(row[SIZE]), int(row[LEFT]), int(row[DAY])
		]
		_at.get_or_add(_drawer(Vector2(row[X], row[Z])), []).append(number)


func _row(number: int) -> Array:
	return [number] + things[number].slice(KIND, DAY)


func add(id: String, spot: Vector2, size: int, world: RefCounted) -> int:
	var number := _next
	_next += 1
	var units := int(kinds[_numbers[id]]["sizes"][size]["units"])
	var today: int = world.calendar.days_elapsed(world.tick)
	# Whole centimetres, so that a save and a message have exactly the same.
	var x := roundi(spot.x * 100.0) / 100.0
	var z := roundi(spot.y * 100.0) / 100.0
	things[number] = [_numbers[id], x, z, size, units, today]
	_at.get_or_add(_drawer(Vector2(x, z)), []).append(number)
	_note(number)
	return number


func _note(number: int) -> void:
	version += 1
	_changed[number] = version


static func is_tree_kind(kind: Dictionary) -> bool:
	return kind.get("group", "") == TREE


static func _is_over(kind: Dictionary, world: RefCounted) -> bool:
	var seasons: Array = kind.get("grows", {}).get("seasons", [])
	if seasons.is_empty():
		return false
	var now: int = world.calendar.season(world.tick)
	return not seasons.any(func(season: float) -> bool: return int(season) == now)


func _is_its_time(kind: Dictionary, world: RefCounted) -> bool:
	if _is_over(kind, world):
		return false
	if not kind["grows"].get("after_rain", false):
		return true
	return world.weather.dry_minutes(world) <= _rules["rain_days"] * Calendar.MINUTES_PER_DAY


## How much ground there is where it can grow, by a look at some of the cells.
func _hectares_for(kind: Dictionary, world: RefCounted) -> float:
	if _is_at_sea(kind):
		return TAU * (world.island_radius + AT_SEA) * SEA_WIDE / 10000.0
	var fitting := 0
	for cell in range(0, Ground.COUNT, LOOKS_AT):
		if _grows_at(kind, Ground.spot_of(cell), world):
			fitting += 1
	return fitting * LOOKS_AT * Ground.CELL * Ground.CELL / 10000.0


## Vector2.INF if there's none after so many tries.
func _spot_for(
	kind: Dictionary, luck: String, tries: int, is_first: bool, world: RefCounted
) -> Vector2:
	var parents := []
	if kind["grows"].get("near_own_kind", false) and not is_first:
		parents = things.keys().filter(
			func(n: int) -> bool:
				return kind_of(n) == kind and things[n][SIZE] >= kind["sizes"].size() - 2
		)
	for i in tries:
		var turn := Ageing.roll(kind["id"], "%s turn %d" % [luck, i], world) * TAU
		var far := sqrt(Ageing.roll(kind["id"], "%s far %d" % [luck, i], world))
		var spot: Vector2 = Vector2.from_angle(turn) * far
		if not parents.is_empty():
			var which := Ageing.roll(kind["id"], "%s parent %d" % [luck, i], world)
			spot = spot_of(parents[int(which * parents.size())]) + spot * SEED_FLIES
		elif _is_at_sea(kind):
			var way := _toward_home(kind, turn, world)
			spot = Vector2.from_angle(way) * (world.island_radius + AT_SEA + far * SEA_WIDE)
			if within(spot, SHORE).is_empty():
				return spot
			continue
		elif kind["grows"]["near"] == ["forest"]:
			spot = forest + spot * _rules["forest"]["radius"]
		else:
			spot *= world.island_radius
		if _grows_at(kind, spot, world) and has_room(kind, spot, world):
			return spot
	return Vector2.INF


## How many swim near the old fishing spot, or enough where there's none.
func _at_home(kind: Dictionary, world: RefCounted) -> int:
	var home := world.entities.get(HOME) as Place
	if home == null:
		return AT_HOME
	var near := within(home.position, HOME_SHORE)
	return near.filter(func(number: int) -> bool: return kind_of(number) == kind).size()


## Which way from the middle the next shoal comes: anywhere, or near the old fishing spot while
## there are too few of them.
func _toward_home(kind: Dictionary, turn: float, world: RefCounted) -> float:
	var home := world.entities.get(HOME) as Place
	if home == null:
		return turn
	if _at_home(kind, world) >= AT_HOME:
		return turn
	return home.position.angle() + (turn / TAU * 2.0 - 1.0) * HOME_SHORE * 0.8 / world.island_radius


static func _is_at_sea(kind: Dictionary) -> bool:
	return kind["grows"]["near"] == ["sea"]


func _grows_at(kind: Dictionary, spot: Vector2, world: RefCounted) -> bool:
	var cell := Ground.cell_of(spot)
	if cell < 0 or world.ground.is_water[cell] == 1 or world.ground.heights[cell] <= 0:
		return false
	return kind["grows"]["near"].any(func(near: String) -> bool: return _is_near(near, spot, world))


func _is_near(near: String, spot: Vector2, world: RefCounted) -> bool:
	var is_near := false
	match near:
		"forest":
			is_near = spot.distance_to(forest) <= _rules["forest"]["radius"]
		"open":
			is_near = not _is_near("forest", spot, world) and not _has_tree_within(OPEN, spot)
		"trees":
			is_near = _has_tree_within(NEAR_TREE, spot)
		"shore":
			is_near = spot.length() > world.island_radius - SHORE
		"water":
			is_near = Ground.cells_within(spot, NEAR_WATER).any(
				func(cell: int) -> bool: return world.ground.is_stream[cell] == 1
			)
		"hills":
			is_near = world.ground.height_at(spot) >= HILLS
	return is_near


func _has_tree_within(radius: float, spot: Vector2) -> bool:
	return within(spot, radius).any(func(n: int) -> bool: return is_tree_kind(kind_of(n)))


## Not on a path, in a building or on a grave, and not on top of something else.
func has_room(kind: Dictionary, spot: Vector2, world: RefCounted) -> bool:
	if world.ground.trodden[Ground.cell_of(spot)] > MOST_TRODDEN:
		return false
	if world.deaths.has_grave(spot, ROOM):
		return false
	if (
		is_tree_kind(kind) and _has_tree_within(TREE_ROOM, spot)
		or not within(spot, ROOM).is_empty()
	):
		return false
	return world.entities_of("place").all(
		func(place: Place) -> bool:
			var far := spot.distance_to(place.position)
			return not place.wild.is_empty() or far >= place.radius + PLACE_ROOM
	)
