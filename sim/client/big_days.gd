extends Node3D
## The village's big days as the app shows them (#470). For a wedding there's an arch by the
## well, with benches and garlands, and for a funeral flowers and candles around the grave. On the
## evening after it, everybody who was there kneels at the shore and sets a lantern boat on the
## water. Where a boat is comes from the minutes since the first one alone, so it's the same on
## every device.

const Crowd := preload("res://client/crowd.gd")
const DaysAfter := preload("res://client/days_after.gd")
const Feast := preload("res://client/feast.gd")
const Hills := preload("res://client/hills.gd")
const LanternBoats := preload("res://client/look/lantern_boats.gd")
const Looks := preload("res://client/looks.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

const CELEBRATE := "celebrate"
const SHORE_ROOM := 6.0

## The band around a boat has their family's colour, or the nearest one that there is.
const BANDS := {
	"clothes_warm": "red",
	"orange": "red",
	"clothes_cool": "blue",
	"stone": "blue",
	"lamplight": "yellow",
	"snow": "yellow",
	"green": "green",
}

## What's built on the island. Nothing comes out where something stands already.
var built: Array[Rect2] = []
var sea_is_down := 0.0  # at low tide, in metres
## What no string of flags may go through: () -> Array[AABB].
var in_the_way := func() -> Array[AABB]: return [] as Array[AABB]
## Whether that's known yet. In the first frame it isn't.
var knows_what_is_built := false

var _library: ModelLibrary
var _boats: LanternBoats
var _boats_from := 0.0  # how far the sea was down when they set out
var _days_after := DaysAfter.new()
var _feast: Feast
var _feast_for := []  # the day that it's for
var _seated := []  # who has a place there
var _quiet_visit := -1  # the connection in which there was a day without anything
var _drawn := []  # the evening that the boats are for, and the land that they were laid out on


func _init() -> void:
	add_child(_days_after)


func use_library(library: ModelLibrary) -> void:
	_library = library
	_days_after.use_library(library)
	_drawn = [null]  # everything is made again
	_feast_for = [null]


## Once a frame, before the crowd: it gets told where people have their places. `shapes` is what's
## drawn for each place.
func go(model: ViewModel, crowd: Crowd, shapes: Dictionary) -> void:
	_days_after.band_of = _band_of.bind(model)
	_days_after.in_the_way = in_the_way
	_days_after.go(model, shapes)
	_go_to_the_shore(model, crowd)
	_celebrate(model, crowd)


## Whether something at that spot would stand in the way of a wedding or a funeral.
func covers(spot: Vector2) -> bool:
	return _feast != null and _feast.covers(spot)


func _celebrate(model: ViewModel, crowd: Crowd) -> void:
	var now := []
	if not model.wedding.is_empty():
		now = [Feast.WEDDING, model.wedding["place"], model.wedding["start_tick"]]
	elif not model.funeral.is_empty():
		now = [Feast.FUNERAL, model.funeral["villager_id"], model.funeral["until_tick"]]
		# The graves come in a message of their own, maybe a moment later.
		now.append(model.graves.any(func(grave: Dictionary) -> bool: return grave["id"] == now[1]))
	if now.is_empty():
		_quiet_visit = model.visit
	var can_begin := knows_what_is_built and _library.people() != null
	if now != _feast_for and (can_begin or now.is_empty()):
		_feast_for = now
		_seated = [null]  # the couple has its place also before the first guest comes
		if _feast != null:
			_feast.take_down(model.is_fast())
			_feast = null
			crowd.gather_at({})
		if not now.is_empty():
			_put_up(now[0], now[1], model)
	if _feast == null or not _feast.is_wedding():
		return
	var couple: Array = model.wedding["villager_ids"]
	var guests := model.villagers.keys().filter(
		func(id: String) -> bool: return model.villagers[id].doing == CELEBRATE and id not in couple
	)
	if _seated != guests:
		_seated = guests
		crowd.gather_at(_feast.places(couple, guests))


func _put_up(day: String, where: String, model: ViewModel) -> void:
	var spots: Array = model.places if day == Feast.WEDDING else model.graves
	var found := spots.filter(func(one: Dictionary) -> bool: return one["id"] == where)
	if found.is_empty():
		return
	var middle := Vector2(found[0]["x"], found[0]["z"])
	var turn := 0.0
	if day == Feast.WEDDING:
		var wedding := Feast.wedding_for(middle, _is_free.bind(model))
		if wedding.is_empty():
			return  # it's a wedding all the same, just with nothing in anybody's way
		day = wedding[0]
		turn = wedding[1]
	var is_there_already := _quiet_visit != model.visit or model.is_fast()
	var on_ground := model.on_ground(middle)
	_feast = Feast.new(day, _library, on_ground, model.hills.height_at, turn, is_there_already)
	add_child(_feast)


func _is_free(spot: Vector2, model: ViewModel) -> bool:
	return (
		spot.length() < model.island_radius - SHORE_ROOM
		and not model.hills.is_wet(spot)
		and not built.any(func(area: Rect2) -> bool: return area.has_point(spot))
	)


func _go_to_the_shore(model: ViewModel, crowd: Crowd) -> void:
	var evening := model.lantern_boats
	var now := [model.world_id, evening.get("since_tick", 0), model.hills.version, model.visit]
	now.append(model.family_numbers)  # they may come a moment later
	# Without a shore there's no water, and until people are drawn nobody knows their colours.
	if evening.is_empty() or model.hills.is_flat() or crowd.bodies.is_empty():
		now = []
	if now != _drawn:
		_drawn = now
		_clear(crowd)
		if not now.is_empty():
			_set_out(evening, model, crowd)
	if _boats != null:
		_boats.position.y = _boats_from - sea_is_down
		_boats.go(_tick_now(model) - evening["since_tick"])


## With the way from one snapshot to the next, or the boats would jump once a minute.
static func _tick_now(model: ViewModel) -> float:
	return model.tick - model.seconds_left() / model.seconds_per_tick()


func _clear(crowd: Crowd) -> void:
	if _boats != null:
		_boats.queue_free()
	_boats = null
	crowd.gather_at({})


func _set_out(evening: Dictionary, model: ViewModel, crowd: Crowd) -> void:
	var middle := Vector2(evening["x"], evening["z"])
	var out := middle.normalized()
	var by: Array = evening["by"]
	var spots := LanternBoats.along_the_shore(
		middle, out, by.size(), model.hills.height_at, Hills.SEA_LEVEL - sea_is_down
	)
	var bands := by.map(func(id: String) -> String: return _band_of(id, model))
	var key := "%s %d" % [model.world_id, evening["since_tick"]]
	var materials := _library.materials()
	_boats_from = sea_is_down
	_boats = LanternBoats.new(_library.model_set(), materials.palette, spots, out, bands, key)
	add_child(_boats)
	var places := {}
	for i in mini(spots.size(), by.size()):
		var stand := Workplaces.Stand.new()
		stand.at = Vector2(spots[i][0].x, spots[i][0].z)
		stand.level = spots[i][0].y
		stand.facing = atan2(out.x, out.y)
		places[by[i]] = stand
	crowd.gather_at(places)


## By their family alone, so it's the same as on their clothes, also for somebody who isn't drawn.
static func _band_of(id: String, model: ViewModel) -> String:
	var family: String = model.people.get(id, {}).get("family", "")
	if id in model.villagers:
		family = model.villagers[id].family
	return BANDS.get(Looks.colour_of(family, model), "yellow")
