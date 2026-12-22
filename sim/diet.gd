extends RefCounted
## Where food came from, and what that does to those who eat it (decision 0046, #317). Food is
## one item, but every store and pair of hands keeps how many baskets are of each source, like
## "fish" or "berries". Food from before that was kept, or from a world's start, has none.
##
## A diet is what someone ate per source over the last `days`: "poor" if most of it was one
## thing, "varied" if it was several. The numbers are `diet` in the config.

const Villager := preload("res://villager.gd")

const POOR := "poor"
const VARIED := "varied"

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["diet"]


## The source of the next basket out of `total`, of which `sources` are known: the one there's
## most of, so that a mixed store makes mixed meals. "" if it isn't known.
static func next_source(sources: Dictionary, total: int) -> String:
	var best := ""
	var most := total
	for source: String in sources:
		most -= sources[source]
	for source: String in sources:
		var is_first: bool = sources[source] == most and (best.is_empty() or source < best)
		if sources[source] > most or is_first:
			best = source
			most = sources[source]
	return best


## Takes the sources of `count` baskets out of `total`, and returns how many are of each.
static func take(sources: Dictionary, total: int, count: int) -> Dictionary:
	var taken := {}
	for i in count:
		var source := next_source(sources, total - i)
		if not source.is_empty():
			add(sources, source, -1)
			add(taken, source, 1)
	return taken


static func add(sources: Dictionary, source: String, count: int) -> void:
	sources[source] = sources.get(source, 0) + count
	if sources[source] == 0:
		sources.erase(source)


## Someone starts on a basket.
func ate(villager: Villager, source: String, world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	villager.diet = villager.diet.filter(
		func(row: Array) -> bool: return row[0] > today - int(_rules["days"])
	)
	if source.is_empty():
		return
	for row: Array in villager.diet:
		if row[0] == today and row[1] == source:
			row[2] += 1
			return
	villager.diet.append([today, source, 1])


## Source -> baskets, over the last days.
func eaten(villager: Villager, world: RefCounted) -> Dictionary:
	var first: int = world.calendar.days_elapsed(world.tick) - int(_rules["days"]) + 1
	var by_source := {}
	for row: Array in villager.diet:
		if row[0] >= first:
			by_source[row[1]] = by_source.get(row[1], 0) + row[2]
	return by_source


## POOR, VARIED, or "" for anything in between or not known well enough.
func kind_of(villager: Villager, world: RefCounted) -> String:
	var by_source := eaten(villager, world)
	var total := 0
	for source: String in by_source:
		total += by_source[source]
	if total < _rules["min_baskets"]:
		return ""
	var counts := by_source.values()
	if counts.max() >= _rules["poor_share"] * total:
		return POOR
	var real_ones := counts.filter(
		func(count: int) -> bool: return count >= _rules["varied_share"] * total
	)
	return VARIED if real_ones.size() >= _rules["varied_sources"] else ""
