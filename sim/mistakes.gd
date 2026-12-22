extends RefCounted
## The village's big failures (#342, decision 0046): a ruined harvest, a building stopped halfway,
## a store lost to rats. After the third they put up a monument near the well, with a line for
## each. The numbers are `mistakes` in the config.

const Place := preload("res://place.gd")

const MONUMENT := "monument"

var is_on := true

## {tick, text}, oldest first.
var lines: Array[Dictionary] = []

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["mistakes"]
	is_on = _rules["on"]


func add(text: String, world: RefCounted) -> void:
	if not is_on:
		return
	lines.append({"tick": world.tick, "text": text})
	if lines.size() > _rules["most_lines"]:
		lines.pop_front()
	world.happenings.tell("mistake", text, [], world)


## `share` of what the ripe fields should have given.
func harvested(share: float, world: RefCounted) -> void:
	if share < _rules["harvest_below"]:
		add("The harvest of year %d was ruined" % world.calendar.year(world.tick), world)


## A building was stopped when so much of it was done, 0 to 1.
func stopped(site: Place, done: float, world: RefCounted) -> void:
	if done > _rules["stopped_from"]:
		add("The %s was never finished" % site.label.to_lower(), world)


## The rats ate this much more in a store.
func rats_ate(store: Place, count: int, world: RefCounted) -> void:
	var before := store.lost_to_rats
	store.lost_to_rats += count
	if before < _rules["rats_ate"] and store.lost_to_rats >= _rules["rats_ate"]:
		var name := store.label.to_lower().trim_prefix("the ")
		add("The rats ruined the food in the %s" % name, world)


## Whether it's time for the monument, and it isn't there or going up yet.
func wants_monument(world: RefCounted) -> bool:
	if not is_on or lines.size() < _rules["monument_after"]:
		return false
	return not world.entities_of("place").any(
		func(place: Place) -> bool: return place.building == MONUMENT
	)


## For clients, with dates.
func describe(world: RefCounted) -> Array:
	return lines.map(
		func(one: Dictionary) -> Dictionary:
			return {"date": world.calendar.date_text(one["tick"]), "text": one["text"]}
	)


func save_rows() -> Array:
	return lines.duplicate(true)


func load_rows(rows: Array) -> void:
	lines.clear()
	for row: Dictionary in rows:
		lines.append(row.merged({"tick": int(row["tick"])}, true))
