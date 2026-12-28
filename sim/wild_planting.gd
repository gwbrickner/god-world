extends RefCounted
## Trees that somebody plants among the wild things (#727): people when too many were felled, and
## the god with "Plant a forest".

const Ageing := preload("res://ageing.gd")
const Ground := preload("res://ground.gd")
const Wilds := preload("res://wilds.gd")

## People plant in their free time when less than this share of the wood is left, and never beyond
## so many times the trees there were.
const THIN := 0.5
const MOST := 1.5
## Whoever fells a tree plants two in its place from this share on. A tree takes six years, so it
## has to begin long before the wood is thin.
const REPLANT := 0.8
const FOR_EACH := 2
const WINTER := 4
## The god's own wood reaches so far, and this many trees are tried for it.
const WOOD_REACHES := 14.0
const FOREST_REACHES := 30.0
const MOST_PLANTED := 120

## A seedling comes up this far from whoever plants it, and so many tries for a spot.
const REACH := 9.0
const TRIES := 12

## So far from a gift that lies there nothing gets planted, in metres.
const GIFT_ROOM := 2.5


## Whether so much was felled that people plant: when less than half of the wood stands that there
## was at first. Seedlings come up by themselves, too, so counting trees would say nothing. They
## plant until there are half as many trees again as there used to be.
static func is_thin(world: RefCounted, share := THIN) -> bool:
	var wilds: Wilds = world.wilds
	var trees := wilds.things.keys().filter(wilds.is_tree)
	var usual := 0
	for kind: Dictionary in wilds.kinds.filter(Wilds.is_tree_kind):
		usual += wilds.usual.get(kind["id"], 0)
	return share_left(world) < share and trees.size() < usual * MOST


## How much of the wood stands that the forest had at first, about 1 when nobody fells any.
static func share_left(world: RefCounted) -> float:
	var wilds: Wilds = world.wilds
	if wilds.full <= 0:
		return 1.0
	var logs := 0
	for number: int in wilds.things:
		if wilds.is_tree(number):
			logs += wilds.things[number][Wilds.LEFT]
	return logs / float(wilds.full)


## Somebody just felled a tree there. Returns whether they planted.
static func plant_again(at: Vector2, world: RefCounted) -> bool:
	if world.calendar.season(world.tick) == WINTER or not is_thin(world, REPLANT):
		return false
	plant(at, FOR_EACH, world)
	return true


## Seedlings around a spot, as far as there's room.
static func plant(at: Vector2, count: int, world: RefCounted) -> void:
	for i in count:
		_plant_one(at, REACH, 0, "planted %d %d" % [world.tick, i], world)


## One that was planted before trees were things of their own (#727) is big enough now.
static func grow_up(forest: Vector2, luck: String, world: RefCounted) -> void:
	_plant_one(forest, FOREST_REACHES, 1, "grown up %s" % luck, world)


## The god's own wood: young and grown trees around a spot with about so many logs. Returns false,
## and plants nothing, when there's hardly any room.
static func plant_wood(at: Vector2, logs: int, world: RefCounted) -> bool:
	var new: Array[int] = []
	var there := 0
	for i in MOST_PLANTED:
		if there >= logs:
			break
		var number := _plant_one(at, WOOD_REACHES, 1 + i % 2, "wood %d %d" % [world.tick, i], world)
		if number >= 0:
			new.append(number)
			there += world.wilds.things[number][Wilds.LEFT]
	if there >= logs / 2:
		world.wilds.harvest.recount(world)
		return true
	for number in new:
		world.wilds.remove(number, Wilds.CLEARED)
	return false


static func _plant_one(
	at: Vector2, reach: float, size: int, luck: String, world: RefCounted
) -> int:
	var wilds: Wilds = world.wilds
	var kind: Dictionary = wilds.kinds.filter(Wilds.is_tree_kind)[0]
	var id: String = kind["id"]
	for i in TRIES:
		var turn := Ageing.roll(id, "%s turn %d" % [luck, i], world) * TAU
		var far := sqrt(Ageing.roll(id, "%s far %d" % [luck, i], world)) * reach
		var spot := at + Vector2.from_angle(turn) * far
		var cell := Ground.cell_of(spot)
		if cell < 0 or world.ground.is_water[cell] == 1 or world.ground.heights[cell] <= 0:
			continue
		if wilds.has_room(kind, spot, world) and not _is_at_a_gift(spot, world):
			return wilds.add(id, spot, size, world)
	return -1


static func _is_at_a_gift(spot: Vector2, world: RefCounted) -> bool:
	return world.powers.gifts.any(
		func(gift: Dictionary) -> bool:
			return spot.distance_to(Vector2(gift["x"], gift["z"])) < GIFT_ROOM
	)
