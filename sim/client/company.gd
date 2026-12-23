extends RefCounted
## Who stands with whom, and how one sees it (#532): friends and couples closer, rivals a step
## apart, and somebody who comforts beside whoever mourns. The sim says who matters most to whom
## in `beside`, `mourns` and `feels`. The movements are the artist's (look/stances.gd).

const Person := preload("res://client/person.gd")
const ViewModel := preload("res://client/view_model.gd")

## The sim's words for it, and the stances they are.
const STANCES := {"friend": "friend", "couple": "couple", "rival": "rival", "comforts": "comfort"}
const GRIEF := "grief"
## How they look up when he does something near, by how they feel about him.
const REACTIONS := {"trust": "smile_up", "fear": "flinch"}
## How near that is, in metres, and the longest that somebody takes to notice.
const NOTICES := 14.0
const NOTICES_AFTER := 0.9
## Farther apart than this they aren't together, in metres.
const REACH := 3.5
## And farther apart than this one doesn't see it, however they feel about each other.
const SEEN_WITHIN := 2.0
## Up to the first share of its time a gesture begins, and from the second on it ends.
const BEGINS := 0.3
const ENDS := 0.75
## While they do these they can take a step toward each other. "" is just standing there.
const FREE: Array[String] = ["", "talk", "think", "stand", "mourn"]


## Where everybody wants to stand who's with somebody: id -> [where, which way they look, in
## radians]. It comes from where the sim has them, so it stays the same until they go. `at_work`
## has the places of those who work at something: they stay, and the other one comes.
static func places(
	model: ViewModel, bodies: Dictionary[String, Node3D], at_work: Dictionary
) -> Dictionary:
	var found := {}
	for id in model.villagers:
		var one := model.villagers[id]
		var other: String = one.beside.get("id", "")
		if id in found or other in found or id in at_work or other not in model.villagers:
			continue
		var there: Vector2 = at_work.get(other, model.villagers[other].to)
		var person := bodies.get(id) as Person
		var partner := bodies.get(other) as Person
		if person == null or partner == null or one.to.distance_to(there) > REACH:
			continue
		if not _is_free(one) or not _is_free(model.villagers[other]):
			continue
		var way := (there - one.to).normalized()
		if way.is_zero_approx():
			way = Vector2.from_angle(TAU * (id.hash() % 100) / 100.0)
		var about := person.together(STANCES.get(one.beside["how"], "friend"), partner)
		var middle := (one.to + there) / 2.0
		if other in at_work:
			middle = there - way * about[0] / 2.0
		var turn := atan2(way.x, way.y)
		found[id] = [middle - way * about[0] / 2.0, turn + about[1]]
		if other not in at_work:
			found[other] = [middle + way * about[0] / 2.0, turn + PI - about[1]]
	return found


static func _is_free(villager: ViewModel.Villager) -> bool:
	return not villager.is_inside and villager.doing in FREE


## The stance for somebody, and with whom: [word, id], or ["", ""].
static func stance(villager: ViewModel.Villager) -> Array:
	var other: String = villager.beside.get("id", "")
	if villager.mourns:
		return [GRIEF, other]
	return [STANCES.get(villager.beside.get("how", ""), ""), other]


## A gesture that lasts longer: it begins and ends as fast as ever, and only what's in between goes
## on. Its moments are shares of its time.
static func lasting(gesture: Dictionary, seconds: float) -> Dictionary:
	var own: float = gesture["seconds"]
	if seconds <= own:
		return gesture
	var shrinks := own / seconds
	var made := gesture.duplicate(true)
	made["seconds"] = seconds
	made["starts"] = gesture.get("starts", 0.0) * shrinks
	for bone: String in made["moments"]:
		for moment: Array in made["moments"][bone]:
			var at: float = moment[0]
			if at <= BEGINS:
				moment[0] = at * shrinks
			elif at >= ENDS:
				moment[0] = 1.0 - (1.0 - at) * shrinks
			else:
				var to := 1.0 - (1.0 - ENDS) * shrinks
				moment[0] = lerpf(BEGINS * shrinks, to, (at - BEGINS) / (ENDS - BEGINS))
	return made
