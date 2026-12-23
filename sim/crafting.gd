extends RefCounted
## Making things from content/recipes/ in a building that has the recipe, such as
## tools in a workshop (decision 0028, point 8). They fetch what one batch takes from
## the stores, work, and bring what they made to the nearest store.
##
## The task carries `minutes`, how much of the batch is done, once they've started.

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const CRAFT := "craft"

static var _all: Dictionary[String, Dictionary] = {}


static func recipe(id: String) -> Dictionary:
	if _all.is_empty():
		for content in Content.load_all("recipes"):
			_all[content["id"]] = content
	return _all[id]


## The finished buildings where it can be made.
static func shops(recipe_id: String, world: RefCounted) -> Array:
	return world.entities_of("place").filter(
		func(place: Place) -> bool:
			if place.building.is_empty() or not place.is_built():
				return false
			var becomes: Dictionary = Construction.kind(place.building)["place"]
			return recipe_id in becomes.get("recipes", [])
	)


## How many batches this much of everything is enough for.
static func batches(recipe_id: String, stock: Dictionary) -> int:
	var most := INF
	var inputs: Dictionary = recipe(recipe_id)["inputs"]
	for item: String in inputs:
		most = minf(most, floorf(stock.get(item, 0) / float(inputs[item])))
	return 0 if most == INF else maxi(int(most), 0)


## Making one batch, as a task (see work.gd). {} if there's nowhere to make it, or not
## enough to make it from. What the god's buildings still need isn't there
## for this, but tools come before what they build by themselves.
static func task_for(recipe_id: String, villager: Villager, world: RefCounted) -> Dictionary:
	var shop: Place = Place.nearest(shops(recipe_id, world), villager, world)
	if shop == null:
		return {}
	var spare := {}
	var wanted := Construction.missing_everywhere(world, true)
	for item: String in recipe(recipe_id)["inputs"]:
		spare[item] = villager.carrying.get(item, 0) - wanted.get(item, 0)
		for place: Place in world.entities_of("place"):
			spare[item] += world.stores.available(place.id, item, world)
	if batches(recipe_id, spare) == 0:
		return {}
	return {"id": CRAFT, "target": shop.id, "recipe": recipe_id, "until_tick": 0}


## One tick of crafting, for someone who isn't on the way to do it. With `is_time_up`
## they finish a batch they've started, but don't start one. Returns false once it's
## over.
static func step(villager: Villager, task: Dictionary, is_time_up: bool, world: RefCounted) -> bool:
	var about := recipe(task["recipe"])
	world.stores.take(villager, world)
	var has_other := villager.carrying.keys().any(
		func(item: String) -> bool: return item not in about["inputs"]
	)
	if has_other:
		var is_done: bool = about["outputs"].keys().any(
			func(item: String) -> bool: return item in villager.carrying
		)
		return (
			world.stores.put_away(villager, world)
			and not (is_done and villager.carrying.is_empty())
		)
	if is_time_up and "minutes" not in task:
		villager.reserved = {}
		return not villager.carrying.is_empty() and world.stores.put_away(villager, world)
	for item: String in about["inputs"]:
		var left: int = int(about["inputs"][item]) - villager.carrying.get(item, 0)
		if left > 0:
			return fetch(villager, item, left, world)
	if villager.place != task["target"]:
		return villager.walk_to(task["target"], world)
	task["minutes"] = task.get("minutes", 0.0) + world.routine.work_pace(villager, world)
	if task["minutes"] >= about["minutes"]:
		task.erase("minutes")
		var before := _food_in(about["inputs"])
		for item: String in about["inputs"]:
			world.stores.use(villager, item, int(about["inputs"][item]))
		for item: String in about["outputs"]:
			var source: String = world.stores.BAKED if before > 0.0 else ""
			world.stores.make(villager, item, int(about["outputs"][item]), source)
		if before > 0.0:  # only what it makes more of is new food (food_year.gd)
			world.stores.food_today["wild"] += int(_food_in(about["outputs"]) - before)
	return true


## How much hunger these goods fill, all together.
static func _food_in(goods: Dictionary) -> float:
	var sum := 0.0
	for item: String in goods:
		sum += Items.food(item) * int(goods[item])
	return sum


## Gets so many of an item into their hands. Returns false when there are none to get.
static func fetch(villager: Villager, item: String, count: int, world: RefCounted) -> bool:
	var store: Place = world.stores.nearest_with(item, villager, world)
	if store == null or world.stores.reserve(villager, store.id, item, count, world) == 0:
		return false
	if villager.place != store.id:
		return villager.walk_to(store.id, world)
	return world.stores.take(villager, world) > 0
