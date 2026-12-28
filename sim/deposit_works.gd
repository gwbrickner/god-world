extends RefCounted
## Buildings that stand on a big deposit and get more out of it (#727, decision 0068): the crane on
## the quarry, the clay works on the clay pit, the mine on the ore. Which deposit takes which is in
## content/: `node` on the place and `on_node` on the building, one building for each deposit.

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const Place := preload("res://place.gd")

## A building that's no farther than this from a deposit's middle stands on it, in metres.
const ON_IT := 1.0

## With less than this share of what the village wants to have, it lacks it.
const LACKS := 0.5
## It counts as wanting at least so much of it: ore has no stock that they keep.
const LEAST := 10.0

static var _nodes: Dictionary[String, String] = {}


## What kind of big deposit a place is, or "". It's looked up in content/, so that the places of
## older worlds have it too.
static func node_of(place: Place) -> String:
	if _nodes.is_empty():
		for content in Content.load_all("places"):
			_nodes[content["id"]] = content.get("node", "")
	return _nodes.get(place.id, "")


## The building on a deposit, also while it's going up, or null.
static func on(deposit: Place, world: RefCounted) -> Place:
	if node_of(deposit).is_empty():
		return null
	for place: Place in world.entities_of("place"):
		if place.building.is_empty() or place.position.distance_to(deposit.position) > ON_IT:
			continue
		if "on_node" in Construction.kind(place.building):
			return place
	return null


## The deposit that a building of this kind would go on: the closest one to a spot that has none
## yet, or null.
static func free_deposit(building: String, from: Vector2, world: RefCounted) -> Place:
	var node: String = Construction.kind(building)["on_node"]
	var closest: Place = null
	for place: Place in world.entities_of("place"):
		if node_of(place) != node or on(place, world) != null:
			continue
		if closest == null or place.position.distance_to(from) < closest.position.distance_to(from):
			closest = place
	return closest


## How many times as fast people gather there.
static func factor(deposit: Place, world: RefCounted) -> float:
	var building := on(deposit, world)
	if building == null or not building.is_built():
		return 1.0
	return Construction.kind(building.building)["place"].get("gather_factor", 1.0)


## Why they'd want one: there's little of what the deposit gives. Or "".
static func need(building: String, world: RefCounted) -> String:
	var deposit := free_deposit(building, Vector2.ZERO, world)
	if deposit == null:
		return ""
	var item: String = deposit.resource["item"]
	var there: int = world.stores.totals(world).get(item, 0)
	if there >= maxf(world.stores.target(item, world), LEAST) * LACKS:
		return ""
	return (
		"There's little %s (%d), and at %s they get it out by hand"
		% [item, there, Messages.place_text(deposit.id, world)]
	)


## The god has one put on a deposit, with the button on its card. What becomes of it, as in a
## build_result.
static func build_here(building: String, place_id: String, world: RefCounted) -> Dictionary:
	var deposit := world.entities.get(place_id) as Place
	var is_kind: bool = Construction.all_kinds().any(
		func(kind: Dictionary) -> bool: return kind["id"] == building
	)
	if not is_kind or deposit == null:
		return _result(false, "There's no such thing to build there")
	var kind := Construction.kind(building)
	if node_of(deposit).is_empty() or kind.get("on_node", "") != node_of(deposit):
		return _result(false, "A %s can't stand there" % kind["label"])
	if on(deposit, world) != null:
		return _result(false, "There's already one there")
	var problem := Construction.problem_with(building, null, world)
	if not problem.is_empty():
		return _result(false, problem.left(1).to_upper() + problem.substr(1))
	Construction.begin(building, deposit.position, world)
	if world.routine != null:
		world.routine.work.hand_out_again(world)
	var where: String = Messages.place_text(deposit.id, world)
	return _result(true, "They start on a %s at %s" % [kind["label"], where])


static func _result(is_done: bool, text: String) -> Dictionary:
	return {"done": is_done, "text": text}
