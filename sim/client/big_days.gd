extends Node3D
## The village's big days as the app shows them (#470). On the evening after a funeral everybody
## who was there kneels at the shore and sets a lantern boat on the water. Where a boat is comes
## from the minutes since the first one alone, so it's the same on every device.

const Crowd := preload("res://client/crowd.gd")
const Hills := preload("res://client/hills.gd")
const LanternBoats := preload("res://client/look/lantern_boats.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Person := preload("res://client/person.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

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

var _library: ModelLibrary
var _boats: LanternBoats
var _drawn := []  # the evening that the boats are for, and the land that they were laid out on


func use_library(library: ModelLibrary) -> void:
	_library = library
	_drawn = [null]  # everything is made again


## Once a frame, before the crowd: it gets told where people kneel.
func go(model: ViewModel, crowd: Crowd) -> void:
	var evening := model.lantern_boats
	var now := [model.world_id, evening.get("since_tick", 0), model.hills.version, model.visit]
	# Without a shore there's no water, and until people are drawn nobody knows their colours.
	if evening.is_empty() or model.hills.is_flat() or crowd.bodies.is_empty():
		now = []
	if now != _drawn:
		_drawn = now
		_clear(crowd)
		if not now.is_empty():
			_set_out(evening, model, crowd)
	if _boats != null:
		_boats.go(_tick_now(model) - evening["since_tick"])


## With the way from one snapshot to the next, or the boats would jump once a minute.
static func _tick_now(model: ViewModel) -> float:
	return model.tick - model.seconds_left() / model.seconds_per_tick()


func _clear(crowd: Crowd) -> void:
	if _boats != null:
		_boats.queue_free()
	_boats = null
	crowd.kneel_at({})


func _set_out(evening: Dictionary, model: ViewModel, crowd: Crowd) -> void:
	var middle := Vector2(evening["x"], evening["z"])
	var out := middle.normalized()
	var by: Array = evening["by"]
	var spots := LanternBoats.along_the_shore(
		middle, out, by.size(), model.hills.height_at, Hills.SEA_LEVEL
	)
	var bands := by.map(func(id: String) -> String: return _band_of(id, crowd))
	var key := "%s %d" % [model.world_id, evening["since_tick"]]
	var materials := _library.materials()
	_boats = LanternBoats.new(_library.model_set(), materials.palette, spots, out, bands, key)
	add_child(_boats)
	var places := {}
	for i in mini(spots.size(), by.size()):
		var stand := Workplaces.Stand.new()
		stand.at = Vector2(spots[i][0].x, spots[i][0].z)
		stand.level = spots[i][0].y
		stand.facing = atan2(out.x, out.y)
		places[by[i]] = stand
	crowd.kneel_at(places)


static func _band_of(id: String, crowd: Crowd) -> String:
	var person := crowd.bodies.get(id) as Person
	return BANDS.get(person.who.get("family", ""), "yellow") if person != null else "yellow"
