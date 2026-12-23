extends Node3D
## What one still sees days after a wedding or a funeral (#470), also from above: flags from house
## to house, a garland over the couple's door that gets fuller every year they're married, and
## flowers on a new grave. It all comes from the village's history, so nobody has to send it.

const BigDay := preload("res://client/look/big_days.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const DAY := 1440
## So many days flags hang, and flowers lie on a grave. Placeholders.
const FLAG_DAYS := 3
const FLOWER_DAYS := 4
## A flag costs little, but there are many on a string: at most so many strings, of this length.
const STRINGS := 4
const LENGTHS := Vector2(4.0, 10.0)
const EACH_HOUSE := 2
const FLAGS_HIGH := 2.6
const SLACK := 0.4
## The garland over a door: how high, how wide to each side, and at most so many of them.
const DOOR_HIGH := 1.95
const DOOR_WIDE := 0.75
const IN_FRONT := 0.12
const FULLEST := 4
const FLOWERS := "bouquet"

var _library: ModelLibrary
var _shown := []
var _data: Dictionary  # big_days.json


func use_library(library: ModelLibrary) -> void:
	_library = library
	_shown = []


## Once a frame. `shapes` is what's drawn for each place.
func go(model: ViewModel, shapes: Dictionary) -> void:
	if model.history.is_empty() and _shown.is_empty() or _library.people() == null:
		return
	var living := {}
	for id: String in model.homes:
		living[id] = model.homes[id].get("residents", [])
	var now := [
		model.world_id, model.history.size(), model.tick / DAY, model.static_version, living
	]
	now.append_array([model.hills.version, model.hills.settled, model.graves, model.funeral])
	if now == _shown:
		return
	_shown = now
	for old in get_children():
		old.queue_free()
	var weddings := _newest("wedding", model)
	var homes := homes_of(weddings.keys(), living)
	for pair: Array in homes:
		if homes[pair] in shapes:
			var years: int = year_in(model.time_text) - year_in(weddings[pair]["date"])
			_decorate(shapes[homes[pair]] as PlacedModel, years)
	var is_lately := func(pair: Array) -> bool:
		return model.tick - weddings[pair]["tick"] < FLAG_DAYS * DAY
	if weddings.keys().any(is_lately):
		_hang_flags(shapes)
	_lay_flowers(_newest("death", model), model)


## The newest entry of a kind in the history, by who it's about.
static func _newest(kind: String, model: ViewModel) -> Dictionary:
	var found := {}
	for entry: Dictionary in model.history:
		var who: Array = entry["villager_ids"].duplicate()
		who.sort()
		if entry["kind"] == kind and entry["tick"] >= found.get(who, entry)["tick"]:
			found[who] = entry
	return found


## The year in "spring day 2, year 1, 12:00", or 1.
static func year_in(date: String) -> int:
	if "year " not in date:
		return 1
	# Only up to the comma: to_int() would take the digits of the clock along.
	return maxi(date.get_slice("year ", 1).get_slice(",", 0).to_int(), 1)


## Where each of the couples lives together: couple -> house. Whoever lost the other one, or
## moved out, has none.
static func homes_of(couples: Array, living: Dictionary) -> Dictionary:
	var found := {}
	for couple: Array in couples:
		for house: String in living:
			if (
				couple.size() == 2
				and couple.all(func(id: String) -> bool: return id in living[house])
			):
				found[couple] = house
	return found


func _decorate(house: PlacedModel, years: int) -> void:
	var door := house.door() if house != null else null
	if door == null:
		return
	var at := door.position + Vector3(0.0, DOOR_HIGH, -IN_FRONT)
	for i in clampi(years + 1, 1, FULLEST):
		var side := Vector3(DOOR_WIDE + 0.06 * i, 0.03 * i, 0.0)
		var from := house.transform * (at + Vector3(-side.x, side.y, 0.0))
		var to := house.transform * (at + side)
		BigDay.hang(_library.model_set(), self, "garland", from, to, 0.08 + 0.11 * i)


## From wall to wall, where the houses are close and none stands in between.
func _hang_flags(shapes: Dictionary) -> void:
	var houses: Array[PlacedModel] = []
	for shape: Node3D in shapes.values():
		if shape is PlacedModel and (shape as PlacedModel).door() != null:
			houses.append(shape)
	for string: Array in strings_between(houses.map(_room_of)):
		var ends: Array[Vector3] = []
		for k in 2:
			var up := houses[string[k]].position.y + FLAGS_HIGH
			ends.append(Vector3(string[2 + k].x, up, string[2 + k].y))
		BigDay.hang(_library.model_set(), self, "pennants", ends[0], ends[1], SLACK)


static func _room_of(house: PlacedModel) -> Rect2:
	var box := house.transform * house.walls()
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## The shortest strings between these houses, each as [a house, another, where it begins, where it
## ends].
static func strings_between(rooms: Array) -> Array:
	var all := []
	for i in rooms.size():
		for k in range(i + 1, rooms.size()):
			var from := _edge(rooms[i], rooms[k].get_center())
			var to := _edge(rooms[k], rooms[i].get_center())
			var length := from.distance_to(to)
			if length >= LENGTHS.x and length <= LENGTHS.y:
				all.append([i, k, from, to])
	all.sort_custom(
		func(one: Array, other: Array) -> bool:
			return one[2].distance_to(one[3]) < other[2].distance_to(other[3])
	)
	var found := []
	var used := {}
	for one: Array in all:
		var is_full: bool = found.size() == STRINGS or used.get(one[0], 0) == EACH_HOUSE
		if is_full or used.get(one[1], 0) == EACH_HOUSE or _is_crossed(one, rooms):
			continue
		found.append(one)
		for k in 2:
			used[one[k]] = used.get(one[k], 0) + 1
	return found


## Where the line from the middle of a house to a spot goes through its wall.
static func _edge(room: Rect2, to: Vector2) -> Vector2:
	var way := to - room.get_center()
	var half := room.size / 2.0
	var share := minf(
		INF if is_zero_approx(way.x) else half.x / absf(way.x),
		INF if is_zero_approx(way.y) else half.y / absf(way.y)
	)
	return room.get_center() + way * minf(share, 1.0)


static func _is_crossed(string: Array, rooms: Array) -> bool:
	for i in rooms.size():
		if i in [string[0], string[1]]:
			continue
		for step in 9:
			if rooms[i].has_point(string[2].lerp(string[3], step / 8.0)):
				return true
	return false


## The same flowers in the same places as at the funeral, for some days.
func _lay_flowers(deaths: Dictionary, model: ViewModel) -> void:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(BigDay.FILE))
	for grave: Dictionary in model.graves:
		var death: Dictionary = deaths.get([grave["id"]], {})
		if death.is_empty() or model.tick - death["tick"] >= FLOWER_DAYS * DAY:
			continue
		if model.funeral.get("villager_id", "") == grave["id"]:
			continue  # they're there already
		for thing: Array in _data["funeral"]["things"]:
			if thing[0] == FLOWERS:
				var at := Vector2(grave["x"] + thing[1][0], grave["z"] + thing[1][1])
				_library.model_set().place(self, FLOWERS, model.on_ground(at), thing[2])
