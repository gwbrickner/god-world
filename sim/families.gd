extends RefCounted
## Who a villager belongs to: their partner, parents, children and siblings (decision 0040).

const Villager := preload("res://villager.gd")

## What the contract allows.
const MAX_KIN := 40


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
	return found.slice(0, MAX_KIN)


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
