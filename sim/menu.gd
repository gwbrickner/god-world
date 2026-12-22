extends RefCounted
## Menus for the AI to choose from (core rule 1), made from content and from
## what's in the world right now.

const Construction := preload("res://construction.gd")
const Jobs := preload("res://jobs.gd")


## One entry per kind of thing to do, each with what it can be about. A kind with
## nothing to be about is left out. `except` is an entity nobody can choose, and
## `is_possible`, if given, says whether a kind can be about an entity.
static func entries(
	kinds: Array, world: RefCounted, except := "", is_possible := Callable()
) -> Array:
	var menu := []
	for kind: Dictionary in kinds:
		var targets := []
		if kind["target"] == "job":
			menu.append({"id": kind["id"], "hint": kind["hint"], "targets": Jobs.choices()})
			continue
		if kind["target"] == "building":
			menu.append(Construction.menu_entry(kind, world))
			continue
		if kind["target"] == "project":
			targets = Construction.sites(world)
			if targets.is_empty():
				continue
		elif kind["target"] != "none":
			targets = world.entities_of(kind["target"]).filter(
				func(entity: RefCounted) -> bool:
					return (
						entity.id != except
						and (entity.kind != "villager" or not world.ageing.is_small(entity))
						and (entity.kind != "place" or entity.is_built())
						and (not is_possible.is_valid() or is_possible.call(kind, entity))
					)
			)
			if targets.is_empty():
				continue
		menu.append(entry(kind, targets))
	return menu


## `targets` are the places or villagers it can be about, if any.
static func entry(kind: Dictionary, targets: Array) -> Dictionary:
	var made := {"id": kind["id"], "hint": kind["hint"]}
	if not targets.is_empty():
		made["targets"] = targets.map(
			func(entity: RefCounted) -> Dictionary:
				var label: String = entity.label if entity.kind == "place" else entity.name
				return {"id": entity.id, "label": label}
		)
	return made


## Whether a choice is on the menu. `target` is null for a kind that takes none.
static func has_choice(menu: Array, id: String, target: Variant) -> bool:
	for option: Dictionary in menu:
		if option["id"] != id:
			continue
		if "targets" not in option:
			return target == null
		return option["targets"].any(func(t: Dictionary) -> bool: return t["id"] == target)
	return false
