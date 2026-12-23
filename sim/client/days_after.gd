extends Node3D
## What one still sees days after a wedding or a funeral (#470), also from above: flags over the
## square, a garland round the couple's door that gets fuller every year they're married, and
## flowers on a new grave. It all comes from the village's history, so nobody has to send it. The
## flags and the garland are the artist's (look/wedding_flags.gd).

const BigDay := preload("res://client/look/big_days.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")
const WeddingFlags := preload("res://client/look/wedding_flags.gd")

const DAY := 1440
## So many days flags hang, and flowers lie on a grave.
const FLAG_DAYS := 3
const FLOWER_DAYS := 4
## How long it takes to put up all the strings, one by one, or to take them down, in seconds.
const HANGS_UP_IN := 9.0
const WELL := "well"
const GARLAND := "DoorGarland"  # as WeddingFlags calls it
const FLOWERS := "bouquet"

## The colour of somebody's flags: (villager id) -> String. And what no string may go through:
## () -> Array[AABB].
var band_of := func(_id: String) -> String: return BigDay.COLOURS[0]
var in_the_way := func() -> Array[AABB]: return [] as Array[AABB]

var _library: ModelLibrary
var _shown := []
var _data: Dictionary  # big_days.json
var _flowers: Array[Node3D] = []
var _flags: WeddingFlags
var _flags_for := []  # the wedding, the houses and the land that they were hung up for
var _share := 0.0  # how many of the strings hang, from 0 to 1
var _visit := -1  # the connection that it was all looked at for


func use_library(library: ModelLibrary) -> void:
	_library = library
	_shown = []
	_flags_for = [null]


func _process(delta: float) -> void:
	if _flags == null:
		return
	var goal := float(not _flags_for.is_empty())
	if _share != goal:
		_share = move_toward(_share, goal, delta / HANGS_UP_IN)
		_flags.show_share(_share)
	if _share == 0.0 and goal == 0.0:
		_flags.queue_free()
		_flags = null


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
	now.append_array([model.wedding, model.family_numbers])
	if now == _shown:
		return
	_shown = now
	var weddings := _newest("wedding", model)
	var deaths := _newest("death", model)
	_decorate(years_at(living, weddings, deaths, year_in(model.time_text)), shapes)
	_hang_flags(_latest(weddings, model), model, shapes)
	_lay_flowers(deaths, model)
	_visit = model.visit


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


## For how many years the couple in each house has been married, by house. `living` is who lives
## where. When one of them has died it's the years until that, for as long as the other one lives
## there. Whoever marries again only has the newer wedding.
static func years_at(
	living: Dictionary, weddings: Dictionary, deaths: Dictionary, year: int
) -> Dictionary:
	var found := {}
	for house: String in living:
		for id: String in living[house]:
			var couple := _last_wedding_of(id, weddings)
			if couple.is_empty():
				continue
			var other: String = couple[0] if couple[1] == id else couple[1]
			var until := year
			if [other] in deaths:
				until = year_in(deaths[[other]]["date"])
			elif other not in living[house]:
				continue  # they've moved apart
			var years := maxi(until - year_in(weddings[couple]["date"]), 0)
			found[house] = maxi(years, found.get(house, 0))
	return found


static func _last_wedding_of(id: String, weddings: Dictionary) -> Array:
	var found := []
	for couple: Array in weddings:
		if id in couple and couple.size() == 2:
			if found.is_empty() or weddings[couple]["tick"] > weddings[found]["tick"]:
				found = couple
	return found


## Round these doors, and no other one.
func _decorate(years: Dictionary, shapes: Dictionary) -> void:
	for id: String in shapes:
		var house := shapes[id] as PlacedModel
		if house == null:
			continue
		if id in years:
			WeddingFlags.garland(_library.model_set(), house, years[id])
			continue
		var old := house.find_child(GARLAND, true, false)
		if old != null:
			old.get_parent().remove_child(old)
			old.queue_free()


## The couple that got married last, if that's only some days ago. While somebody else gets
## married the square is needed for that.
static func _latest(weddings: Dictionary, model: ViewModel) -> Array:
	var found := []
	var newest := model.tick - FLAG_DAYS * DAY
	for pair: Array in weddings:
		if weddings[pair]["tick"] > newest and model.wedding.is_empty():
			newest = weddings[pair]["tick"]
			found = pair
	return found


## Finding the places takes a moment, so it's only done again when the couple, a house or the land
## is another one.
func _hang_flags(couple: Array, model: ViewModel, shapes: Dictionary) -> void:
	var houses: Array[Node3D] = []
	for shape: Node3D in shapes.values():
		if shape is PlacedModel and (shape as PlacedModel).door() != null:
			houses.append(shape)
	var now := []
	if not couple.is_empty() and shapes.get(WELL) is PlacedModel:
		now = [couple, houses, model.hills.version, model.hills.settled]
		now.append(colours_for(couple, band_of))
	if now == _flags_for:
		return
	var is_other_couple: bool = now.is_empty() or _flags_for.is_empty() or now[0] != _flags_for[0]
	_flags_for = now
	if now.is_empty():
		return  # they come down one by one
	if _flags != null:
		_flags.queue_free()
	var boxes: Array[AABB] = in_the_way.call()
	var colours: Array = now[4]
	_flags = WeddingFlags.new(
		_library.model_set(), shapes[WELL], houses, boxes, model.hills.height_at, colours
	)
	add_child(_flags)
	if _visit != model.visit or model.is_fast():
		_share = 1.0  # they hung there already
	elif is_other_couple:
		_share = 0.0
	_flags.show_share(_share)


## The colours of both families, and another one for the second when it's the same.
static func colours_for(couple: Array, band: Callable) -> Array:
	var first: String = band.call(couple[0])
	var second: String = band.call(couple[1])
	if first == second:
		second = BigDay.COLOURS[(BigDay.COLOURS.find(first) + 1) % BigDay.COLOURS.size()]
	return [first, second]


## The same flowers in the same places as at the funeral, for some days.
func _lay_flowers(deaths: Dictionary, model: ViewModel) -> void:
	for old in _flowers:
		old.queue_free()
	_flowers.clear()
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
				var models := _library.model_set()
				_flowers.append(models.place(self, FLOWERS, model.on_ground(at), thing[2]))
