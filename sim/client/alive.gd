extends Node3D
## What moves by itself on the island and means nothing for the game (#445): the sea, small life,
## and the prints that people leave. All of it is the artist's (look/small_life.gd, flock.gd,
## water.gd, footprints.gd). This says where it goes, and when.

const Flock := preload("res://client/look/flock.gd")
const Footprints := preload("res://client/look/footprints.gd")
const Hills := preload("res://client/hills.gd")
const Inland := preload("res://client/inland.gd")
const LowTide := preload("res://client/look/low_tide.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Plants := preload("res://client/plants.gd")
const SmallLife := preload("res://client/look/small_life.gd")
const ViewModel := preload("res://client/view_model.gd")
const Water := preload("res://client/look/water.gd")

## The sea goes out to where the camera sees no farther, and it's round, without corners.
const SEA_RADIUS := 3400.0
const SEA_DEPTH := 1.0

## Small life keeps so far apart, in metres, or there'd be too much of it in view.
const DRIFTS_APART := 16.0
const LIGHTS_APART := 18.0
const MOST_DRIFTS := 12
const MOST_LIGHTS := 9
const IN_A_DRIFT := 3
## Fish, how far out from the island's edge, and how deep it is that far around them.
const FISH := 5
const FISH_OUT := 11.5
const SHORE_ROOM := 3.6
const FISH_DEPTH := 0.3  # also at low tide
const IN_SEA := "in_sea"
const FLOCKS := 2
const BIRDS := 5
const PLACES := 4
const LEAST_PLACES := 2
## How far a flock's places are from its first one, and from each other.
const FLIES := Vector2(5.0, 17.0)
const PLACES_APART := 4.0
const ROOM := 1.2
const TRIES := 200
## How often birds look around, in seconds.
const EVERY := 0.25

const SNOW_FROM := 0.5
const MUD_FROM := 0.3
const WORN_FROM := 0.35
const SAND := 0.4
const SAND_SOFT := 0.7
const ON_FLOOR := 0.06

var water: Water
var inland: Inland
var prints := Footprints.new()
var life: SmallLife
var tide: LowTide
var flocks: Array[Flock] = []

## How much rain stands on the ground, from 0 to 1.
var puddles := 0.0

var _hills: Hills
var _library: ModelLibrary
var _sea := MeshInstance3D.new()
var _seed := ""
var _places := []  # what the butterflies and fireflies were given
var _nodes: Array[Node] = []
var _rings: Array[Node] = []
var _trodden: Array[Rect2] = []
var _built: Array[Rect2] = []
var _wait := 0.0
var _known := {}  # whose prints there are
var _beaches: Array[Vector2] = []
var _is_strewn := false  # what lies on the ground of the sea, for the coast as it is
var _seen_snapshot := -1
var _visit := -1


func _init(hills: Hills) -> void:
	_hills = hills
	var disc := CylinderMesh.new()
	disc.top_radius = SEA_RADIUS
	disc.bottom_radius = SEA_RADIUS
	disc.height = SEA_DEPTH
	disc.cap_bottom = false
	disc.radial_segments = 128
	_sea.mesh = disc
	_sea.position.y = Hills.SEA_LEVEL - SEA_DEPTH / 2.0
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sea)
	inland = Inland.new(hills)
	add_child(inland)
	prints.slope = _slope
	add_child(prints)


func use_library(library: ModelLibrary) -> void:
	_library = library
	water = Water.new(library.materials().palette)
	_sea.material_override = water.sea()
	inland.use_library(library, water)
	for node: Node in _nodes + _rings + flocks:
		node.queue_free()
	_nodes.clear()
	_rings.clear()
	flocks.clear()
	_places = []
	life = SmallLife.new(library.model_set(), library.materials().palette)
	if tide != null:
		tide.queue_free()
	tide = LowTide.new(library.model_set())
	add_child(tide)
	_is_strewn = false
	_seen_snapshot = -1  # the new one is as low as the old one at once
	_visit = -1


## The season, the hour or the weather has changed.
func show_light(look: Dictionary, toward_sun: Vector3) -> void:
	water.recolor()
	var clear: float = (1.0 - look["overcast"]) * (1.0 - look["stars"])
	var glitter: float = clear * _library.materials().strength("water")
	water.shine(toward_sun, glitter)
	inland.show_light(glitter)


## The picture of the heights, with its points to a side and its width in metres.
func follow_coast(heights: Texture2D, points: int, wide: float) -> void:
	water.follow(heights, points, wide)


## The land at the shore is another one now, or the beaches.
func set_beaches(beaches: Array[Vector2]) -> void:
	_beaches = beaches
	_is_strewn = false


## The sea goes out and comes back within a minute (#665). In fast speed, and for somebody who has
## just connected, it's there at once.
func _go_with_the_tide(delta: float, model: ViewModel) -> void:
	var is_new := _seen_snapshot != model.snapshot_version
	if is_new:
		_seen_snapshot = model.snapshot_version
		var is_low := model.is_tide_low and not _hills.is_flat()
		if is_low and not _is_strewn:  # some milliseconds, so not before it's needed
			_is_strewn = true
			tide.strew(_beaches, _hills.radius(), _hills.height_at, Hills.SEA_LEVEL)
		tide.show_tide(is_low, _visit != model.visit or model.is_fast())
		_visit = model.visit
	if tide.pass_time(delta) or is_new:
		_sink()


## Everything that floats stands lower with the sea.
func _sink() -> void:
	var drop := tide.drop()
	_sea.position.y = Hills.SEA_LEVEL - SEA_DEPTH / 2.0 - drop
	for node: Node3D in _rings:
		node.position.y = -drop
	for node: Node3D in _nodes:
		if node.has_meta(IN_SEA):
			node.position.y = -drop
	_library.materials().lay_bare(drop)


## Rings around the posts of every place that stands in the sea: [kind, where it is].
func set_jetties(jetties: Array) -> void:
	for ring in _rings:
		ring.queue_free()
	_rings.clear()
	for jetty: Array in jetties:
		var ring := water.rings_of(jetty[0], jetty[1], Hills.SEA_LEVEL)
		if ring != null:
			_rings.append(ring)
			add_child(ring)
	_sink()


## Birds sit on `trodden` ground, where grass doesn't hide them, and never in something `built`.
func set_ground(world: String, trodden: Array[Rect2], built: Array[Rect2]) -> void:
	_trodden = trodden
	_built = built
	if world != _seed or flocks.any(func(flock: Flock) -> bool: return not _fits(flock.places)):
		_seed = world
		for flock in flocks:
			flock.queue_free()
		flocks.clear()
	if flocks.is_empty() and _has_models():
		_add_flocks()


## Butterflies go over drifts of flowers, and fireflies to the high grass. Nothing changes as
## long as they have the same places.
func settle(plants: Plants) -> void:
	if not _has_models():
		return
	var share := _library.materials().strength("life")
	var drifts := []
	for spots: Array in plants.flower_drifts():
		if drifts.size() < roundi(MOST_DRIFTS * share) and spots.size() >= IN_A_DRIFT:
			var firsts := drifts.map(func(one: Array) -> Vector2: return one[0])
			if _is_apart(spots[0], firsts, DRIFTS_APART):
				drifts.append(spots.slice(0, IN_A_DRIFT))
	var lights := []
	for spot: Vector2 in plants.high_grass():
		if lights.size() < roundi(MOST_LIGHTS * share) and _is_apart(spot, lights, LIGHTS_APART):
			lights.append(spot)
	var places := drifts.map(_on_ground)
	var glows := lights.map(func(at: Vector2) -> Array[Vector3]: return _on_ground([at]))
	var fish := _sea_spots(roundi(FISH * share))
	var now := [places, glows, [fish]]
	if now == _places:
		return
	_places = now
	for node in _nodes:
		node.queue_free()
	_nodes.clear()
	var before := life.shares
	life = SmallLife.new(_library.model_set(), _library.materials().palette)
	life.shares = before
	for i in places.size():
		_nodes.append(life.butterflies(places[i], i + 1))
		_nodes.append(life.bees(places[i], i + 1))
	for i in glows.size():
		_nodes.append(life.fireflies(glows[i], i + 1))
	if not fish.is_empty():
		_nodes.append(life.fish(fish))
		_nodes[-1].set_meta(IN_SEA, true)
	for node in _nodes:
		add_child(node)
	_sink()


## Whether any small life has its place there.
func is_at(area: Rect2) -> bool:
	for kind: Array in _places:
		for spots: Array in kind:
			if spots.any(func(at: Vector3) -> bool: return area.has_point(Vector2(at.x, at.z))):
				return true
	return false


## Once a frame. `people` is where everybody is who can be seen, by villager id, and `sizes`
## how big they are next to an adult.
func go(
	delta: float, model: ViewModel, look: Dictionary, people: Dictionary, sizes: Dictionary
) -> void:
	_go_with_the_tide(delta, model)
	var is_fast := model.is_fast()
	var weather: String = model.weather.get("kind", "clear")
	if weather == "drought":
		weather = "clear"  # it's a clear sky over dry ground
	var season: String = model.date()["season"]
	var out := SmallLife.who(season, model.hour() * 60.0, weather, is_fast)
	life.show(out, delta)
	inland.go(delta, model)
	inland.wade(people, sizes)
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		var where: Array[Vector3] = []
		where.assign(people.values())
		for flock in flocks:
			flock.is_out = out["birds"] > 0.0
			flock.people = where
	_leave_prints(model, look, people, sizes, is_fast)


func _leave_prints(
	model: ViewModel, look: Dictionary, people: Dictionary, sizes: Dictionary, is_fast: bool
) -> void:
	var stands := puddles * _library.materials().strength("puddles")
	prints.show_puddles(stands)
	var gone := _known.keys().filter(func(id: String) -> bool: return id not in people)
	if is_fast:
		gone = _known.keys()  # they're too quick for prints, and start again afterwards
	for id: String in gone:
		prints.forget(id)
		_known.erase(id)
	if is_fast:
		return
	var is_snow: bool = look.get("snow", 0.0) > SNOW_FROM
	var strength := _library.materials().strength("footprints")
	for id: String in people:
		_known[id] = true
		var soft := _softness(people[id], is_snow, stands, model) * strength
		prints.walked(id, people[id], soft, is_snow, sizes.get(id, 1.0))


## How deep a foot sinks in there, from 0 to 1.
func _softness(at: Vector3, is_snow: bool, stands: float, model: ViewModel) -> float:
	var ground := _hills.height_at(at.x, at.z)
	if at.y > ground + ON_FLOOR or _hills.is_wet(Vector2(at.x, at.z)):
		return 0.0
	if is_snow:
		return 1.0
	if not _hills.is_flat() and ground < Hills.SEA_LEVEL + SAND:
		return SAND_SOFT
	if stands > MUD_FROM and model.worn.at(Vector2(at.x, at.z)) > WORN_FROM:
		return stands
	return 0.0


## Spots all around the island where the sea is deep enough on every side for a fish to jump.
func _sea_spots(number: int) -> Array[Vector3]:
	var found: Array[Vector3] = []
	if _hills.is_flat():
		return found
	for i in number:
		var way := Vector2.from_angle(TAU * (i + 0.3) / number)
		var out := way * (_hills.radius() + FISH_OUT)
		var is_deep := func(turn: int) -> bool:
			var at := out + Vector2.from_angle(TAU * turn / 8.0) * SHORE_ROOM
			return _hills.height_at(at.x, at.y) < Hills.SEA_LEVEL - LowTide.DROP - FISH_DEPTH
		if range(8).all(is_deep):
			found.append(Vector3(out.x, Hills.SEA_LEVEL, out.y))
	return found


func _add_flocks() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = ("birds" + _seed).hash()
	for i in roundi(FLOCKS * _library.materials().strength("life")):
		var places := _places_for_birds(random)
		if places.size() < LEAST_PLACES:
			return
		var flock := Flock.new(_library.model_set(), places, BIRDS, i + 1)
		flock.ground = _hills.height_at
		flocks.append(flock)
		add_child(flock)


## A few spots on paths and yards that aren't far from each other.
func _places_for_birds(random: RandomNumberGenerator) -> Array[Vector3]:
	var found := []
	for i in TRIES if not _trodden.is_empty() else 0:
		var spot := _trodden[random.randi() % _trodden.size()].get_center()
		if not _is_open(spot) or not _is_apart(spot, found, PLACES_APART):
			continue
		if not found.is_empty():
			var off := spot.distance_to(found[0])
			if off < FLIES.x or off > FLIES.y:
				continue
		found.append(spot)
		if found.size() == PLACES:
			break
	return _on_ground(found)


func _fits(places: Array[Vector3]) -> bool:
	return places.all(func(at: Vector3) -> bool: return _is_open(Vector2(at.x, at.z)))


func _is_open(at: Vector2) -> bool:
	if _hills.off_stream(at) < ROOM or _hills.is_wet(at):
		return false
	return not _built.any(func(area: Rect2) -> bool: return area.grow(ROOM).has_point(at))


static func _is_apart(at: Vector2, others: Array, apart: float) -> bool:
	return others.all(func(other: Vector2) -> bool: return other.distance_to(at) >= apart)


func _on_ground(spots: Array) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for spot: Vector2 in spots:
		found.append(Vector3(spot.x, _hills.height_at(spot.x, spot.y), spot.y))
	return found


## Which way is up on the ground there.
func _slope(x: float, z: float) -> Vector3:
	var step := 0.3
	var along := _hills.height_at(x - step, z) - _hills.height_at(x + step, z)
	var across := _hills.height_at(x, z - step) - _hills.height_at(x, z + step)
	return Vector3(along, step * 2.0, across).normalized()


func _has_models() -> bool:
	return _library != null and _library.people() != null
