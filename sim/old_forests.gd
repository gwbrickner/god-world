extends RefCounted
## A world from before there were wild things (#727) can have forests that the god planted, each a
## place of its own like "forest_2". They become trees, and whoever meant one of them means "the
## forest" from now on.

const Clearing := preload("res://clearing.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const WildPlanting := preload("res://wild_planting.gd")

const FOREST := "forest_1"
const LIKE := "forest_"
const FISHED := {"fishing_spot": "shoals", "shell_beach": "shell_sands"}


static func become_trees(world: RefCounted) -> void:
	var forest := world.entities.get(FOREST) as Place
	if forest == null or forest.wild.is_empty():
		return
	for place: Place in world.entities_of("place"):
		if place == forest or not place.id.begins_with(LIKE) or not place.wild.is_empty():
			continue
		for villager: Villager in world.entities_of("villager"):
			_mean_the_forest(villager, place.id)
		world.planting.move_to(place.id, FOREST)
		Clearing.remove(place, world)
		WildPlanting.plant_wood(place.position, int(place.left), world)


## The fishing spot and the shell beach had fish of their own before there were shoals.
static func fish_elsewhere(world: RefCounted) -> void:
	for id: String in FISHED:
		var place := world.entities.get(id) as Place
		if place == null or place.resource.is_empty() or FISHED[id] not in world.entities:
			continue
		place.resource = {}
		for villager: Villager in world.entities_of("villager"):
			for about: Dictionary in (
				[villager.order, villager.task] + villager.goals + villager.habits
			):
				if about.get("target", "") == id and about.get("id", "") == "gather":
					about["target"] = FISHED[id]


static func _mean_the_forest(villager: Villager, id: String) -> void:
	for about: Dictionary in [villager.order, villager.task] + villager.goals + villager.habits:
		if about.get("target", "") == id:
			about["target"] = FOREST
