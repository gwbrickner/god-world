extends RefCounted
## Eating (decision 0028, point 6). A meal is food from a store, or food someone has
## in their hands, a unit at a time. With nothing in any store, hungry villagers
## forage: they gather food themselves and eat it on the spot.

const Diet := preload("res://diet.gd")
const Gathering := preload("res://gathering.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const EAT := "eat"
const FORAGE := "forage"

const FULL := 100.0

## How close a couple sits at a meal, in meters.
const SIDE_BY_SIDE := 1.0


static func can_eat(villager: Villager, world: RefCounted) -> bool:
	if not _held(villager).is_empty():
		return true
	villager.settle(world)  # as when they look for the nearest one
	for place: Place in world.entities_of("place"):
		if place.is_store and _has_food(place, world):
			return true
	var house := world.entities.get(villager.house) as Place
	return (
		house != null and Items.foods().any(func(item: String) -> bool: return item in house.stock)
	)


## In their hands.
static func has_food(villager: Villager) -> bool:
	return not _held(villager).is_empty()


static func can_forage(villager: Villager, world: RefCounted) -> bool:
	villager.settle(world)
	return not _food_spots(world).is_empty()


## Whether there's no food in any store, also none that's reserved.
static func is_famine(world: RefCounted) -> bool:
	return not world.entities_of("place").any(
		func(place: Place) -> bool:
			return (
				place.is_store
				and Items.foods().any(func(item: String) -> bool: return item in place.stock)
			)
	)


## Sends them to the nearest store with food, and holds enough of it to get their
## hunger from `hunger` to full. Someone with food in their hands eats where they
## are, or where they're walking to. Returns false if they can't eat.
static func set_off_to_eat(villager: Villager, hunger: float, world: RefCounted) -> bool:
	if not _held(villager).is_empty():
		return true
	var store := _store_with_food(villager, world)
	var some := ceili(maxf(FULL - hunger - villager.meal, 1.0) / Items.food(Items.BASKET))
	if world.belongings.eats_at_home(villager, some, store, world):
		return true
	if store == null or not _join_at_meal(villager, world):
		if store == null or not villager.walk_to(store.id, world):
			return false
	else:
		store = world.entities[villager.destination if villager.is_walking() else villager.place]
	for item: String in Items.foods():
		var units := ceili(maxf(FULL - hunger - villager.meal, 1.0) / Items.food(item))
		if world.stores.reserve(villager, store.id, item, units, world) > 0:
			return true
	return false


## For someone who stays at home: what they need to get full comes from the nearest store with
## food, as if their family had brought it. Returns false if there's none.
static func bring_to(villager: Villager, hunger: float, world: RefCounted) -> bool:
	if not _held(villager).is_empty():
		return true
	for item: String in Items.foods():
		var store: Place = world.stores.nearest_with(item, villager, world)
		var units := ceili(maxf(FULL - hunger - villager.meal, 1.0) / Items.food(item))
		if store != null and world.stores.bring(villager, store, item, units, world) > 0:
			return true
	return false


## Eats for a minute: up to `most` of hunger refilled. Returns how much it was. At 0
## there's nothing left to eat here.
static func bite(villager: Villager, most: float, world: RefCounted) -> float:
	if villager.meal <= 0.0:
		world.stores.take(villager, world)
		var item := _held(villager)
		if item.is_empty():
			return 0.0
		var source := item
		if item == Items.BASKET:
			source = Diet.next_source(villager.food_from, villager.carrying[item])
		world.diet.ate(villager, source, world)
		world.reputation.ate(villager, world)
		world.stores.use(villager, item, 1)
		_set_meal(villager, Items.food(item))
	var eaten := minf(most, villager.meal)
	_set_meal(villager, villager.meal - eaten)
	return eaten


## Puts back what they took from the store and didn't need.
static func finish(villager: Villager, world: RefCounted) -> void:
	for item: String in Items.foods():
		world.stores.put(villager, item, villager.carrying.get(item, 0), world)


## One tick of foraging. Returns false when they have something to eat, or there's
## nothing left to find.
static func forage(villager: Villager, world: RefCounted) -> bool:
	if not _held(villager).is_empty():
		return false
	if villager.is_walking() and not villager.task.is_empty():
		return true
	var spot: Place = world.entities.get(villager.task.get("target", ""))
	if spot == null or not spot.has_some():
		spot = _food_spot(villager, world)
		if spot == null:
			return false
		villager.task = {"id": Gathering.GATHER, "target": spot.id, "until_tick": 0}
	if villager.place != spot.id or not world.wilds.harvest.is_at(villager, spot, world):
		return villager.walk_to(spot.id, world)
	var pace: float = world.ageing.forage_factor(villager)
	Gathering.work_a_minute(villager, villager.task, spot, pace, world)
	return _held(villager).is_empty()


## As a 32-bit float, so that it's exactly the same after a save and load.
static func _set_meal(villager: Villager, value: float) -> void:
	villager.meal = PackedFloat32Array([value])[0]


## A kind of food in their hands, or "".
static func _held(villager: Villager) -> String:
	for item: String in Items.foods():
		if item in villager.carrying:
			return item
	return ""


## Goes to sit with the one they're courting or engaged to, if that one is eating at a store
## that still has food.
static func _join_at_meal(villager: Villager, world: RefCounted) -> bool:
	var other: Villager = world.courting.sweetheart_of(villager, world)
	if other == null or other.activity != EAT or other.order:
		return false
	var id := other.destination if other.is_walking() else other.place
	if id not in world.entities or not _has_food(world.entities[id], world):
		return false
	if other.is_walking():
		return villager.walk_to(id, world)
	return villager.walk_beside(other, SIDE_BY_SIDE, world)


## The nearest one with food that nobody has reserved.
static func _store_with_food(villager: Villager, world: RefCounted) -> Place:
	var stores: Array = world.entities_of("place").filter(_has_food.bind(world))
	return Place.nearest(stores, villager, world)


static func _has_food(place: Place, world: RefCounted) -> bool:
	for item: String in Items.foods():
		if world.stores.available(place.id, item, world) > 0:
			return true
	return false


static func _food_spot(villager: Villager, world: RefCounted) -> Place:
	return Place.nearest(_food_spots(world), villager, world)


static func _food_spots(world: RefCounted) -> Array:
	var foods := Items.foods()
	var spots := []
	for place: Place in world.entities_of("place"):
		if place.has_some() and place.resource["item"] in foods:
			spots.append(place)
	return world.overuse.leave_alone(spots, world)
