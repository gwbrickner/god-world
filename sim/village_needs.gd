extends RefCounted
## What the village lacks, as facts for a villager who may ask their god for a
## building (#229). Simple rules and only true lines: whether to ask is up to the
## villager. Each is about one of the buildings they can ask for.

const Construction := preload("res://construction.gd")
const Crafting := preload("res://crafting.gd")
const DepositWorks := preload("res://deposit_works.gd")
const Farming := preload("res://farming.gd")
const Households := preload("res://households.gd")
const Items := preload("res://items.gd")
const Messages := preload("res://client_messages.gd")
const Place := preload("res://place.gd")
const Shelter := preload("res://shelter.gd")
const Rats := preload("res://rats.gd")

## The most lines a request can have.
const MAX_LINES := 5

## A spot this far from the nearest store counts as far, in meters. A placeholder.
const FAR := 40.0

## The kind of need for each rank, as techs name them in `learned_by.needs`.
## The last three make the grain go further (#708), bring in more at once from far away (#709), and
## get more out of a big deposit (#727).
const KINDS := ["food", "houses", "spoiling", "far_store", "tools", "food", "far_store", "tools"]
const STORES := 3
const MILLS := 5
const CARTS := 6
const DEPOSITS := 7

## Until the food books are a year old (food_year.gd), nobody asks for another field while there's
## one for so many villagers, and later never for more than one for every few (#729).
const VILLAGERS_PER_FIELD := 3.0
const LEAST_PER_FIELD := 2.0

## With one field for so many people, food gets kept before another field is made.
const PEOPLE_PER_FIELD := 3

## These wait until everybody has a home.
const LATER := ["spoiling", "tools"]

## While somebody still sleeps in the wreck, the wood is for houses after so many fields.
const FIELDS_BEFORE_HOMES := 2
const ALL_IN_THE_WRECK := "Everything they have lies in the wreck on the beach"


## The ones that these buildings, by id, are for.
static func lines(offered: Array, world: RefCounted) -> Array:
	var found := find(offered, world).map(func(need: Dictionary) -> String: return need["line"])
	var firewood: String = world.cold.needs_line(world)
	if not firewood.is_empty() and not found.is_empty():
		found.push_front(firewood)
	return found.slice(0, MAX_LINES)


## What these buildings are needed for, the most pressing first: food, a home, keeping food,
## stores and tools. Each has the `building`, the `line`, `near`, the place it's best next
## to, or null, and its `kind` (KINDS).
static func find(offered: Array, world: RefCounted) -> Array:
	var by_rank := [[], [], [], [], [], [], [], []]
	for id: String in offered:
		var becomes: Dictionary = Construction.kind(id)["place"]
		if "grows" in becomes:
			by_rank[0].append(_need(id, _short_of_food(id, world), _main_store(world)))
		if "sleep" in becomes["provides"]:
			by_rank[1].append(_need(id, _short_of_homes(world), null))
		if becomes.get("spoil_factor", 1.0) < 1.0:
			by_rank[2].append(_need(id, _spoiling(id, world), _main_store(world)))
		if becomes.get("harvest_factor", 1.0) > 1.0:
			by_rank[MILLS].append(_need(id, _grain_goes_further(id, world), _main_store(world)))
		if becomes.get("carry_factor", 1.0) > 1.0:
			var far := _far_spot(world, true)
			var beside := null if far == null else _nearest_store(far, world)
			by_rank[CARTS].append(_need(id, _no_cart(id, far, world), beside))
		if becomes.get("stores", false):
			var spot := _far_spot(world, false)
			var is_first := _main_store(world) == null and Shelter.of(world) != null
			var line := ALL_IN_THE_WRECK if is_first else _far_goods(spot, world)
			if not is_first and _has_people_in_the_wreck(world):
				line = ""  # a home for everyone comes before a second store
			by_rank[3].append(_need(id, line, null if is_first else spot))
		if "on_node" in Construction.kind(id):
			by_rank[DEPOSITS].append(_need(id, DepositWorks.need(id, world), null))
		for recipe: String in becomes.get("recipes", []):
			by_rank[4].append(_need(id, _nothing_made(id, recipe, world), _main_store(world)))
	# One at a time: what keeps food best of the kinds that they don't have.
	var keeps_better := func(a: Dictionary, b: Dictionary) -> bool: return _keeps(a) < _keeps(b)
	by_rank[2] = by_rank[2].filter(
		func(need: Dictionary) -> bool: return not need["line"].is_empty()
	)
	by_rank[2].sort_custom(keeps_better)
	by_rank[2] = by_rank[2].slice(0, 1)
	# A second store answers the same trouble as a cart, so it waits until they have one.
	if by_rank[CARTS].any(func(need: Dictionary) -> bool: return not need["line"].is_empty()):
		by_rank[STORES].clear()
	var found := []
	var can_wait := LATER if _has_people_in_the_wreck(world) else []
	var order := [0, 1, 2, MILLS, CARTS, 3, 4, DEPOSITS]
	if _keeping_comes_first(world):
		order.erase(2)
		order.push_front(2)
	for rank: int in order:
		for need: Dictionary in by_rank[rank]:
			if not need["line"].is_empty() and KINDS[rank] not in can_wait:
				found.append(need.merged({"kind": KINDS[rank]}))
	return found


## Another field helps little while the food rots: once there's one for every few people, something
## that keeps it goes before the next one (#707).
static func _keeping_comes_first(world: RefCounted) -> bool:
	var is_kept: bool = world.entities_of("place").any(
		func(place: Place) -> bool: return place.spoil_factor < 1.0
	)
	var people: int = world.entities_of("villager").size()
	return not is_kept and Farming.fields(world).size() * PEOPLE_PER_FIELD >= people


static func _keeps(need: Dictionary) -> float:
	return Construction.kind(need["building"])["place"]["spoil_factor"]


static func _need(building: String, line: String, near: Place) -> Dictionary:
	return {"building": building, "line": line, "near": near}


## The first there was. A wreck on the beach is no place to build around.
static func _main_store(world: RefCounted) -> Place:
	for place: Place in world.entities_of("place"):
		if place.is_store and place.shelter.is_empty():
			return place
	return null


## Where they gather what the village has more than enough of, if everyone carries it a long
## way: the item it has most of for what it wants. Null if there's none.
static func _far_spot(world: RefCounted, with_wild: bool) -> Place:
	var far: Place = null
	var most := 1.0
	for spot: Place in world.entities_of("place"):
		if not spot.wild.is_empty() and not with_wild:
			continue  # the next trees are somewhere else, so no store gets built beside them (#727)
		if not spot.has_some() or spot.resource["item"] not in world.stores.wanted():
			continue
		var item: String = spot.resource["item"]
		var store := _nearest_store(spot, world)
		if store == null or store.position.distance_to(spot.position) <= FAR:
			continue
		var share: float = store.stock.get(item, 0) / world.stores.target(item, world)
		if share > most:
			most = share
			far = spot
	return far


static func _far_goods(spot: Place, world: RefCounted) -> String:
	if spot == null:
		return ""
	var item: String = spot.resource["item"]
	var store := _nearest_store(spot, world)
	return (
		"There are plenty of %s (%d), but the nearest store, %s, is a long walk from %s"
		% [
			Items.plural(item),
			store.stock.get(item, 0),
			Messages.place_text(store.id, world),
			Messages.place_text(spot.id, world)
		]
	)


## One cart is enough, and a home for everyone comes before it.
static func _no_cart(id: String, spot: Place, world: RefCounted) -> String:
	var is_there: bool = world.entities_of("place").any(
		func(place: Place) -> bool: return place.building == id
	)
	if spot == null or is_there or _has_people_in_the_wreck(world):
		return ""
	return "%s, and there's no cart" % _far_goods(spot, world)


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
		func(place: Place) -> bool: return place.building == id and place.is_built()
	)
	if is_kept or not has_food:
		return ""
	var line := "Food in the stores spoils, and there's no %s" % Construction.kind(id)["label"]
	return line + (", and rats get at it" if Rats.are_bad(world) else "")


## Only with fields, and once everybody has a home.
static func _grain_goes_further(id: String, world: RefCounted) -> String:
	var is_there: bool = world.entities_of("place").any(
		func(place: Place) -> bool: return place.building == id and place.is_built()
	)
	if is_there or Farming.fields(world).is_empty() or _has_people_in_the_wreck(world):
		return ""
	var label: String = Construction.kind(id)["label"]
	return "Grain is ground by hand between two stones, and there's no %s" % label


## Only while there are few fields for so many people.
## By last year's food once it's known, and before that by how many people there are.
static func fields_wanted(world: RefCounted) -> int:
	var people: int = world.entities_of("villager").size()
	if not world.food_year.is_known():
		return ceili(people / VILLAGERS_PER_FIELD)
	return clampi(world.food_year.fields_needed(world), 1, maxi(ceili(people / LEAST_PER_FIELD), 1))


static func _has_people_in_the_wreck(world: RefCounted) -> bool:
	var wreck: Place = Shelter.of(world)
	return wreck != null and not Households.residents(wreck, world).is_empty()


static func _short_of_food(id: String, world: RefCounted) -> String:
	var fields := Farming.fields(world).size()
	if not world.farming.needs_crops(world) or not Farming.is_time_to_start(world):
		return ""
	if _has_people_in_the_wreck(world) and fields >= FIELDS_BEFORE_HOMES:
		return ""
	if fields >= fields_wanted(world) or world.food_year.has_plenty(world):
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


static func _short_of_homes(world: RefCounted) -> String:
	for couple: Array in Households.couples(world):
		if couple[0].house != couple[1].house:
			return (
				"%s and %s are married, and no house has room for them both"
				% [couple[0].name, couple[1].name]
			)
	return _full_houses(world)


static func _full_houses(world: RefCounted) -> String:
	var houses: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return "sleep" in place.provides and place.shelter.is_empty()
	)
	var lived_in := {}
	for villager: RefCounted in world.entities_of("villager"):
		lived_in[villager.house] = true
	if houses.any(func(place: Place) -> bool: return place.id not in lived_in):
		return ""
	if houses.is_empty():
		return "Everyone sleeps under a sail at the wreck, and nobody has a house"
	return "Every house has a family in it, and none is free"


static func _nothing_made(id: String, recipe: String, world: RefCounted) -> String:
	if not Crafting.shops(recipe, world).is_empty():
		return ""
	var item: String = Crafting.recipe(recipe)["outputs"].keys()[0]
	return (
		"There's no %s, so nobody can make %s"
		% [Construction.kind(id)["label"], Items.plural(item)]
	)
