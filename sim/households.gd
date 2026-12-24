extends RefCounted
## Who lives where (decision 0040). Houses have beds, and a married couple moves in together,
## with the children who still live with them. Where there's no room, they ask their god for
## a house. A couple in one house already is left alone. Nothing here needs saving.

const Construction := preload("res://construction.gd")
const Crafting := preload("res://crafting.gd")
const Families := preload("res://families.gd")
const Jobs := preload("res://jobs.gd")
const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Relationships := preload("res://relationships.gd")
const Villager := preload("res://villager.gd")

const HOUSE := "house"
const MINUTES_PER_HOUR := 60


## Every finished house, in the order they came to be.
static func houses(world: RefCounted) -> Array:
	return world.entities_of("place").filter(
		func(place: Place) -> bool:
			return "sleep" in place.provides and place.is_built() and place.shelter.is_empty()
	)


static func residents(house: Place, world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.house == house.id
	)


## As `houses` in a snapshot.
static func describe(world: RefCounted) -> Array:
	return (houses(world) + world.ruins.all(world)).map(
		func(house: Place) -> Dictionary:
			var ids := residents(house, world).map(func(v: Villager) -> String: return v.id)
			var about := {
				"place": house.id,
				"beds": Families.beds_in(house) if "sleep" in house.provides else 0,
				"residents": ids,
				"hearth": world.light.is_hearth_lit(house, world),
				"lamp": Light.is_lamp_lit(house, world),
				"food": house.stock.get("food", 0),
			}
			if house.empty_days > 0:
				about["decay"] = world.ruins.share(house)
			if world.tick < house.torn_until:
				about["torn"] = true
			var is_withheld := func(v: Villager) -> bool: return world.tick < v.withheld_until
			if residents(house, world).any(is_withheld):
				about["turned_away"] = true
			var rebuilding: Dictionary = world.rebuilding.describe(house)
			return about if rebuilding.is_empty() else about.merged({"rebuilding": rebuilding})
	)


## Every married couple, as [Villager, Villager].
static func couples(world: RefCounted) -> Array:
	var found := []
	for row: Array in world.relationships.save_stage_rows():
		if row[2] == Relationships.MARRIED:
			found.append([world.entities[row[0]], world.entities[row[1]]])
	return found


## Once a game hour: moves couples in together where there's room by now. A couple without a
## house asks for one on some mornings, so that a "no" isn't followed by the same question
## right away.
static func step(world: RefCounted) -> void:
	if world.tick % MINUTES_PER_HOUR != 0:
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	var is_new_day: bool = world.calendar.days_elapsed(world.tick - MINUTES_PER_HOUR) != today
	for couple: Array in couples(world):
		var turn: int = (couple[0].id + couple[1].id).hash() + today
		var asks: bool = is_new_day and turn % world.requests.expire_days == 0
		move_in(couple[0], couple[1], asks, world)
		if is_new_day:
			_make_room(couple[0], couple[1], world)


## Finds the two a house, if they don't share one yet. If there's none, `asks` says whether
## they ask for one.
static func move_in(a: Villager, b: Villager, asks: bool, world: RefCounted) -> void:
	if a.house == b.house:
		return
	var movers := [a, b]
	for child: Villager in world.entities_of("villager"):
		var is_theirs := a.id in child.parents or b.id in child.parents
		if is_theirs and child.house in [a.house, b.house]:
			if world.ageing.stage_of(child) == "child":
				movers.append(child)
	var house := _house_for(movers, world)
	if house == null:
		if asks:
			world.requests.ask_for_house(a, b, world)
		return
	for mover: Villager in movers:
		mover.house = house.id
	world.moved_in.emit(world, a, b, house)


## A couple in a full house can't have a child there. If another house has room for them and one
## more, they move, with their children who are still small. Whoever is grown up stays.
static func _make_room(a: Villager, b: Villager, world: RefCounted) -> void:
	if a.house != b.house or not world.births.are_young_enough(a, b):
		return
	if world.births.free_beds(world.entities[a.house], world) > 0:
		return
	var movers := [a, b]
	for child: Villager in residents(world.entities[a.house], world):
		var is_theirs := a.id in child.parents or b.id in child.parents
		if is_theirs and world.ageing.stage_of(child) == "child":
			movers.append(child)
	for house: Place in houses(world):
		if world.births.free_beds(house, world) > movers.size():
			for mover: Villager in movers:
				mover.house = house.id
			world.moved_in.emit(world, a, b, house)
			return


## A house that one of the couple lives in comes first. Otherwise it's the one with room
## that's nearest to where they work.
static func _house_for(movers: Array, world: RefCounted) -> Place:
	var with_room := houses(world).filter(
		func(house: Place) -> bool:
			var others := residents(house, world).filter(
				func(villager: Villager) -> bool: return villager not in movers
			)
			return Families.beds_in(house) - others.size() >= movers.size()
	)
	var best: Place = null
	var best_rank := []
	for house: Place in with_room:
		var is_theirs: bool = house.id in [movers[0].house, movers[1].house]
		var way := _way_to_work(movers[0], house, world) + _way_to_work(movers[1], house, world)
		var rank := [not is_theirs, way, house.id]
		if best == null or rank < best_rank:
			best = house
			best_rank = rank
	return best


## In meters, to the nearest spot for their job. 0 without a job that has a place.
static func _way_to_work(villager: Villager, house: Place, world: RefCounted) -> float:
	var spots := []
	for recipe: String in Jobs.recipes(villager.job):
		spots.append_array(Crafting.shops(recipe, world))
	for place: Place in world.entities_of("place"):
		if place.resource.get("item") in Jobs.items(villager.job):
			spots.append(place)
	var shortest := INF
	for spot: Place in spots:
		shortest = minf(shortest, house.position.distance_to(spot.position))
	return shortest if is_finite(shortest) else 0.0
