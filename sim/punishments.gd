extends RefCounted
## The punishment ladder (#330, decision 0058): a warning, no gifts and answers for a while,
## hardship, a sign and, as the last resort, death. Each is a power with a `step` on one villager,
## never on a child. Whoever sees one remembers it. Fear grows with every step, trust falls, and
## most of all when it was unfair. The numbers are `punishment` in the config.

const Deaths := preload("res://deaths.gd")
const Farming := preload("res://farming.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Pushback := preload("res://pushback.gd")
const Villager := preload("res://villager.gd")

const WARNING := 1
const WITHHOLDING := 2
const HARDSHIP := 3
const SIGN := 4
const SEVERE := 5

const NAMES := {
	WARNING: "a warning", WITHHOLDING: "withholding", HARDSHIP: "hardship", SIGN: "a sign"
}

## A sign strikes this far from them, in metres, or farther if they're in a house.
const STRIKES_BESIDE: Array[float] = [2.0, 3.0, 4.0, 6.0, 9.0]
const STRIKE_SPOTS := 8
const LIGHTNING := "lightning"
const LOOKS := {WARNING: "warning", SIGN: LIGHTNING, SEVERE: LIGHTNING}

## As in powers.gd, so that nothing of it gets cut.
const LONGEST_WARNING := 120

const GOD := "god"
const HELP := "help"
const MINUTES_PER_DAY := 1440

## A torn roof keeps no warmth for this long.
const ROOF_DAYS := 3

## From here on someone lives in fear: talks go worse, and scholars have fewer ideas.
const A_LOT_OF_FEAR := 0.6

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["punishment"]


## Fear wears off again, a little every day, down to what it was before.
func step(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	for villager: Villager in world.entities_of("villager"):
		if villager.usual_fear < 0.0:
			continue
		villager.set_fear(maxf(villager.fear - _rules["fear_fades"], villager.usual_fear))
		if villager.fear <= villager.usual_fear:
			villager.usual_fear = -1.0


func on_order_answered(
	world: RefCounted, villager: Villager, _order: Dictionary, outcome: String
) -> void:
	if outcome == Pushback.REFUSE:
		villager.refused_tick = world.tick


## The one rule for it: they refused an order of his lately.
func is_fair(villager: Villager, world: RefCounted) -> bool:
	if villager.refused_tick < 0:
		return false
	return world.tick - villager.refused_tick <= int(_rules["fair_days"]) * MINUTES_PER_DAY


## The steps used on them that aren't forgotten yet.
static func steps_of(villager: Villager, world: RefCounted) -> Array:
	return villager.punished_steps if world.tick < villager.punished_until else []


## For the inspector, or {} for nobody punished lately.
static func describe(villager: Villager, world: RefCounted) -> Dictionary:
	var steps := steps_of(villager, world)
	return {} if steps.is_empty() else {"step": steps.max(), "until_tick": villager.punished_until}


## Whether their household gets no gifts and no answers right now.
static func is_withheld(villager: Villager, world: RefCounted) -> bool:
	return _household(villager, world).any(
		func(one: Villager) -> bool: return world.tick < one.withheld_until
	)


static func is_afraid(villager: Villager) -> bool:
	return villager.fear >= A_LOT_OF_FEAR


## How often a scholar has ideas, as a share of the usual.
func idea_factor(villager: Villager) -> float:
	return _rules["idea_factor"] if is_afraid(villager) else 1.0


## Uses a power with a `step`. Returns {done, text} as in powers.gd.
func use(kind: Dictionary, villager: Villager, text: String, world: RefCounted) -> Dictionary:
	var step_number := int(kind["step"])
	var why_not := _why_not(step_number, villager, text, world)
	if not why_not.is_empty():
		return _no(why_not)
	villager.settle(world)
	var name := villager.name.get_slice(" ", 0)
	var was_fair := is_fair(villager, world)
	var line := ""
	# What one sees of it, and where. Withholding has nothing at that moment (#725).
	var seen := {"look": LOOKS.get(step_number, ""), "at": villager.position}
	match step_number:
		WARNING:
			line = 'The god warned %s: "%s"' % [name, text]
		WITHHOLDING:
			_withhold(villager, world)
			line = "The god turned away from %s's home" % name
		HARDSHIP:
			line = _bring_hardship(villager, name, seen, world)
			if line.is_empty():
				return _no("There's nothing that could be taken from %s." % name)
		SIGN:
			line = "Lightning struck right next to %s" % name
		SEVERE:
			line = "The god struck %s down with lightning" % name
	if not was_fair and step_number > WITHHOLDING:
		line += ", and nobody knows what for"
	if not was_fair:
		world.letters.was_hurt(villager, line, world)
	if step_number == SIGN:
		seen["at"] = _beside(villager, world)
	_remember(villager, step_number, world)
	_feel_it(villager, step_number, was_fair, line, seen, world)
	return {"done": true, "text": line if line.ends_with('"') else line + "."}


## The reason against this step for them right now, or "".
static func _why_not(
	step_number: int, villager: Villager, text: String, world: RefCounted
) -> String:
	var name := villager.name.get_slice(" ", 0)
	if world.ageing.stage_of(villager) in ["child", "small_child"]:
		return "%s is a child. Nobody punishes children." % name
	if step_number == WARNING:
		if text.is_empty():
			return "What should %s hear?" % name
		if text.length() > LONGEST_WARNING:
			return "That's too long. It has at most %d characters." % LONGEST_WARNING
	if step_number == SEVERE:
		for one: int in NAMES:
			if one not in steps_of(villager, world):
				var what := [NAMES[one], name]
				return "Death is the very last step. There hasn't been %s for %s yet." % what
		if world.tick - villager.sign_tick < MINUTES_PER_DAY:
			return "Give %s a day after the sign. Nobody dies in anger." % name
	return ""


static func _no(why: String) -> Dictionary:
	return {"done": false, "text": why}


func _remember(villager: Villager, step_number: int, world: RefCounted) -> void:
	var steps := steps_of(villager, world).duplicate()
	if step_number not in steps:
		steps.append(step_number)
	villager.punished_steps = steps
	if step_number == SIGN:
		villager.sign_tick = world.tick
	villager.punished_until = world.tick + int(_rules["remembered_days"]) * MINUTES_PER_DAY


## What they asked for is answered with no, except a cry for help.
func _withhold(villager: Villager, world: RefCounted) -> void:
	villager.withheld_until = world.tick + int(_rules["withhold_days"]) * MINUTES_PER_DAY
	var ids := _household(villager, world).map(func(one: Villager) -> String: return one.id)
	for request: Dictionary in world.requests.board.duplicate():
		var is_theirs: bool = request["askers"].all(
			func(asker: Dictionary) -> bool: return asker["villager_id"] in ids
		)
		if is_theirs and request["kind"] != HELP and request["status"] == "open":
			world.requests.answer(request["id"], "no", world)


## The first that fits: hail on the field they work at, a broken tool, or a torn roof. Returns the
## line for it, or "", and puts what one sees of it into `seen`.
func _bring_hardship(
	villager: Villager, name: String, seen: Dictionary, world: RefCounted
) -> String:
	if not villager.job.is_empty() and villager.job == Jobs.farmer():
		var fields := Farming.fields(world).filter(
			func(place: Place) -> bool: return place.crop["state"] in ["growing", "ripe"]
		)
		var field: Place = Place.nearest(fields, villager, world)
		if field != null:
			world.farming.hail(field, _rules["crop_loss"])
			seen.merge({"look": "hail", "at": field.position}, true)
			return "Hail beat down the field that %s works at" % name
	if villager.tool_uses > 0.0:
		world.tools.wear(villager, villager.tool_uses, world)
		seen["look"] = "broken_tool"
		return "%s's tool broke in their hands" % name
	var house := world.entities.get(villager.house) as Place
	if house == null:
		return ""
	house.torn_until = world.tick + ROOF_DAYS * MINUTES_PER_DAY
	seen.merge({"look": "torn_roof", "at": house.position}, true)
	return "A gust of wind tore open the roof of %s's home" % name


## Trust and fear, for them and for whoever sees it. When someone dies, it's their home that it's
## for.
func _feel_it(
	villager: Villager,
	step_number: int,
	was_fair: bool,
	line: String,
	seen: Dictionary,
	world: RefCounted
) -> void:
	var them: Array = [villager]
	var seen_by: Array = []
	if step_number == SEVERE:
		them = _household(villager, world).filter(func(o: Villager) -> bool: return o != villager)
	if step_number != WITHHOLDING:
		seen_by = world.entities_of("villager").filter(
			func(other: Villager) -> bool:
				var distance := other.position.distance_to(villager.position)
				return other != villager and other not in them and distance <= _rules["see_within"]
		)
	var trust: float = _rules["trust_fair" if was_fair else "trust_unfair"] * step_number
	var seen_trust: float = 0.0 if was_fair else _rules["trust_seen_unfair"] * step_number
	for one: Villager in them:
		_shake(one, trust, _rules["fear"] * step_number, world)
	for one: Villager in seen_by:
		_shake(one, seen_trust, _rules["fear_seen"] * step_number, world)
	if step_number == SEVERE:
		world.deaths.die(villager, Deaths.STRUCK, world)
	var ids: Array = [villager.id]
	var more := {"cause": GOD, "them": them, "near": seen_by}
	if not seen["look"].is_empty():
		more.merge(seen)
	world.happenings.tell("punished", line, ids, world, more)


## Where the lightning strikes next to them: as close as it can, and not in a building or in water.
static func _beside(villager: Villager, world: RefCounted) -> Vector2:
	for away: float in STRIKES_BESIDE:
		for i in STRIKE_SPOTS:
			var spot := villager.position + Vector2.from_angle(TAU * i / STRIKE_SPOTS) * away
			if world.can_stand_on(spot) and not _is_water(spot, world):
				return spot
	return villager.position


static func _is_water(spot: Vector2, world: RefCounted) -> bool:
	var cell: int = world.ground.cell_of(spot)
	return cell < 0 or not world.ground.is_water.is_empty() and world.ground.is_water[cell] == 1


static func _shake(villager: Villager, trust: float, fear: float, world: RefCounted) -> void:
	if world.ageing.is_small(villager):
		return
	if villager.usual_fear < 0.0:
		villager.usual_fear = villager.fear
	villager.set_trust(villager.trust - trust)
	villager.set_fear(villager.fear + fear)


static func _household(villager: Villager, world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(other: Villager) -> bool:
			return (
				other == villager or not villager.house.is_empty() and other.house == villager.house
			)
	)
