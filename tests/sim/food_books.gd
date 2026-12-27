extends "res://stores.gd"
## Stores that keep books for year.gd: each year, where the food came from and where it went,
## and what happened in the fields (#351). They do exactly what the real ones do.

const DAYS_PER_YEAR := 40

## One for each year: what -> how much.
var years: Array[Dictionary] = []

var day_book: RefCounted = null  # day_book.gd, for the first year

var _world: RefCounted
var _is_spoiling := false
var _states: Dictionary = {}  # field id -> its state yesterday
var _left_over: Dictionary = {}  # field id -> what was still on it yesterday
var _silt: Dictionary = {}  # field id -> the year its silt is for


## Takes over from a world's own stores, before its first tick.
func take_over(world: RefCounted) -> void:
	made.assign(world.stores.made)
	used.assign(world.stores.used)
	has_starting_stock = world.stores.has_starting_stock
	_world = world
	world.stores = self


func _count(what: String, by: float) -> void:
	if years.is_empty():
		years.append({})
	years[-1][what] = snappedf(years[-1].get(what, 0.0) + by, 0.01)


func step(world: RefCounted) -> void:
	_is_spoiling = true
	super(world)
	_is_spoiling = false


func make(villager: Villager, item: String, count: int, source := "") -> void:
	super(villager, item, count, source)
	if item in Items.foods():
		_count("from %s" % ("elsewhere" if source.is_empty() else source), count)
		if day_book != null:
			day_book.came(villager, source, count)


## Only people eat what they hold. What goes out of a store at once is spoiled, eaten by rats, or
## taken by geese.
func use(holder: RefCounted, item: String, count: int) -> int:
	var gone := super(holder, item, count)
	if item == "wood" and gone > 0:
		_count("wood %s" % _what_for(holder), gone)
	if item in Items.foods() and gone > 0:
		var where := "eaten" if holder is Villager else "rats and geese"
		where = "spoiled" if _is_spoiling else where
		_count(where, gone)
		if day_book != null:
			day_book.went(where, gone)
	return gone


## Burned in a hearth, for a building, or for whatever else somebody makes (#727).
func _what_for(holder: RefCounted) -> String:
	if holder is not Villager:
		return "burned"
	for task: Dictionary in [holder.order, holder.task]:
		if task.get("id", "") == "build":
			var site: RefCounted = _world.entities.get(task["target"])
			return "for a %s" % ("home" if site == null else site.building)
	return "for %s" % holder.task.get("id", "something else")


## What stands in the forest when the year ends.
func _count_trees(world: RefCounted) -> void:
	for number: int in world.wilds.things:
		if world.wilds.is_tree(number):
			var thing: Array = world.wilds.things[number]
			_count("trees %s" % world.wilds.kind_of(number)["sizes"][thing[3]]["id"], 1)


## At midnight, after the fields' own step.
func end_day(world: RefCounted) -> void:
	for field: Place in world.farming.fields(world):
		var state: String = field.crop["state"]
		if state != _states.get(field.id, "empty"):
			_count("fields %s" % state, 1)
			if state == "ripe":
				_count("ripe food", field.crop["left"])
				_count("tended days", field.crop["tended"])
			elif state == "empty" and _states[field.id] == "ripe":
				_count("fields not brought in whole", int(_left_over.get(field.id, 0) > 0))
		_states[field.id] = state
		_left_over[field.id] = field.crop.get("left", 0)
		if "silt_year" in field and field.silt_year != _silt.get(field.id, 0):
			_silt[field.id] = field.silt_year
			_count("fields flooded", 1)
	var farmers := 0
	for villager: Villager in world.entities_of("villager"):
		farmers += int(villager.job == "farmer")
	_count("farmer days", farmers)
	if world.calendar.days_elapsed(world.tick) % DAYS_PER_YEAR == 0:
		_count_trees(world)
		years.append({})
