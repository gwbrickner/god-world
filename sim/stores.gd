extends RefCounted
## The village's goods. Places that are stores hold a count of each item from
## content/items/, and villagers carry goods between them.
##
## Every unit is in exactly one place: made, it's in someone's hands, and from there
## it's put in a store, used up, or for a tool, in use (see tools.gd). So for every
## item, made = in stores + carried + in use + used, always.
##
## Before taking goods a villager reserves them, so two villagers can't both walk
## over for the last log.

const Diet := preload("res://diet.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const CROPS := "crops"
const WILD := "wild"
const LOST := "lost"

## From the god: the village can't count on it, so it doesn't say how many people it can feed.
const GIFT := "gift"

## How many villagers the food target in the config is meant for.
const VILLAGERS_FED := 8

## Item id -> how many there have ever been, and how many are gone.
var made: Dictionary[String, int] = {}
var used: Dictionary[String, int] = {}

## Today's food, in hunger filled, for food_year.gd.
var food_today := {CROPS: 0, WILD: 0, LOST: 0}

## Whether this world got the stock that worlds start with.
var has_starting_stock := false

## And what that is: place id -> item -> how many. A world that starts another way has its own.
var starting_stock: Dictionary

var _reservation_minutes := 0
var _spoil_per_day := 0.0
var _targets: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_reservation_minutes = int(config["reservation_minutes"])
	starting_stock = config["starting_stock"]
	_spoil_per_day = config["economy"]["spoil_per_day"]
	_targets = config["economy"]["stock_targets"]


## Everything the village wants to have some of.
func wanted() -> Array:
	return _targets.keys()


## How many of an item the village wants to have. The number in the config is for a village
## of up to 8, and a bigger one wants more food.
func target(item: String, world: RefCounted) -> float:
	var villagers: int = world.entities_of("villager").size() if item in Items.foods() else 0
	var usual: float = _targets.get(item, 0) * maxf(villagers / float(VILLAGERS_FED), 1.0)
	return usual + world.cold.firewood_wanted(world) if item == "wood" else usual


## Once in a world's life: fills the stores with what worlds start with.
func add_starting_stock(world: RefCounted) -> void:
	if has_starting_stock:
		return
	has_starting_stock = true
	for place_id: String in starting_stock:
		var place := world.entities.get(place_id) as Place
		if place == null or not place.is_store:
			push_error("stores: no store called %s for the starting stock" % place_id)
			continue
		for item: String in starting_stock[place_id]:
			_change(place.stock, item, int(starting_stock[place_id][item]))
			_change(made, item, int(starting_stock[place_id][item]))


## Once a game day, at midnight, some of the food in each store spoils. That counts
## as used. With a drying rack in the village it goes much slower. Food that someone
## has reserved is left for them.
func step(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	var places: Array = world.entities_of("place")
	var share := _spoil_per_day
	for place: Place in places:
		share = minf(share, _spoil_per_day * place.spoil_factor)
	share *= world.techs.spoil_factor()
	for place: Place in places:
		for item: String in Items.foods():
			if item not in place.stock:
				continue
			var due: float = place.spoiling.get(item, 0.0) + place.stock[item] * share
			var gone := clampi(int(due), 0, available(place.id, item, world))
			use(place, item, gone)
			place.set_spoiling(item, minf(due - gone, 1.0))


## New goods, straight into a villager's hands. `source` is where food is from (see diet.gd).
func make(villager: Villager, item: String, count: int, source := "") -> void:
	assert(count >= 0)
	if not source.is_empty() and source != GIFT and item in Items.foods():
		Diet.add(villager.food_from, source, count)
	_change(villager.carrying, item, count)
	_change(made, item, count)
	if source != GIFT:
		_note(CROPS if source == CROPS else WILD, item, count)


## Puts down up to `count` of what they carry. Returns how many, which is 0 if they
## aren't standing at a store.
func put(villager: Villager, item: String, count: int, world: RefCounted) -> int:
	var place := world.entities.get(villager.place) as Place
	if place == null or not place.is_store:
		return 0
	var moved := clampi(count, 0, villager.carrying.get(item, 0))
	_move_sources(item, villager.food_from, place.food_from, moved, villager.carrying.get(item, 0))
	_change(villager.carrying, item, -moved)
	_change(place.stock, item, moved)
	if item in Items.foods():
		world.reputation.brought_food(villager, moved, world)
	return moved


## Holds up to `count` of a store's items for one villager, instead of what they
## had reserved before. Returns how many they got.
func reserve(
	villager: Villager, place_id: String, item: String, count: int, world: RefCounted
) -> int:
	villager.reserved = {}
	var held := clampi(count, 0, available(place_id, item, world))
	if held > 0:
		villager.reserved = {
			"place": place_id,
			"item": item,
			"count": held,
			"until_tick": world.tick + _reservation_minutes,
		}
	return held


## Picks up what they reserved, once they're at the store. Returns how many.
func take(villager: Villager, world: RefCounted) -> int:
	if villager.reserved.is_empty() or villager.place != villager.reserved["place"]:
		return 0
	var item: String = villager.reserved["item"]
	var count: int = villager.reserved["count"]
	villager.reserved = {}
	var store: Place = world.entities[villager.place]
	_move_sources(item, store.food_from, villager.food_from, count, store.stock.get(item, 0))
	_change(store.stock, item, -count)
	_change(villager.carrying, item, count)
	return count


## Up to `count` go straight from a place to someone's hands, or to another place, as if somebody
## had carried them there. Returns how many. What's reserved in a store stays.
func bring(to: RefCounted, from: Place, item: String, count: int, world: RefCounted) -> int:
	var there: int = from.stock.get(item, 0)
	var brought := clampi(count, 0, available(from.id, item, world) if from.is_store else there)
	_move_sources(item, from.food_from, to.food_from, brought, there)
	_change(from.stock, item, -brought)
	_change(to.stock if to is Place else to.carrying, item, brought)
	return brought


## Uses up to `count` of what a villager carries or a store has, for good. Returns how many.
func use(holder: RefCounted, item: String, count: int) -> int:
	var counts: Dictionary = holder.stock if holder is Place else holder.carrying
	var gone := clampi(count, 0, counts.get(item, 0))
	_move_sources(item, holder.food_from, {}, gone, counts.get(item, 0))
	_change(counts, item, -gone)
	_change(used, item, gone)
	if holder is Place:  # nobody ate it: it spoiled, or an animal took it
		_note(LOST, item, gone)
	return gone


## One of what they carry goes into use: it's not in their hands anymore, and counts as
## used once it's worn out.
func start_using(villager: Villager, item: String) -> void:
	_change(villager.carrying, item, -1)


func count_worn_out(item: String) -> void:
	_change(used, item, 1)


## When someone is gone: what they carried is in the nearest store, and their tool is used up.
func leave_everything(villager: Villager, world: RefCounted) -> void:
	world.belongings.inherit(villager, world)
	var stores: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return place.is_store
	)
	var store: Place = Place.nearest(stores, villager, world)
	for item: String in villager.carrying.keys():
		var count: int = villager.carrying[item]
		if store == null:
			use(villager, item, count)
			continue
		_move_sources(item, villager.food_from, store.food_from, count, count)
		_change(villager.carrying, item, -count)
		_change(store.stock, item, count)
	if villager.tool_uses > 0.0:
		villager.tool_uses = 0.0
		count_worn_out("tool")


## Brings everything they carry to the nearest store. Returns false if there's no way.
func put_away(villager: Villager, world: RefCounted) -> bool:
	var stores: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return place.is_store
	)
	var store: Place = Place.nearest(stores, villager, world)
	if store == null:
		return false
	if villager.place != store.id:
		return villager.walk_to(store.id, world)
	for item: String in villager.carrying.keys():
		put(villager, item, villager.carrying[item], world)
	return true


## Puts what was used back into the store nearest to a place or a villager. In a village without
## any store, a villager keeps it in their hands.
func give_back(from: RefCounted, goods: Dictionary, world: RefCounted) -> void:
	var nearest: Place = null
	for place: Place in world.entities_of("place"):
		var distance: float = place.position.distance_to(from.position)
		if (
			place.is_store
			and (nearest == null or distance < nearest.position.distance_to(from.position))
		):
			nearest = place
	var to: Dictionary = {}
	if nearest != null:
		to = nearest.stock
	elif from is Villager:
		to = from.carrying
	else:
		return
	for item: String in goods:
		_change(used, item, -int(goods[item]))
		_change(to, item, int(goods[item]))
		_note(LOST, item, -int(goods[item]))


## A store is given up: all of it goes to the nearest other one, and what it's made of too.
func clear_out(store: Place, made_of: Dictionary, world: RefCounted) -> void:
	var nearest: Place = null
	for place: Place in world.entities_of("place"):
		if place == store or not place.is_store:
			continue
		var distance := place.position.distance_to(store.position)
		if nearest == null or distance < nearest.position.distance_to(store.position):
			nearest = place
	if nearest == null:
		return
	for item: String in store.stock:
		_change(nearest.stock, item, store.stock[item])
	for source: String in store.food_from:
		nearest.food_from[source] = nearest.food_from.get(source, 0) + store.food_from[source]
	store.stock.clear()
	store.food_from.clear()
	for item: String in made_of:
		_change(nearest.stock, item, int(made_of[item]))
		_change(made, item, int(made_of[item]))


## The nearest store with some that nobody has reserved, or null.
func nearest_with(item: String, villager: Villager, world: RefCounted) -> Place:
	var has_some := func(place: Place) -> bool: return available(place.id, item, world) > 0
	return Place.nearest(world.entities_of("place").filter(has_some), villager, world)


## How many of a store's items nobody has reserved.
func available(place_id: String, item: String, world: RefCounted) -> int:
	var place := world.entities.get(place_id) as Place
	if place == null or not place.is_store:
		return 0
	var free: int = place.stock.get(item, 0)
	if free == 0:
		return 0
	for villager: Villager in world.entities_of("villager"):
		var reserved := villager.reserved
		if not reserved.is_empty() and reserved["place"] == place_id and reserved["item"] == item:
			free -= reserved["count"]
	return free


## Item id -> how many are in all stores together. Items there are none of are left
## out.
func totals(world: RefCounted) -> Dictionary:
	var all := {}
	for place: Place in world.entities_of("place"):
		for item in place.stock:
			all[item] = all.get(item, 0) + place.stock[item]
	return all


## Every item there has ever been as [id, made, used], in a fixed order.
func save_rows() -> Array:
	var items := made.keys()
	items.sort()
	return items.map(func(item: String) -> Array: return [item, made[item], used.get(item, 0)])


func load_rows(rows: Array) -> void:
	made.clear()
	used.clear()
	for row: Array in rows:
		_change(made, row[0], int(row[1]))
		_change(used, row[0], int(row[2]))


## Baskets of food take their sources along (see diet.gd). `total` is how many there were.
static func _move_sources(
	item: String, from: Dictionary, to: Dictionary, count: int, total: int
) -> void:
	if item not in Items.foods():
		return
	var moved := Diet.take(from, total, count)
	for source: String in moved:
		Diet.add(to, source, moved[source])


## Counts never go below 0, and an item there's none of isn't listed.
func _note(what: String, item: String, count: int) -> void:
	if item in Items.foods():
		food_today[what] += count * int(Items.food(item))


static func _change(counts: Dictionary, item: String, by: int) -> void:
	var count: int = counts.get(item, 0) + by
	assert(count >= 0, "%d of %s" % [count, item])
	if count == 0:
		counts.erase(item)
	else:
		counts[item] = count
