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

var is_on := true

## How the talk that just started goes. Only for whoever listens to `talk_started`.
var mood := NEUTRAL

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["talks"]
	is_on = _rules["on"]


## Two villagers start to talk. It counts right away.
func start(a: Villager, b: Villager, world: RefCounted) -> void:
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
