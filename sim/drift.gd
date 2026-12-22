extends RefCounted
## How a week changes who a villager is (decision 0026): a little more or less of a trait or
## two, as they say themselves when they look back on it in the evening.

const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

const MAX_CHANGES := 2

## How much of drift.max_step each answer is.
const STEPS := {"much_less": -1.0, "less": -0.5, "more": 0.5, "much_more": 1.0}

## Trait id -> what more and less of it is called.
const WORDS := {
	"brave": ["braver", "more cautious"],
	"driven": ["more driven", "lazier"],
	"kind": ["kinder", "greedier"],
	"curious": ["more curious", "more set in their ways"],
}

var _every_days: int
var _max_step: float


## `rules` is drift from content/config/world.json.
func _init(rules: Dictionary) -> void:
	_every_days = int(rules["every_days"])
	_max_step = rules["max_step"]


## What their evening reflection asks for on top, on one evening a week. Which one follows from
## their id, so that the village doesn't change all at once.
func request_for(villager: Villager) -> Dictionary:
	var day := villager.planned_day
	if day < _every_days or (day + villager.id.hash()) % _every_days != 0:
		return {}
	return {"drift": {"days": _every_days}}


## Changes them by what they answered, `drift` in an action_response.
func apply(world: RefCounted, villager: Villager, answer: Dictionary) -> void:
	var changed := PackedStringArray()
	var seen := []
	for change: Dictionary in answer["changes"].slice(0, MAX_CHANGES):
		var trait_id: String = change["trait"]
		if trait_id in seen or trait_id not in villager.traits:
			continue
		seen.append(trait_id)
		var before: float = villager.traits[trait_id]
		var after := clampf(before + STEPS[change["change"]] * _max_step, 0.0, 1.0)
		villager.traits[trait_id] = snappedf(after, 0.001)
		if after != before:
			changed.append(_in_words(trait_id, after > before))
	if not changed.is_empty():
		var what := " and ".join(changed)
		var line := (
			"%s became a little %s: %s" % [Wording.name_of(villager, world), what, answer["reason"]]
		)
		world.happenings.tell("changed", line, [villager.id], world, {"cause": villager.id})


static func _in_words(trait_id: String, is_more: bool) -> String:
	if trait_id in WORDS:
		return WORDS[trait_id][0 if is_more else 1]
	return "%s %s" % ["more" if is_more else "less", trait_id]
