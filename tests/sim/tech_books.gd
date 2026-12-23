extends RefCounted
## For the long village runs: when each tech is learned (#439). There's no model in them, so
## every idea that a scholar would be asked for counts as one that leads nowhere new, which earns
## `scholar_points`. With the real model some earn more (`idea_points`), so this is rather slow.

const MINUTES_PER_YEAR := 40 * 1440.0


func _init(world: RefCounted) -> void:
	world.idea_due.connect(
		func(w: RefCounted, _who: RefCounted) -> void: w.techs.add_scholar_points(w)
	)


## id -> in which year, as in 3.2.
static func learned(world: RefCounted) -> Dictionary:
	var found := {}
	for id: String in world.techs.known:
		found[id] = snappedf(world.techs.known[id] / MINUTES_PER_YEAR, 0.1)
	return found


## id -> how much of its cost the ones have that they're still at.
static func under_way(world: RefCounted) -> Dictionary:
	var found := {}
	for id: String in world.techs.learnable():
		found[id] = snappedf(world.techs._share_done(id), 0.01)
	return found
