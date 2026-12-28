extends RefCounted
## What people can take from the wild things (#727), and which one they go to. Names like "the
## forest" are places without a spot of their own (Place.wild).

const TREE := "tree"
const LOGS := "logs"

## As in wilds.gd: how many units are left of a thing.
const LEFT := 4

## So many people chop at one tree or load up from one pile, and a pile is worth half the way more.
const AT_A_TREE := 2
const LOGS_FIRST := 0.5
const FISH := "fish"
## Whoever fishes a shoal stands on the beach, so far from the water.
const DRY := 1.5


## What a name like "the forest" stands for: a group or a kind, and what trees leave when they fall.
static func _stands_for(kind: Dictionary, wild: String) -> bool:
	if wild == kind["id"] or wild == kind.get("group", ""):
		return true
	return wild == TREE and kind["id"] == LOGS


## Where it is for people: the thing's own spot, or for a shoal the beach in front of it.
func spot_for(number: int, world: RefCounted) -> Vector2:
	var spot: Vector2 = world.wilds.spot_of(number)
	return spot.limit_length(world.island_radius - DRY)


## Whether there's something to take for whoever is at it.
func is_good(number: int, wild: String, world: RefCounted) -> bool:
	var things: Dictionary = world.wilds.things
	if number not in things or things[number][LEFT] <= 0:
		return false
	return _stands_for(world.wilds.kind_of(number), wild)


## Whether they stand at one of these, or the place is one with a spot of its own.
func is_at(villager: RefCounted, place: RefCounted, world: RefCounted) -> bool:
	return place.wild.is_empty() or is_good(villager.thing, place.wild, world)


## The nearest with something to take that isn't crowded, or -1. Logs that lie there already come
## before a tree that still stands.
func nearest(wild: String, from: Vector2, villager: RefCounted, world: RefCounted) -> int:
	var busy := {}
	if villager != null:
		for other: RefCounted in world.entities_of("villager"):
			if other != villager and other.thing >= 0:
				busy[other.thing] = busy.get(other.thing, 0) + 1
	var best := -1
	var shortest := INF
	var wilds: RefCounted = world.wilds
	for number: int in wilds.things:
		if not is_good(number, wild, world):
			continue
		var is_wood: bool = wild == TREE
		if busy.get(number, 0) >= (AT_A_TREE if is_wood or wild == FISH else 1):
			continue
		var far: float = spot_for(number, world).distance_to(from)
		if is_wood:
			# A tall tree is worth a longer way than a young one that would still grow.
			far *= wilds.worth_of_tall(number) if wilds.is_tree(number) else LOGS_FIRST
		if far < shortest:
			shortest = far
			best = number
	return best


## The nearest of a name, also with nothing to take, or -1.
func nearest_bare(wild: String, from: Vector2, world: RefCounted) -> int:
	var best := -1
	var shortest := INF
	for number: int in world.wilds.things:
		var far: float = spot_for(number, world).distance_to(from)
		if far < shortest and _stands_for(world.wilds.kind_of(number), wild):
			shortest = far
			best = number
	return best


func nearest_spot(wild: String, from: Vector2, or_else: Vector2, world: RefCounted) -> Vector2:
	var number := nearest(wild, from, null, world)
	return or_else if number < 0 else spot_for(number, world)


## How much of the wood stands that the forest had at first, about 1 when nobody fells any.
func share_left(world: RefCounted) -> float:
	if world.wilds.full <= 0:
		return 1.0
	var logs := 0
	for number: int in world.wilds.things:
		if world.wilds.is_tree(number):
			logs += world.wilds.things[number][LEFT]
	return logs / float(world.wilds.full)


## How much the places have that are only names, and where the nearest of it is.
func recount(world: RefCounted) -> void:
	if not world.wilds.is_made():
		return
	var well: RefCounted = world.entities.get("well")
	var middle: Vector2 = Vector2.ZERO if well == null else well.position
	for place: RefCounted in world.entities_of("place"):
		if place.wild.is_empty():
			continue
		var units := 0
		for number: int in world.wilds.things:
			if is_good(number, place.wild, world):
				units += world.wilds.things[number][LEFT]
		place.recount(units, nearest_spot(place.wild, middle, place.position, world))
