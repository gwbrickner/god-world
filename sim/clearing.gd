extends RefCounted
## Taking a place away: a building site that's given up, or the wreck on the beach.

const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")


## Everything in a store goes to the nearest other one, and what it's made of too. Nothing of it
## counts as used, and only the last part as new.
static func empty(store: Place, made_of: Dictionary, world: RefCounted) -> void:
	var nearest: Place = null
	for place: Place in world.entities_of("place"):
		if place == store or not place.is_store:
			continue
		var distance := place.position.distance_to(store.position)
		if nearest == null or distance < nearest.position.distance_to(store.position):
			nearest = place
	if nearest == null:
		return
	for counts: Array in [[nearest.stock, store.stock], [nearest.food_from, store.food_from]]:
		for what: String in counts[1]:
			counts[0][what] = counts[0].get(what, 0) + int(counts[1][what])
		counts[1].clear()
	for item: String in made_of:
		for counts: Dictionary in [nearest.stock, world.stores.made]:
			counts[item] = counts.get(item, 0) + int(made_of[item])


## Takes a place away. Whoever was there, on the way, or had something to do or fetch there, walks
## off and looks for something else.
static func remove(site: Place, world: RefCounted) -> void:
	var leaving := []
	for villager: Villager in world.entities_of("villager"):
		villager.settle(world)
		if villager.order.get("target") == site.id:
			villager.order = {}
			villager.activity = "idle"
			villager.reserved = {}
		if villager.task.get("target") == site.id:
			villager.task = {}
			villager.reserved = {}
		if villager.reserved.get("place") == site.id:
			villager.task = {}
			villager.reserved = {}
		var is_there: bool = not villager.is_walking() and villager.place == site.id
		if is_there or villager.is_walking() and villager.destination == site.id:
			villager.leave_talk(world)
			leaving.append(villager)
	world.remove_place(site)
	for villager: Villager in leaving:
		var others: Array = world.entities_of("place").filter(
			func(place: Place) -> bool: return place.is_built()
		)
		villager.walk_to(Place.nearest(others, villager, world).id, world)
	world.routine.work.hand_out_again(world)
