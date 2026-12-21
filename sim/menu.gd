extends RefCounted
## Menus for the AI to choose from (core rule 1), made from content and from
## what's in the world right now.


## One entry per kind of thing to do, each with what it can be about. A kind with
## nothing to be about is left out. `except` is an entity nobody can choose.
static func entries(kinds: Array, world: RefCounted, except := "") -> Array:
	var menu := []
	for kind: Dictionary in kinds:
		var entry := {"id": kind["id"], "hint": kind["hint"]}
		if kind["target"] != "none":
			entry["targets"] = _targets(kind["target"], world, except)
			if entry["targets"].is_empty():
				continue
		menu.append(entry)
	return menu


## Whether a choice is on the menu. `target` is null for a kind that takes none.
static func has_choice(menu: Array, id: String, target: Variant) -> bool:
	for entry: Dictionary in menu:
		if entry["id"] != id:
			continue
		if "targets" not in entry:
			return target == null
		return entry["targets"].any(func(t: Dictionary) -> bool: return t["id"] == target)
	return false


static func _targets(kind: String, world: RefCounted, except: String) -> Array:
	var targets := []
	for entity: RefCounted in world.entities_of(kind):
		if entity.id != except:
			var label: String = entity.label if kind == "place" else entity.name
			targets.append({"id": entity.id, "label": label})
	return targets
