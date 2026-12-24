extends RefCounted
## Fields go back to meadow when the village has more than it needs (#729): after the harvest one
## every other day, and at any time one that nobody has planted for a year. In `crop["bare"]` are
## the days that it has lain bare.

const Calendar := preload("res://calendar.gd")
const Clearing := preload("res://clearing.gd")
const Construction := preload("res://construction.gd")
const Farming := preload("res://farming.gd")
const Place := preload("res://place.gd")
const VillageNeeds := preload("res://village_needs.gd")

const DAYS := Calendar.DAYS_PER_YEAR

## This share of the wood in its fence is still good.
const STILL_GOOD := 0.5


## Once a day, at midnight. Those closest to the well go first, where there's a better use for the
## ground.
static func step(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	var fields := Farming.fields(world)
	var bare := []
	for field: Place in fields:
		if field.crop["state"] != Farming.EMPTY or field.crop["minutes"] > 0.0:
			field.crop.erase("bare")
			continue
		field.crop["bare"] = field.crop.get("bare", 0) + 1
		if field.crop["bare"] >= DAYS and not _has_loose_animals(field, world):
			bare.append(field)
	var most := bare.size()
	if _is_after_the_harvest(world):
		bare = fields.filter(_is_brought_in.bind(world))
		most = 1
	if bare.is_empty():
		return
	var too_many := fields.size() - VillageNeeds.fields_wanted(world)
	var well := world.entities.get("well") as Place
	var middle := Vector2.ZERO if well == null else well.position
	bare.sort_custom(
		func(a: Place, b: Place) -> bool:
			return a.position.distance_to(middle) < b.position.distance_to(middle)
	)
	for field: Place in bare.slice(0, clampi(too_many, 0, most)):
		var wood := int(Construction.kind(field.building)["cost"]["wood"] * STILL_GOOD)
		world.stores.give_back(field, {"wood": wood}, world)
		Clearing.remove(field, world)
		world.happenings.tell(
			"harvest", "They let a field that nobody needed go back to meadow", [], world
		)


## Every other day in autumn.
static func _is_after_the_harvest(world: RefCounted) -> bool:
	var is_autumn: bool = world.calendar.season(world.tick) == Farming.AUTUMN
	return is_autumn and world.calendar.day(world.tick) % 2 == 0


## Whether nothing's left there, or nothing ever grew.
static func _is_brought_in(field: Place, world: RefCounted) -> bool:
	var is_done: bool = field.crop["state"] == Farming.RIPE and field.crop["left"] <= 0
	return (
		(is_done or field.crop["state"] == Farming.EMPTY) and not _has_loose_animals(field, world)
	)


static func _has_loose_animals(field: Place, world: RefCounted) -> bool:
	return world.animals.pens(world).any(
		func(pen: Place) -> bool: return pen.herd.get("loose", {}).get("field", "") == field.id
	)
