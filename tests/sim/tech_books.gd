extends RefCounted
## For the long village runs: when each tech is learned (#439). There's no model in them, so
## every idea that a scholar would be asked for counts as one that leads nowhere new, which earns
## `scholar_points`. With the real model some earn more (`idea_points`), so this is rather slow.

const MINUTES_PER_YEAR := 40 * 1440.0

## For each year: job or action -> hours, how many ideas, and need -> the share of the hours in
## which it was pressing. With these, costs can be tried out without a village.
var years := []


func _init(world: RefCounted) -> void:
	world.idea_due.connect(_on_idea)
	world.minute_passed.connect(_on_minute)


func _on_idea(world: RefCounted, _who: RefCounted) -> void:
	world.techs.add_scholar_points(world)
	_year(world)["ideas"] += 1


## In the last minute before techs.gd turns the hour's work into points.
func _on_minute(world: RefCounted) -> void:
	if world.tick % 60 != 59:
		return
	var year := _year(world)
	for doing: String in world.techs._minutes:
		var minutes := 0
		for count: int in world.techs._minutes[doing].values():
			minutes += count
		year["hours"][doing] = year["hours"].get(doing, 0.0) + minutes / 59.0
	for need: String in world.techs.pressing_needs(world):
		year["needs"][need] = year["needs"].get(need, 0) + 1


func _year(world: RefCounted) -> Dictionary:
	var number := int(world.tick / MINUTES_PER_YEAR)
	while years.size() <= number:
		years.append({"hours": {}, "ideas": 0, "needs": {}})
	return years[number]


## id -> in which year, as in 3.2.
static func learned(world: RefCounted) -> Dictionary:
	var found := {}
	for id: String in world.techs.known:
		found[id] = snappedf(world.techs.known[id] / MINUTES_PER_YEAR, 0.1)
	return found


## id -> how much of its cost the ones have that they're still at.
static func under_way(world: RefCounted) -> Dictionary:
	var found := {}
	for id: String in world.techs.learnable():
		found[id] = snappedf(world.techs._share_done(id), 0.01)
	return found
