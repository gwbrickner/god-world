extends RefCounted
## Powers that the god types instead of tapping (#434): what a command can ask for, and how a
## confirmed one is used. Everything goes through powers.use(), so a typed power does the same as a
## tapped one and has the same reasons when it can't.

const Construction := preload("res://construction.gd")
const Farming := preload("res://farming.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

const SPOT := "spot"
const PLACE := "place"
const SITE := "site"

## Several that can't be undone, in one command.
const ALL_OF_IT := "Yes, all of it, for good"

## Beside a place: so many ways to go, and so far from its edge at first and at most, in metres.
const WAYS := 16
const NEAREST := 1.5
const FARTHEST := 14.0
const STEP := 2.5


## As `powers` of a god_command. A power for which there's nothing to choose right now, like a
## blessing without a building site, is left out.
static func menu(world: RefCounted) -> Array:
	var found := []
	for power: Dictionary in world.powers.describe():
		var entry := {}
		for field: String in ["id", "label", "line", "needs", "dangerous", "count", "asks"]:
			if field in power:
				entry[field] = power[field]
		if power["needs"] in [SPOT, PLACE]:
			var places := _places_for(power, world)
			if places.is_empty():
				continue
			entry["targets"] = places.map(
				func(place: Place) -> Dictionary: return {"id": place.id, "label": place.label}
			)
		found.append(entry)
	return found


static func _places_for(power: Dictionary, world: RefCounted) -> Array:
	if power["needs"] == SPOT:
		return world.entities_of("place").filter(
			func(place: Place) -> bool: return place.is_built()
		)
	return Construction.sites(world) if power.get("on", "") == SITE else Farming.fields(world)


## What the button says that confirms these, or "" when nothing in it is dangerous.
static func confirm_text(wishes: Array, world: RefCounted) -> String:
	var texts := PackedStringArray()
	for wish: Dictionary in wishes:
		var text: String = world.powers.confirm_text(wish["power"])
		var whom := world.entities.get(wish.get("target", "")) as Villager
		if not text.is_empty():
			var name := "somebody" if whom == null else Wording.name_of(whom, world)
			texts.append(text.replace("{name}", name))
	return ALL_OF_IT if texts.size() > 1 else "".join(texts)


## Uses one of god_orders' `powers`. Returns "" or why it couldn't.
static func use(wish: Dictionary, world: RefCounted) -> String:
	var kind := {}
	for power: Dictionary in world.powers.describe():
		if power["id"] == wish["power"]:
			kind = power
	var tap := {"power": wish["power"]}
	for field: String in ["count", "text", "hour"]:
		if field in wish:
			tap[field] = wish[field]
	if kind.get("needs", "") != SPOT:
		if "target" in wish:
			tap["target"] = wish["target"]
		var result: Dictionary = world.powers.use(tap, world)
		return "" if result["done"] else result["text"]
	var beside := world.entities.get(wish.get("target", "")) as Place
	if beside == null:
		return "There's no such place."
	return _use_beside(beside, tap, kind.get("reach", 0.0), world)


## At the nearest spot beside a place where it works, on the side of the village first. `reach` is
## how far the power goes, so that a hill has room.
static func _use_beside(beside: Place, tap: Dictionary, reach: float, world: RefCounted) -> String:
	var why_not := ""
	var inward := (-beside.position).angle() if beside.position != Vector2.ZERO else 0.0
	var off := NEAREST + reach
	while off <= FARTHEST + reach:
		for i in WAYS:
			var turn := ceilf(i / 2.0) * (1.0 if i % 2 else -1.0) * TAU / WAYS
			var at := beside.position + Vector2.from_angle(inward + turn) * (beside.room() + off)
			var result: Dictionary = world.powers.use(
				tap.merged({"at": {"x": at.x, "z": at.y}}), world
			)
			if result["done"]:
				return ""
			why_not = result["text"]
		off += STEP
	return why_not
