extends RefCounted
## Grudges between people, feuds between their families, and the ties of marriage (decision 0046,
## #339). A quarrel between two who can't stand each other, or a broken engagement, leaves a
## grudge between them. Part of it spreads to their families, and to the families tied to those
## by a marriage. When two families have enough against each other, they feud: they keep apart,
## get along worse and rarely court across, until it fades or someone makes peace. Nobody ever
## gets hurt. The numbers are `feuds` in the config, and `on` turns it off.

const Ageing := preload("res://ageing.gd")
const Families := preload("res://families.gd")
const Villager := preload("res://villager.gd")

## A tense talk is a quarrel for two who feel like this about each other, or worse.
const DISLIKE := -0.4

## The families tied to one side take this much of a grudge, next to that side's own family.
const TIED_SHARE := 0.5

## From this many villagers on, there's no limit to how many feuds there are at once.
const BIG_VILLAGE := 30

const MINUTES_PER_HOUR := 60
const HOURS_PER_DAY := 24.0

## Grudges go in steps this small, so that a save has them exactly. Below FORGOTTEN they're gone.
const STEP := 1.0 / 65536.0
const FORGOTTEN := 0.01

var is_on := true

## "ana tom" -> from 0 to 1, for two villagers, and "fenn holt" for two families.
var people: Dictionary = {}
var families: Dictionary = {}

## The pairs of families that are feuding, as in `families`.
var feuding: Array = []

var _rules: Dictionary
var _flared_day := -1  # one gathering a day can flare up


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["feuds"]
	is_on = _rules["on"]


static func _key(a: String, b: String) -> String:
	return "%s %s" % ([a, b] if a < b else [b, a])


## Something bad happened between two villagers.
func add(a: Villager, b: Villager, grudge: float, world: RefCounted) -> void:
	if not is_on:
		return
	_change(people, _key(a.id, b.id), grudge)
	if a.family == b.family or a.family.is_empty() or b.family.is_empty():
		return
	var spread: float = grudge * _rules["spreads"]
	_change(families, _key(a.family, b.family), spread)
	for sides: Array in [[a.family, b.family], [b.family, a.family]]:
		for tied: String in tied_to(sides[0], world):
			if tied != sides[1] and not are_tied(tied, sides[1], world):
				_change(families, _key(tied, sides[1]), spread * TIED_SHARE)


static func _change(grudges: Dictionary, key: String, by: float) -> void:
	var grudge := clampf(snappedf(grudges.get(key, 0.0) + by, STEP), 0.0, 1.0)
	if grudge < FORGOTTEN:
		grudges.erase(key)
	else:
		grudges[key] = grudge


func talked(a: Villager, b: Villager, tone: String, world: RefCounted) -> void:
	if tone == "tense" and world.relationships.score(a, b) <= DISLIKE:
		add(a, b, _rules["quarrel_grudge"], world)


func broke_engagement(a: Villager, b: Villager, world: RefCounted) -> void:
	add(a, b, _rules["engagement_grudge"], world)


## Someone was good to a member of the other family. `share` of the usual.
func made_peace(a: Villager, b: Villager, share := 1.0) -> void:
	_change(people, _key(a.id, b.id), -_rules["kindness"] * share)
	if a.family != b.family:
		_change(families, _key(a.family, b.family), -_rules["kindness"] * share)


## The families that a marriage ties to this one.
static func tied_to(family: String, world: RefCounted) -> Array:
	var found := {}
	for villager: Villager in world.entities_of("villager"):
		if villager.family != family or world.relationships.stage_of(villager.id) != "married":
			continue
		var partner := world.entities.get(world.relationships.partner_of(villager.id)) as Villager
		if partner != null and partner.family != family and not partner.family.is_empty():
			found[partner.family] = true
	var tied := found.keys()
	tied.sort()
	return tied


static func are_tied(one: String, other: String, world: RefCounted) -> bool:
	return other in tied_to(one, world)


func are_feuding(a: Villager, b: Villager) -> bool:
	return not feuding.is_empty() and _key(a.family, b.family) in feuding


## How much more two have to like each other before they court.
func extra_for_courting(a: Villager, b: Villager) -> float:
	return _rules["courting_extra"] if are_feuding(a, b) else 0.0


## How much a warm talk helps, as a share of the usual.
func warmth(a: Villager, b: Villager) -> float:
	return 0.5 if are_feuding(a, b) else 1.0


## These places without the ones where someone of a feuding family is, unless that's all.
func keep_apart(villager: Villager, places: Array, world: RefCounted) -> Array:
	if feuding.is_empty():
		return places
	var taken := {}
	for other: Villager in world.entities_of("villager"):
		if are_feuding(villager, other):
			taken[other.destination if other.is_walking() else other.place] = true
	var others := places.filter(func(place: RefCounted) -> bool: return place.id not in taken)
	return places if others.is_empty() else others


## Once a tick, after everyone has done what they do.
func step(world: RefCounted) -> void:
	if not is_on or world.routine == null:
		return
	if world.tick % MINUTES_PER_HOUR == 0:
		for villager: Villager in world.entities_of("villager"):
			_note_care(villager, world)
		if not feuding.is_empty():
			_may_flare_up(world)
	if world.routine.is_waking_time(world):
		_fade()
		_forget_the_gone(world)
		_start_and_end(world)


## A whole day at someone's bedside is as good as it gets.
func _note_care(villager: Villager, world: RefCounted) -> void:
	if villager.order.get("id") != Ageing.CARE_FOR or villager.is_walking():
		return
	var patient := world.entities.get(villager.order["target"]) as Villager
	if patient != null:
		made_peace(villager, patient, 1.0 / HOURS_PER_DAY)


## Two of them at the same funeral or wedding may start a quarrel, once per gathering.
func _may_flare_up(world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	var guests: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.activity in ["funeral", "wedding"]
	)
	if guests.is_empty() or _flared_day == today:
		return
	_flared_day = today
	for pair: String in feuding:
		if Ageing.roll(pair, "flares up %d" % today, world) >= _rules["flare_chance"]:
			continue
		var sides := pair.split(" ")
		var a := _first_of(sides[0], guests)
		var b := _first_of(sides[1], guests)
		if a == null or b == null:
			continue
		add(a, b, _rules["flare_grudge"], world)
		world.relationships.nudge(a, b, "tense")
		var names := [a.name.get_slice(" ", 0), b.name.get_slice(" ", 0), a.activity]
		var line := "%s and %s quarreled at the %s" % names
		world.happenings.tell("quarrel", line, [a.id, b.id], world, {"where": a.place})


static func _first_of(family: String, guests: Array) -> Villager:
	for villager: Villager in guests:
		if villager.family == family:
			return villager
	return null


func _fade() -> void:
	for grudges: Dictionary in [people, families]:
		for key: String in grudges.keys():
			_change(grudges, key, -grudges[key] * _rules["fade_per_day"])


## A family with nobody left has no feuds and no grudges. Nobody made peace, so there's no line.
func _forget_the_gone(world: RefCounted) -> void:
	for pair: String in families.keys() + feuding:
		if not _are_both_here(pair, world):
			families.erase(pair)
			feuding.erase(pair)


func _start_and_end(world: RefCounted) -> void:
	for pair: String in feuding.duplicate():
		if families.get(pair, 0.0) < _rules["ends_at"]:
			_end(pair, "made peace", world)
	var angriest := families.keys()
	angriest.sort_custom(
		func(a: String, b: String) -> bool: return [-families[a], a] < [-families[b], b]
	)
	var most: int = _rules["most"]
	if world.entities_of("villager").size() >= BIG_VILLAGE:
		most = angriest.size()
	for pair: String in angriest:
		var has_reason: bool = families[pair] >= _rules["starts_at"] and pair not in feuding
		if has_reason and feuding.size() < most and _are_both_here(pair, world):
			feuding.append(pair)
			world.happenings.tell("feud", "%s are feuding" % _names(pair), [], world)


func _end(pair: String, how: String, world: RefCounted) -> void:
	feuding.erase(pair)
	world.happenings.tell("feud", "%s %s" % [_names(pair), how], [], world)


static func _are_both_here(pair: String, world: RefCounted) -> bool:
	var everyone: Array = world.entities_of("villager")
	return Array(pair.split(" ")).all(
		func(family: String) -> bool: return _first_of(family, everyone) != null
	)


static func _names(pair: String) -> String:
	var sides := pair.split(" ")
	return "The %s and the %s" % [Families.plural(sides[0]), Families.plural(sides[1])]


## A wedding between two families ends what was between them.
func on_wedding(a: Villager, b: Villager, world: RefCounted) -> void:
	people.erase(_key(a.id, b.id))
	var pair := _key(a.family, b.family)
	families.erase(pair)
	if pair in feuding:
		_end(pair, "made peace with a wedding", world)


## Someone died: nobody holds anything against them anymore.
func forget(id: String) -> void:
	for key: String in people.keys():
		if id in key.split(" "):
			people.erase(key)


## The families that someone's own is feuding with, like "the Fenns".
func texts(villager: Villager) -> Array:
	var found := []
	for pair: String in feuding:
		var sides := Array(pair.split(" "))
		if villager.family in sides:
			sides.erase(villager.family)
			found.append("the %s" % Families.plural(sides[0]))
	return found


func save_state() -> Dictionary:
	return {
		"people": people.duplicate(),
		"families": families.duplicate(),
		"feuding": feuding.duplicate(),
		"flared_day": _flared_day,
	}


func load_state(saved: Dictionary) -> void:
	people = saved.get("people", {}).duplicate()
	families = saved.get("families", {}).duplicate()
	feuding = saved.get("feuding", []).duplicate()
	_flared_day = int(saved.get("flared_day", -1))
