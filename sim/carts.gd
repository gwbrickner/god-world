extends RefCounted
## Hand carts (#709): a building with a `carry_factor` has one. It belongs to the store nearest to
## it. Whoever sets off there, to bring goods from far away to that store, takes it along and
## carries so many times as much. It's back once they've unloaded. If something comes in between, it
## stays with them until they come by with empty hands, or go to bed.

const Construction := preload("res://construction.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

## In metres: goods that go farther than this are worth a cart, and it has to be this close by.
const FAR := 20.0
const BESIDE := 6.0

const SLEEP := "sleep"
const WORK := "work"

## Place id of the shelter -> who has its cart: `by`, for what (`target`), and whether they've
## `loaded` something.
var in_use := {}


## Before they set off for a spot. Does nothing if they have one already, or there's no free one
## beside them, or the goods from there go to another store.
func take(villager: Villager, spot: Place, world: RefCounted) -> void:
	var is_near := villager.position.distance_to(spot.position) <= FAR
	if is_near or not villager.carrying.is_empty():
		return
	var mine := _of(villager.id)
	if not mine.is_empty():
		in_use[mine].merge({"target": spot.id, "loaded": false}, true)
		return
	for shelter: Place in world.entities_of("place"):
		if _factor(shelter) <= 1.0 or shelter.id in in_use:
			continue
		var is_its_store := _store_of(shelter, world) == _store_of(spot, world)
		if is_its_store and _is_there(shelter, villager, world):
			in_use[shelter.id] = {"by": villager.id, "target": spot.id, "loaded": false}
			return


## How many of an item they take at once.
func load_of(villager: Villager, item: String, world: RefCounted) -> int:
	var mine := _of(villager.id)
	if mine.is_empty():
		return Items.carry(item)
	return roundi(Items.carry(item) * _factor(world.entities.get(mine)))


func has_one(villager: Villager) -> bool:
	return not _of(villager.id).is_empty()


func step(world: RefCounted) -> void:
	for id: String in in_use.keys():
		var use: Dictionary = in_use[id]
		var villager := world.entities.get(use["by"]) as Villager
		var shelter := world.entities.get(id) as Place
		if villager == null or shelter == null or villager.activity == SLEEP:
			in_use.erase(id)
		elif not villager.carrying.is_empty():
			use["loaded"] = true
		elif (
			_is_there(shelter, villager, world)
			and (use["loaded"] or not _is_for(use["target"], villager))
		):
			in_use.erase(id)


func save_state() -> Dictionary:
	return in_use.duplicate(true)


func load_state(state: Dictionary) -> void:
	in_use = state.duplicate(true)


## Whether that's still what they're doing: an order, their work, or a goal of their plan.
static func _is_for(target: String, villager: Villager) -> bool:
	if not villager.order.is_empty():
		return villager.activity == villager.order["id"] and villager.order["target"] == target
	if villager.activity == WORK:
		return villager.task.get("target", "") == target
	var goal: Dictionary = {} if villager.goals.is_empty() else villager.goals[0]
	return villager.activity == "wander" and goal.get("target", "") == target


func _of(villager_id: String) -> String:
	for id: String in in_use:
		if in_use[id]["by"] == villager_id:
			return id
	return ""


## 1 for a place without a cart, or one that isn't finished.
static func _factor(place: Place) -> float:
	if place == null or place.building.is_empty() or not place.is_built():
		return 1.0
	return Construction.kind(place.building)["place"].get("carry_factor", 1.0)


## The nearest: where goods from a spot are brought, and the store that a cart belongs to.
static func _store_of(spot: Place, world: RefCounted) -> Place:
	var closest: Place = null
	var shortest := INF
	for place: Place in world.entities_of("place"):
		var distance := place.position.distance_to(spot.position)
		if place.is_store and distance < shortest:
			closest = place
			shortest = distance
	return closest


## At the store that the cart belongs to, or right beside the shelter.
static func _is_there(shelter: Place, villager: Villager, world: RefCounted) -> bool:
	if villager.position.distance_to(shelter.position) <= BESIDE:
		return true
	var store := _store_of(shelter, world)
	return store != null and villager.place == store.id
