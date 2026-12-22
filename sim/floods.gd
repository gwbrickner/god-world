extends RefCounted
## Floods (#345). After long rain the lowest ground goes under water for some days. Fields down
## there lose part of what's on them, and the silt makes their next harvest better. The numbers
## are `flood` in the config.

const Place := preload("res://place.gd")

const NATURE := "nature"
const WET := ["rain", "storm"]
const MINUTES_PER_HOUR := 60
const MINUTES_PER_DAY := 1440

var is_on := true

## The cells that are under water now, and until when.
var cells: Array[int] = []
var until := 0

var _rained: Array[bool] = []  # for each of the last hours, the newest last

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["flood"]
	is_on = _rules["on"]


## Once an hour, after the weather.
func step(world: RefCounted) -> void:
	if not is_on or world.tick % MINUTES_PER_HOUR != 0 or not world.ground.is_made():
		return
	_rained.append(world.weather.kind() in WET)
	if _rained.size() > _rules["within_hours"]:
		_rained.pop_front()
	if not cells.is_empty():
		if world.tick >= until:
			_end(world)
	elif _rained.count(true) >= _rules["rain_hours"]:
		_begin(world)


func _begin(world: RefCounted) -> void:
	cells = world.ground.low_cells(_rules["below"], world)
	_rained.clear()  # the next one takes as much rain again
	if cells.is_empty():
		return
	until = world.tick + int(_rules["days"] * MINUTES_PER_DAY)
	world.ground.set_water(cells, true)
	var hit := 0
	for field: Place in world.farming.fields(world):
		if world.ground.cell_of(field.position) in cells:
			hit += 1
			world.farming.flood(field, _rules["crop_loss"], world)
	var line := "After all the rain, the low ground is under water"
	if hit > 0:
		line += ", and with it %d field%s" % [hit, "" if hit == 1 else "s"]
	world.happenings.tell("flood", line, [], world, {"cause": NATURE})


func _end(world: RefCounted) -> void:
	world.ground.set_water(cells, false)
	cells.clear()
	world.happenings.tell("flood_over", "The water went down again", [], world, {"cause": NATURE})


## What silt does to a harvest, as a share of the usual.
func silt() -> float:
	return _rules["silt"]


func save_state() -> Dictionary:
	return {
		"cells": Array(cells),
		"until": until,
		"rained": "".join(_rained.map(func(one: bool) -> String: return "1" if one else "0")),
	}


func load_state(saved: Dictionary) -> void:
	cells.assign(saved.get("cells", []).map(func(cell: float) -> int: return int(cell)))
	until = int(saved.get("until", 0))
	_rained.assign(Array(saved.get("rained", "").split("", false)).map(_is_one))


static func _is_one(letter: String) -> bool:
	return letter == "1"
