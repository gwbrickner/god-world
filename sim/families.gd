extends RefCounted
## Who a villager belongs to: their partner, parents, children and siblings (decision 0040).

const Construction := preload("res://construction.gd")
const Villager := preload("res://villager.gd")

## What the contract allows.
const MAX_KIN := 40


## Everyone with this surname: "Holts", and "Finches".
static func plural(family: String) -> String:
	var name := family.capitalize()
	for end: String in ["ch", "sh", "s", "x"]:
		if name.ends_with(end):
			return name + "es"
	return name + "s"


## As `kin` in the messages, the partner first and then by relation.
static func kin(villager: Villager, world: RefCounted) -> Array:
	var partner: Villager = world.entities.get(world.relationships.partner_of(villager.id))
	var found := []
	if partner != null:
		found.append(_kin(partner, "partner"))
		found[0]["stage"] = world.relationships.stage_of(villager.id)
	var others: Array = world.entities_of("villager")
	for relation: String in ["parent", "child", "sibling"]:
		for other: Villager in others:
			if other != villager and _is(relation, other, villager):
				found.append(_kin(other, relation))
	found.append_array(_dead_kin(villager, world))
	return found.slice(0, MAX_KIN)


## The late partner first here too. A widow who has a new partner still has them.
static func _dead_kin(villager: Villager, world: RefCounted) -> Array:
	var found := []
	for relation: String in ["partner", "parent", "child", "sibling"]:
		for one: Dictionary in world.deaths.dead:
			if not _was(relation, one, villager):
				continue
			var about := {"villager_id": one["id"], "name": one["name"], "relation": relation}
			if relation == "partner":
				about["stage"] = world.relationships.MARRIED
			found.append(about.merged({"dead": true}))
	return found


static func _was(relation: String, one: Dictionary, villager: Villager) -> bool:
	match relation:
		"partner":
			return one["partner"] == villager.id
		"parent":
			return one["id"] in villager.parents
		"child":
			return villager.id in one["parents"]
	return villager.parents.any(func(id: String) -> bool: return id in one["parents"])


## Where a child lives after a parent died: at home while the other one is there, else with
## the nearest relative, or in the house with the most free beds.
static func home_for(child: Villager, world: RefCounted) -> String:
	if not parents_of(child, world).is_empty():
		return child.house
	var grandparents := []
	for id in child.parents:
		grandparents.append_array(_parents_of_id(id, world))
	var adults: Array = world.entities_of("villager").filter(world.ageing.thinks_freely)
	var relatives := adults.filter(_has_parent_in.bind(child.parents))  # brothers and sisters
	relatives.append_array(adults.filter(func(v: Villager) -> bool: return v.id in grandparents))
	relatives.append_array(adults.filter(_has_parent_in.bind(grandparents)))  # uncles and aunts
	return _roomiest_house(child, world) if relatives.is_empty() else relatives[0].house


static func _has_parent_in(villager: Villager, ids: Array) -> bool:
	return villager.parents.any(func(id: String) -> bool: return id in ids)


static func _parents_of_id(id: String, world: RefCounted) -> Array:
	var villager := world.entities.get(id) as Villager
	return world.deaths.find(id).get("parents", []) if villager == null else villager.parents


static func _roomiest_house(child: Villager, world: RefCounted) -> String:
	var best := child.house
	var most := -INF
	for house: RefCounted in world.entities_of("place"):
		if "sleep" not in house.provides or not house.is_built():
			continue
		var free: int = beds_in(house)
		for villager: Villager in world.entities_of("villager"):
			free -= int(villager != child and villager.house == house.id)
		if free > most:
			most = free
			best = house.id
	return best


## Too close to be a couple: one descends from the other, or they share a parent or a
## grandparent. So siblings, cousins, uncles and aunts are too.
static func are_related(a: Villager, b: Villager, world: RefCounted) -> bool:
	if b.id in _ancestors(a.id, 4, world) or a.id in _ancestors(b.id, 4, world):
		return true
	var theirs := _ancestors(b.id, 2, world)
	return _ancestors(a.id, 2, world).any(func(id: String) -> bool: return id in theirs)


## Their parents, grandparents and so on, up to so many generations back, dead or alive.
static func _ancestors(id: String, generations: int, world: RefCounted) -> Array:
	var found := []
	var last := [id]
	for i in generations:
		var before := []
		for one: String in last:
			before.append_array(_parents_of_id(one, world))
		found.append_array(before)
		last = before
	return found


## The houses that were always there have as many as one that villagers build.
static func beds_in(house: RefCounted) -> int:
	if not house.shelter.is_empty():
		return house.shelter["beds"]
	var id: String = "house" if house.building.is_empty() else house.building
	return int(Construction.kind(id)["place"].get("beds", 0))


## The ones who are here, the one they like most first.
static func parents_of(villager: Villager, world: RefCounted) -> Array:
	var ranked := []
	for id in villager.parents:
		var parent := world.entities.get(id) as Villager
		if parent != null:
			ranked.append([-world.relationships.score(villager, parent), id, parent])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a.slice(0, 2) < b.slice(0, 2))
	return ranked.map(func(row: Array) -> Villager: return row[2])


## Their living family who are grown up and well, a partner first.
static func adults_of(villager: Villager, world: RefCounted) -> Array:
	var found := []
	for one: Dictionary in kin(villager, world):
		var relative := world.entities.get(one["villager_id"]) as Villager
		if relative == null or world.ageing.stays_home(relative):
			continue
		if world.ageing.thinks_freely(relative):
			found.append(relative)
	return found


## Who a child spends the day with: a parent who is up and about. Null for anyone else.
static func guide_of(villager: Villager, world: RefCounted) -> Villager:
	if world.ageing.stage_of(villager) != "child" or world.ageing.stays_home(villager):
		return null
	for parent: Villager in parents_of(villager, world):
		if not world.ageing.stays_home(parent) and parent.activity != "sleep":
			return parent
	return null


## Whether `other` is their parent, child or sibling. One shared parent makes a sibling.
static func _is(relation: String, other: Villager, villager: Villager) -> bool:
	match relation:
		"parent":
			return other.id in villager.parents
		"child":
			return villager.id in other.parents
	return villager.parents.any(func(id: String) -> bool: return id in other.parents)


static func _kin(other: Villager, relation: String) -> Dictionary:
	return {"villager_id": other.id, "name": other.name, "relation": relation}


## A number for every family that has ever lived here, for good (#533): their colour goes by it, on
## clothes, flags and old patches. New ones get theirs when they come. In a world from before there
## were numbers the living go first, by name, as the app had coloured them.
static func number_all(world: RefCounted) -> void:
	var names := []
	for villager: Villager in world.entities_of("villager"):
		if villager.family not in names:
			names.append(villager.family)
	names.sort()
	for one: Dictionary in world.deaths.dead:
		names.append(one["family"])
	for family: String in names:
		if not family.is_empty() and family not in world.family_numbers:
			world.family_numbers[family] = world.family_numbers.size()
