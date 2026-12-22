extends RefCounted
## Who a child becomes (decision 0040).

## How far a trait can end up from what the parents have, either way. A placeholder.
const SURPRISE := 0.1


## A child's traits from those of its two parents: each somewhere between theirs, and a little
## off. The same `rng` state always gives the same child.
static func inherit(a: Dictionary, b: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var ids := a.merged(b).keys()
	ids.sort()
	var traits := {}
	for id: String in ids:
		var from_a: float = a.get(id, b.get(id))
		var from_b: float = b.get(id, a.get(id))
		var mixed := lerpf(from_a, from_b, rng.randf()) + rng.randf_range(-SURPRISE, SURPRISE)
		# Through text, so that it's exactly the same after a save and load.
		traits[id] = ("%.2f" % clampf(mixed, 0.0, 1.0)).to_float()
	return traits
