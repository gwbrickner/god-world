extends RefCounted
## Who near a villager matters most to them right now, and how, so that clients can show how
## people stand by each other (#532). It only tells what's already there and changes nothing.

const Punishments := preload("res://punishments.gd")
const Villager := preload("res://villager.gd")

const COMFORTS := "comforts"
const COUPLE := "couple"
const RIVAL := "rival"
const FRIEND := "friend"

## What matters more comes first.
const ORDER := [COMFORTS, COUPLE, RIVAL, FRIEND]

## In metres.
const NEAR := 4.0

## From this score on they're friends, and from this one down they can't stand each other.
const FRIENDS := 0.5
const RIVALS := -0.3

## From this much on it shows that someone trusts the god.
const A_LOT_OF_TRUST := 0.75

const ASLEEP := "sleep"


## id -> {id, how} for everyone who has somebody like that near them. Whoever walks, sleeps or lies
## in bed is with nobody.
static func all(world: RefCounted) -> Dictionary:
	var squares := {}
	var there: Array[Villager] = []
	for villager: Villager in world.entities_of("villager"):
		if villager.is_walking() or villager.is_unwell or villager.activity == ASLEEP:
			continue
		there.append(villager)
		squares.get_or_add(_square(villager.position), []).append(villager)
	var found := {}
	for villager in there:
		var one := _most_important(villager, squares, world)
		if not one.is_empty():
			found[villager.id] = one
	return found


## "trust", "fear", or "" for everybody in between.
static func feels(villager: Villager) -> String:
	if Punishments.is_afraid(villager):
		return "fear"
	return "trust" if villager.trust >= A_LOT_OF_TRUST else ""


static func _most_important(
	villager: Villager, squares: Dictionary, world: RefCounted
) -> Dictionary:
	var best := {}
	var rank := []
	var middle := _square(villager.position)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for other: Villager in squares.get(middle + Vector2i(x, y), []):
				var far := villager.position.distance_to(other.position)
				if other == villager or far > NEAR:
					continue
				var how := _how(villager, other, world)
				var its_rank := [ORDER.find(how), far, other.id]
				if not how.is_empty() and (best.is_empty() or its_rank < rank):
					best = {"id": other.id, "how": how}
					rank = its_rank
	return best


static func _how(villager: Villager, other: Villager, world: RefCounted) -> String:
	var score: float = world.relationships.score(villager, other)
	var is_partner: bool = world.relationships.partner_of(villager.id) == other.id
	if not other.mourning.is_empty() and villager.mourning.is_empty():
		if is_partner or score >= FRIENDS:
			return COMFORTS
	if is_partner:
		return COUPLE
	if score <= RIVALS or world.feuds.are_feuding(villager, other):
		return RIVAL
	return FRIEND if score >= FRIENDS else ""


static func _square(at: Vector2) -> Vector2i:
	return Vector2i((at / NEAR).floor())
