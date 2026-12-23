extends RefCounted
## Cloaks that are handed down (#533). When a parent dies, their eldest grown child gets their cloak
## and sews on a patch in the colour of their own family. From then on it goes on like that, with
## one more patch each time. It's worn on cold days, but keeps nobody warmer: it's a memory. Each
## is a row in `belongings.things` with `patches`, a family for each time it was handed down. While
## `is_kept`, nobody wears it: it `waits_for` one of these children to be grown.

const Villager := preload("res://villager.gd")

const CLOAK := "cloak"
const WHAT := "a cloak"
const MINUTES_PER_HOUR := 60
## The app shows so many patches, the newest ones.
const MOST_SHOWN := 4


## Once an hour. At midnight, cloaks that are kept go to a child who's grown now.
static func step(world: RefCounted) -> void:
	var minute: int = world.calendar.minute_of_day(world.tick)
	if minute % MINUTES_PER_HOUR != 0:
		return
	_remember(world)
	if minute != 0:
		return
	for cloak in _all(world):
		if cloak["is_kept"]:
			var heir := _first_without(_grown(cloak["waits_for"], world), world)
			if heir != null:
				_give(cloak, heir)
				_tell(_line(heir, cloak, "has"), heir, world)


## Someone died, and nobody knows of it yet. Returns what to tell once they do, as
## [kind, line, whose].
static func inherit(dead: Villager, world: RefCounted) -> Array:
	var lines := []
	var partner: Villager = null
	if world.relationships.stage_of(dead.id) == world.relationships.MARRIED:
		partner = world.entities.get(world.relationships.partner_of(dead.id))
	var children: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return dead.id in villager.parents
	)
	var ids: Array = children.map(func(child: Villager) -> String: return child.id)
	var had := _all(world).filter(func(cloak: Dictionary) -> bool: return cloak["owner"] == dead.id)
	if not had.any(func(cloak: Dictionary) -> bool: return not cloak["is_kept"]):
		if not children.is_empty():
			had.append(_new_from(dead, world))
	for cloak: Dictionary in had:
		# One that they only kept is still for the same children.
		var for_whom: Array = cloak["waits_for"] if cloak["is_kept"] else ids
		var line := _pass_on(cloak, for_whom, dead, partner, world)
		if not line.is_empty():
			lines.append(line)
	return lines


static func _pass_on(
	cloak: Dictionary, for_whom: Array, dead: Villager, partner: Villager, world: RefCounted
) -> Array:
	var heir := _first_without(_grown(for_whom, world), world)
	if heir != null:
		_give(cloak, heir)
		return ["inherited", _line(heir, cloak, "has"), heir.id]
	var living := _eldest_first(for_whom, world)
	living = living.filter(func(one: Villager) -> bool: return not _is_grown(one, world))
	var keeper: Villager = partner
	if keeper == null and not living.is_empty():
		keeper = living[0]
	if keeper != null and (not living.is_empty() or not cloak["patches"].is_empty()):
		cloak["owner"] = keeper.id
		cloak["is_kept"] = true
		cloak["waits_for"] = for_whom.duplicate()
		return ["inherited", _line(keeper, cloak, "keeps"), keeper.id]
	world.belongings.things.erase(cloak)
	if cloak["patches"].is_empty():
		return []  # just the one they always had
	var line := "%s was buried in the cloak that was %s" % [_first(dead.name), _whose(cloak, dead)]
	return ["buried_in_cloak", line, dead.id]


static func _new_from(dead: Villager, world: RefCounted) -> Dictionary:
	var cloak := {
		"kind": CLOAK,
		"what": WHAT,
		"owner": dead.id,
		"owners": [[dead.name, dead.family]],
		"is_heirloom": true,
		"is_broken": false,
		"patches": [],
		"is_kept": false,
		"waits_for": [],
		"is_told": false,
	}
	world.belongings.things.append(cloak)
	return cloak


static func _give(cloak: Dictionary, heir: Villager) -> void:
	cloak["owner"] = heir.id
	cloak["owners"].append([heir.name, heir.family])
	cloak["patches"].append(heir.family)
	cloak["is_kept"] = false
	cloak["waits_for"] = []
	cloak["is_told"] = false


## Who wears one right now, as `cloak` in a snapshot, by villager id. Nobody unless it's cold.
static func worn(world: RefCounted) -> Dictionary:
	var found := {}
	if world.cold.is_cold(world):
		for cloak in _all(world):
			if not cloak["is_kept"]:
				found[cloak["owner"]] = {"patches": cloak["patches"].slice(-MOST_SHOWN)}
	return found


## On the first cold day they remember whose it was.
static func _remember(world: RefCounted) -> void:
	if not world.cold.is_cold(world):
		return
	for cloak in _all(world):
		var owner := world.entities.get(cloak["owner"]) as Villager
		if owner != null and not cloak["is_kept"] and not cloak["is_told"]:
			cloak["is_told"] = true
			_tell(_line(owner, cloak, "wears"), owner, world)


static func _all(world: RefCounted) -> Array:
	return world.belongings.things.filter(
		func(thing: Dictionary) -> bool: return thing["kind"] == CLOAK
	)


static func _worn_by(villager: Villager, world: RefCounted) -> Dictionary:
	for cloak in _all(world):
		if cloak["owner"] == villager.id and not cloak["is_kept"]:
			return cloak
	return {}


## Whoever has one keeps the older one, so it goes to the next.
static func _first_without(people: Array, world: RefCounted) -> Villager:
	for villager: Villager in people:
		if _worn_by(villager, world).is_empty():
			return villager
	return null


static func _grown(ids: Array, world: RefCounted) -> Array:
	return _eldest_first(ids, world).filter(
		func(villager: Villager) -> bool: return _is_grown(villager, world)
	)


static func _is_grown(villager: Villager, world: RefCounted) -> bool:
	return world.ageing.stage_of(villager) != "child"


static func _eldest_first(ids: Array, world: RefCounted) -> Array:
	var found: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.id in ids
	)
	found.sort_custom(
		func(a: Villager, b: Villager) -> bool: return [-a.age, a.id] < [-b.age, b.id]
	)
	return found


static func _line(villager: Villager, cloak: Dictionary, does: String) -> String:
	return "%s %s the cloak that was %s" % [_first(villager.name), does, _whose(cloak, villager)]


## "Hanne's and Oskar's", the last two before this one.
static func _whose(cloak: Dictionary, now: Villager = null) -> String:
	var owners: Array = cloak["owners"]
	if now != null and not cloak["is_kept"]:
		owners = owners.slice(0, -1)
	var names := owners.slice(-2).map(func(one: Array) -> String: return "%s's" % _first(one[0]))
	return " and ".join(names)


static func _first(name: String) -> String:
	return name.get_slice(" ", 0)


static func _tell(line: String, whose: Villager, world: RefCounted) -> void:
	world.happenings.tell("inherited", line, [whose.id], world)
