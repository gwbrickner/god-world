extends RefCounted
## Hand carts (#709): a building with a `carry_factor` has one. Whoever sets off right beside it, to
## bring goods from far away to a store beside it, takes it along and carries so many times as much.
## Nobody makes a detour for it. It's back once they've unloaded there. If something comes in between,
## it stays with them until they come by the shelter with empty hands, or go to bed.

const Construction := preload("res://construction.gd")
const Entity := preload("res://entity.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

## In metres: goods that go farther than this are worth a cart, and it has to be this close by.
const FAR := 20.0
const BESIDE := 12.0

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
		if _factor(shelter) <= 1.0 or shelter.id in in_use or not _is_beside(shelter, villager):
			continue
		var is_store := func(place: Place) -> bool: return place.is_store
		var stores: Array = world.entities_of("place").filter(is_store)
		if _is_beside(shelter, Place.nearest(stores, spot, world)):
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
			_is_beside(shelter, villager)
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


static func _is_beside(shelter: Place, other: Entity) -> bool:
	return other != null and shelter.position.distance_to(other.position) <= BESIDE
