extends RefCounted
## Chooses in place of the model whom people court and marry, so that life goes on in a long run
## without one (#351). It only takes what the game offers them in the morning, so how much they
## have to like each other, their ages and the days in between are as in the config. It never
## breaks a couple up, and the model does that now and then.

const Ageing := preload("res://ageing.gd")

## How likely someone asks on a morning when they could. A guess.
const ASKS := 0.3


## Once a day.
func morning(world: RefCounted) -> void:
	var day: int = world.calendar.days_elapsed(world.tick)
	for villager: RefCounted in world.entities_of("villager"):
		if not world.ageing.plans_on(villager, day):
			continue
		var offer: Dictionary = world.courting.offer(villager, world)
		if "answer" in offer:
			world.courting.choose(villager, "accept", offer["answer"]["id"], world)
		elif "ask" in offer and Ageing.roll(villager.id, "asks %d" % day, world) < ASKS:
			var one: Dictionary = offer["ask"][0]
			world.courting.choose(villager, one["step"], one["id"], world)
