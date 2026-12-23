extends RefCounted
## The first two hours after a shipwreck (#646): the eldest and a child stay by the ship and sort
## what the sea has brought, so that somebody is there while the others look around. Nothing of it
## is saved: it follows from the tick and from who lives here.

const Place := preload("res://place.gd")
const Shelter := preload("res://shelter.gd")
const Villager := preload("res://villager.gd")

const ACTIVITY := "sort_wreckage"

## Placeholders, in minutes: until 08:00 on the first day, and a few steps on every so often.
const UNTIL := 120
const EVERY := 12

## They stay on the land's side, so far from the ship's middle to either side.
const TO_EACH_SIDE := 1.1
const OFF := 2.0


## Whether it's their part. Orders and urgent needs come before it, see routine.gd.
static func takes(villager: Villager, world: RefCounted) -> bool:
	if world.tick >= UNTIL and villager.activity != ACTIVITY:
		return false
	var wreck: Place = Shelter.of(world) if world.tick < UNTIL else null
	if wreck == null or world.weather.is_storming() or villager not in who(world):
		if villager.activity == ACTIVITY:
			villager.activity = "idle"
		return false
	var is_new := villager.activity != ACTIVITY
	if is_new:
		villager.settle(world)
		villager.leave_talk(world)
		villager.task = {}
		villager.reserved = {}
		villager.linger_until = 0
		villager.activity = ACTIVITY
	if is_new or world.tick % EVERY == 0 and not villager.is_walking():
		villager.walk_beside(_next_spot(villager, wreck, world), 0.5, world)
	return true


## The eldest, and the youngest child who's old enough to be of help.
static func who(world: RefCounted) -> Array:
	var eldest: Villager = null
	var child: Villager = null
	for villager: Villager in world.entities_of("villager"):
		if eldest == null or villager.age > eldest.age:
			eldest = villager
		if world.ageing.stage_of(villager) != "child" or world.ageing.is_small(villager):
			continue
		if child == null or villager.age < child.age:
			child = villager
	return [eldest, child].filter(func(one: Villager) -> bool: return one != null)


static func _next_spot(villager: Villager, wreck: Place, world: RefCounted) -> Vector2:
	var inland := (-wreck.position).angle()
	var luck: float = world.ageing.roll(villager.id, "wreckage %d" % world.tick, world)
	var way := inland + lerpf(-TO_EACH_SIDE, TO_EACH_SIDE, luck)
	return wreck.position + Vector2.from_angle(way) * (wreck.radius + OFF)
