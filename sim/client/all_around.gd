extends Node
## Wind, sea, rain and crickets (#529): what comes from everywhere. Each has layers of its own
## lengths over each other, and how loud each is depends on where the camera is.

const PlacedModel := preload("res://client/placed_model.gd")
const SoundFiles := preload("res://client/sound_files.gd")
const SoundLayer := preload("res://client/sound_layer.gd")
const ViewModel := preload("res://client/view_model.gd")

const SILENT := SoundLayer.SILENT
## Each layer, and by how many decibels it swells and fades by itself.
const LAYERS := {
	"wind_low": 2.0,
	"wind_gust": 6.0,
	"wind_leaves": 4.0,
	"sea_surf": 2.5,
	"rain_grass": 1.5,
	"rain_roof": 1.5,
	"rain_water": 1.5,
	"night_crickets": 1.5,
}
## How loud wind and sea are, in decibels, at their loudest and when they can't be heard.
const WIND_LOUDEST := -7.0
const WIND_CALM := -24.0
const SEA_LOUDEST := -8.0
const RAIN_LOUDEST := -9.0
const LEAVES_LOUDEST := -11.0
const CRICKETS_LOUDEST := -16.0
## Crickets are to be heard on dry summer nights, up to so high above the grass.
const CRICKETS_UP := 25.0
const NIGHT := 0.6
## Gusts are softer than the wind below them, and there are none in a light one.
const GUST := -3.0
const GUSTS_FROM := 0.15
## The sea is loud at the shore, and gone so far inland or so high up, in metres.
const SEA_REACH := 45.0
const SEA_HEIGHT := 140.0
const LEAVES_REACH := 20.0
## Rain on roofs and on water is heard so far from them.
const ROOF_REACH := 14.0
const WATER_REACH := 16.0
## How much softer everything is under snow, in decibels.
const HUSH := 6.0
## How often it looks for the nearest tree and roof, in seconds.
const LOOKS_EVERY := 0.5
const WALLS := "walls"

var layers: Dictionary[String, SoundLayer] = {}

var _looks_in := 0.0
var _tree_away := INF
var _roof_away := INF


func _init(bus: String, files: SoundFiles, random: RandomNumberGenerator) -> void:
	for sound: String in LAYERS:
		layers[sound] = SoundLayer.new(sound, bus, LAYERS[sound], files, random)
		add_child(layers[sound])


func go(
	delta: float,
	model: ViewModel,
	look: Dictionary,
	camera: Vector3,
	trees: Callable,
	shapes: Dictionary
) -> void:
	var up := camera.y - model.hills.height_at(camera.x, camera.z)
	var off := model.island_radius - Vector2(camera.x, camera.z).length()
	_look_around(delta, camera, trees, shapes)
	var hush: float = HUSH * look.get("snow", 0.0)
	var wind: float = look["wind"]
	var loud := {
		"wind_low": wind_at(wind, up) - hush,
		"wind_gust": gust_at(wind, up) - hush,
		"sea_surf": sea_at(off, up, wind) - hush,
	}
	if not model.is_fast():
		loud["wind_leaves"] = leaves_at(wind, _tree_away) - hush
		loud["night_crickets"] = _crickets_at(model, look, up)
		loud.merge(rain_at(look.get("rain", 0.0), up, _roof_away, off))
	for sound in layers:
		layers[sound].go(delta, maxf(loud.get(sound, SILENT), SILENT))


func stop() -> void:
	for layer: SoundLayer in layers.values():
		layer.stop()


func _look_around(delta: float, camera: Vector3, trees: Callable, shapes: Dictionary) -> void:
	_looks_in -= delta
	if _looks_in > 0.0:
		return
	_looks_in = LOOKS_EVERY
	_tree_away = INF
	# Without a sound for the leaves nobody has to count them.
	if layers["wind_leaves"].has_files():
		for tree: Vector2 in trees.call():
			_tree_away = minf(_tree_away, Vector3(tree.x, camera.y, tree.y).distance_to(camera))
		# A tree is about as high as people see it from, and from far above one hears none.
		_tree_away += maxf(camera.y - LEAVES_REACH, 0.0)
	_roof_away = INF
	for shape: Node3D in shapes.values():
		var house := shape as PlacedModel
		if house != null and WALLS in house.parts():
			var box := house.transform * house.size()
			var nearest := camera.clamp(box.position, box.end)
			_roof_away = minf(_roof_away, nearest.distance_to(camera))


## How loud the wind is, in decibels: as strong as it blows, and stronger high up.
static func wind_at(wind: float, up: float) -> float:
	var strong := clampf(wind + 0.25 * smoothstep(15.0, 80.0, up), 0.0, 1.0)
	return lerpf(WIND_CALM, WIND_LOUDEST, sqrt(strong)) if wind > 0.0 else SILENT


static func gust_at(wind: float, up: float) -> float:
	var much := smoothstep(GUSTS_FROM, 0.8, wind)
	return SILENT if much <= 0.01 else wind_at(wind, up) + GUST + linear_to_db(sqrt(much))


## How loud the sea is so far inland, or out over it when `off` is below 0, and so high up.
static func sea_at(off: float, up: float, wind: float) -> float:
	var near := 1.0 - clampf(maxf(off, 0.0) / SEA_REACH, 0.0, 1.0)
	# From high up one hears it everywhere, but softly.
	near = maxf(near, 0.35 * smoothstep(12.0, 45.0, up))
	near *= 1.0 - smoothstep(SEA_HEIGHT * 0.3, SEA_HEIGHT, up)
	if near <= 0.01:
		return SILENT
	return SEA_LOUDEST + linear_to_db(near * lerpf(0.7, 1.0, clampf(wind, 0.0, 1.0)))


## How loud the leaves are, for a tree so many metres away.
static func leaves_at(wind: float, away: float) -> float:
	var much := (1.0 - clampf(away / LEAVES_REACH, 0.0, 1.0)) * clampf(wind, 0.0, 1.0)
	return SILENT if much <= 0.01 else LEAVES_LOUDEST + linear_to_db(sqrt(much))


static func _crickets_at(model: ViewModel, look: Dictionary, up: float) -> float:
	var is_dry: bool = look.get("rain", 0.0) <= 0.02 and model.weather.get("kind", "") != "storm"
	var is_night: bool = look.get("stars", 0.0) > NIGHT
	var much := 1.0 - clampf(up / CRICKETS_UP, 0.0, 1.0)
	if not is_dry or not is_night or model.date()["season"] != "summer" or much <= 0.01:
		return SILENT
	return CRICKETS_LOUDEST + linear_to_db(sqrt(much))


## How loud it rains on each, from 0 for no rain to 1. All of it together is always the same: what
## falls on a roof doesn't fall on the grass. High up one is over most of it.
static func rain_at(rain: float, up: float, roof: float, off: float) -> Dictionary:
	var much := rain * (1.0 - 0.7 * smoothstep(40.0, 160.0, up))
	if much <= 0.02:
		return {}
	var on_roofs := 0.8 * (1.0 - clampf(roof / ROOF_REACH, 0.0, 1.0))
	var on_water := (1.0 - on_roofs) * (1.0 - smoothstep(0.0, WATER_REACH, off))
	var shares := {
		"rain_roof": on_roofs, "rain_water": on_water, "rain_grass": 1.0 - on_roofs - on_water
	}
	var found := {}
	for sound: String in shares:
		if shares[sound] > 0.01:
			found[sound] = RAIN_LOUDEST + linear_to_db(sqrt(much * shares[sound]))
	return found
