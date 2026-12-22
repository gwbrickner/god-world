extends RefCounted
## What the village lacks, as facts for a villager who may ask their god for a
## building (#229). Simple rules and only true lines: whether to ask is up to the
## villager. Each is about one of the buildings they can ask for.

const Construction := preload("res://construction.gd")
const Crafting := preload("res://crafting.gd")
const Farming := preload("res://farming.gd")
const Items := preload("res://items.gd")
const Messages := preload("res://client_messages.gd")
const Place := preload("res://place.gd")

## The most lines a request can have.
const MAX_LINES := 5

## A spot this far from the nearest store counts as far, in meters. A placeholder.
const FAR := 40.0

## Nobody asks for another field while there's one for so many villagers. A placeholder too.
const VILLAGERS_PER_FIELD := 3


## `offered` are building ids.
static func lines(offered: Array, world: RefCounted) -> Array:
	var found := []
	for id: String in offered:
		var becomes: Dictionary = Construction.kind(id)["place"]
		if becomes.get("stores", false):
			found.append(_far_goods(world))
		if becomes.get("spoil_factor", 1.0) < 1.0:
			found.append(_spoiling(id, world))
		if "grows" in becomes:
			found.append(_short_of_food(id, world))
		if "sleep" in becomes["provides"]:
			found.append(_full_houses(world))
		for recipe: String in becomes.get("recipes", []):
			found.append(_nothing_made(id, recipe, world))
	return found.filter(func(line: String) -> bool: return not line.is_empty()).slice(0, MAX_LINES)


## Of what the village has more than enough of, the item it has most of for what it
## wants, if everyone carries it a long way.
static func _far_goods(world: RefCounted) -> String:
	var line := ""
	var most := 1.0
	for spot: Place in world.entities_of("place"):
		if not spot.has_some() or spot.resource["item"] not in world.stores.wanted():
			continue
		var item: String = spot.resource["item"]
		var store := _nearest_store(spot, world)
		if store == null or store.position.distance_to(spot.position) <= FAR:
			continue
		var count: int = store.stock.get(item, 0)
		var share: float = count / world.stores.target(item, world)
		if share > most:
			most = share
			line = (
				"There are plenty of %s (%d), but the nearest store, %s, is a long walk from %s"
				% [
					Items.plural(item),
					count,
					Messages.place_text(store.id, world),
					Messages.place_text(spot.id, world)
				]
			)
	return line


static func _nearest_store(spot: Place, world: RefCounted) -> Place:
	var nearest: Place = null
	for place: Place in world.entities_of("place"):
		if not place.is_store:
			continue
		if (
			nearest == null
			or (
				place.position.distance_to(spot.position)
				< nearest.position.distance_to(spot.position)
			)
		):
			nearest = place
	return nearest


static func _spoiling(id: String, world: RefCounted) -> String:
	var stock: Dictionary = world.stores.totals(world)
	var has_food := Items.foods().any(func(item: String) -> bool: return item in stock)
	var is_kept: bool = world.entities_of("place").any(
		func(place: Place) -> bool: return place.spoil_factor < 1.0
	)
	if is_kept or not has_food:
		return ""
	return "Food in the stores spoils, and there's no %s" % Construction.kind(id)["label"]


## Only while there are few fields for so many people.
static func _short_of_food(id: String, world: RefCounted) -> String:
	var fields := Farming.fields(world).size()
	if not world.farming.is_food_short(world):
		return ""
	if fields * VILLAGERS_PER_FIELD >= world.entities_of("villager").size():
		return ""
	var label: String = Construction.kind(id)["label"]
	var days := floori(world.farming.days_of_food(world))
	var have := "there's no %s" % label
	if fields > 0:
		have = "there's only %d %s%s" % [fields, label, "" if fields == 1 else "s"]
	return (
		"The stores hold food for %d day%s, and %s to grow more"
		% [days, "" if days == 1 else "s", have]
	)


static func _full_houses(world: RefCounted) -> String:
	var houses: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return "sleep" in place.provides
	)
	var lived_in := {}
	for villager: RefCounted in world.entities_of("villager"):
		lived_in[villager.house] = true
	if houses.any(func(place: Place) -> bool: return place.id not in lived_in):
		return ""
	return "Every house has a family in it, and none is free"


static func _nothing_made(id: String, recipe: String, world: RefCounted) -> String:
	if not Crafting.shops(recipe, world).is_empty():
		return ""
	var item: String = Crafting.recipe(recipe)["outputs"].keys()[0]
	return (
		"There's no %s, so nobody can make %s"
		% [Construction.kind(id)["label"], Items.plural(item)]
	)
