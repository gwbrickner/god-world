extends RefCounted
## How a talk goes (#395), by rule and before anyone thinks about it: how well the two fit, how
## they feel about each other, what kind of day they're having, and some luck. The model only
## writes the words to match. That changes how they feel about each other, so that friends,
## sweethearts and rivals come about by themselves, also without a model. The numbers are `talks`
## in the config. With `on` off, the model says how a talk went, as before.

const Ageing := preload("res://ageing.gd")
const Punishments := preload("res://punishments.gd")
const Relationships := preload("res://relationships.gd")
const Villager := preload("res://villager.gd")

const NEUTRAL := "neutral"

## Two people picked at random are about this much alike.
const USUAL_LIKENESS := 0.78

## How much worse a talk goes with someone who lives in fear of the god.
const FEAR_IN_A_TALK := 0.1

const LEAST_CHANCE := 0.02
const MOST_CHANCE := 0.9

## The same two don't start another talk for so many hours, and in a day at most so many of theirs
## are worth a thought, and a line in the history (#770). Placeholders.
const AGAIN_HOURS := 6
const MOST_THOUGHTS := 3
const MOST_TOLD := 2

const TICK := 0
const DAY := 1
const COUNT := 2
const MINUTES_PER_HOUR := 60

var is_on := true

## How the talk that just started goes. Only for whoever listens to `talk_started`.
var mood := NEUTRAL

## Both ids -> their last talk, as [tick, day, how many that day].
var _last := {}

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["talks"]
	is_on = _rules["on"]


## Whether these two have only just talked with each other.
func is_too_soon(a: Villager, b: Villager, world: RefCounted) -> bool:
	var last: Array = _last.get(_pair(a, b), [])
	return not last.is_empty() and world.tick - last[TICK] < AGAIN_HOURS * MINUTES_PER_HOUR


## How many talks the two have had today, this one included.
func today(a: Villager, b: Villager, world: RefCounted) -> int:
	var last: Array = _last.get(_pair(a, b), [])
	var is_today: bool = (
		not last.is_empty() and last[DAY] == world.calendar.days_elapsed(world.tick)
	)
	return last[COUNT] if is_today else 0


## Whether this one of theirs is worth a thought.
func gets_a_thought(a: Villager, b: Villager, world: RefCounted) -> bool:
	return today(a, b, world) <= MOST_THOUGHTS


## Whether it's told in the history. Not the third time in a day.
func is_told(a: Villager, b: Villager, world: RefCounted) -> bool:
	return today(a, b, world) <= MOST_TOLD


func _note(a: Villager, b: Villager, world: RefCounted) -> void:
	var day: int = world.calendar.days_elapsed(world.tick)
	for pair: String in _last.keys():
		if day - _last[pair][DAY] > 1:
			_last.erase(pair)
	_last[_pair(a, b)] = [world.tick, day, today(a, b, world) + 1]


func save_state() -> Dictionary:
	return _last.duplicate(true)


func load_state(saved: Dictionary) -> void:
	_last.clear()
	for pair: String in saved:
		_last[pair] = saved[pair].map(func(number: float) -> int: return int(number))


## Two villagers start to talk. It counts right away.
func start(a: Villager, b: Villager, world: RefCounted) -> void:
	_note(a, b, world)
	if not is_on:
		return
	mood = _mood_of(a, b, world)
	count(a, b, mood, world)


func count(a: Villager, b: Villager, tone: String, world: RefCounted) -> void:
	world.feuds.talked(a, b, tone, world)
	world.relationships.nudge(a, b, tone, _share(a, b, tone, world))
	world.reputation.talked(a, b, tone, world)
	if is_on and tone == NEUTRAL:
		world.relationships.get_used_to(a, b, _rules["used_to_step"], _rules["used_to_most"])


## How much of the usual step a talk counts. The closer two are, the less another warm talk adds and
## the more a quarrel costs, and the other way around. So every pair settles at a level of its own.
func _share(a: Villager, b: Villager, tone: String, world: RefCounted) -> float:
	var usual: float = world.feuds.warmth(a, b) if tone == Relationships.WARM else 1.0
	if not is_on:
		return usual
	var feeling: float = world.relationships.score(a, b)
	return usual * (1.0 - feeling if tone == Relationships.WARM else 1.0 + feeling)


func _mood_of(a: Villager, b: Villager, world: RefCounted) -> String:
	var leaning: float = fit(a, b, world) + world.relationships.score(a, b) * _rules["feelings"]
	var worse: float = _troubles(a, b, world) * _rules["bad_day"]
	if Punishments.is_afraid(a) or Punishments.is_afraid(b):
		worse += FEAR_IN_A_TALK
	var tense := _chance(_rules["tense"] - leaning * _rules["reach"] + worse)
	var warm := _chance(_rules["warm"] + leaning * _rules["reach"] - worse)
	var roll := Ageing.roll(_pair(a, b), "talk %d" % world.tick, world)
	if roll < tense:
		return Relationships.TENSE
	return Relationships.WARM if roll >= 1.0 - minf(warm, 1.0 - tense) else NEUTRAL


static func _chance(value: float) -> float:
	return clampf(value, LEAST_CHANCE, MOST_CHANCE)


## How well two people get along by nature, from about -1 to 1. It never changes. People who are
## alike do better, and so do kind ones, but some pairs just click, or never will.
func fit(a: Villager, b: Villager, world: RefCounted) -> float:
	var apart := 0.0
	for trait_id: String in a.traits:
		apart += absf(a.traits[trait_id] - b.traits.get(trait_id, 0.5))
	var likeness := 1.0 - apart / maxi(a.traits.size(), 1)
	var kindness: float = (a.traits.get("kind", 0.5) + b.traits.get("kind", 0.5)) / 2.0
	var luck := Ageing.roll(_pair(a, b), "fit", world) * 2.0 - 1.0
	return clampf(
		(
			(likeness - USUAL_LIKENESS) * _rules["traits"]
			+ (kindness - 0.5) * _rules["kindness"]
			+ luck * _rules["luck"]
		),
		-1.0,
		1.0
	)


## What makes today a bad day for a talk: hunger, tiredness, grief, and a feud.
static func _troubles(a: Villager, b: Villager, world: RefCounted) -> int:
	var count_of := int(world.feuds.are_feuding(a, b))
	for villager: Villager in [a, b]:
		count_of += int(world.routine != null and world.routine.is_hungry_or_tired(villager))
		count_of += int(not villager.mourning.is_empty())
	return count_of


static func _pair(a: Villager, b: Villager) -> String:
	return "%s %s" % ([a.id, b.id] if a.id < b.id else [b.id, a.id])
