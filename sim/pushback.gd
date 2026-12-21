extends RefCounted
## What an order costs a villager and how willing they are to follow it, both 0 to
## 1 (decision 0024). A rule, with no AI: cheap orders are just carried out.

const Routine := preload("res://routine.gd")
const Villager := preload("res://villager.gd")

## How a villager took an order, also the ids in `trust_step`.
const JUST_OBEYED := "obeyed_without_thought"
const COMPLY := "comply"
const GRUDGING := "comply_grudgingly"
const REFUSE := "refuse"

var _config: Dictionary


## Takes the `pushback` block of content/config/world.json.
func _init(config: Dictionary) -> void:
	_config = config


## Whether an order costs them enough to think about it. `costs` is from costs().
func needs_thought(villager: Villager, costs: Dictionary) -> bool:
	return total(costs) > _config["think_above"] * willingness(villager)


func total(costs: Dictionary) -> float:
	var sum := 0.0
	for part: String in costs:
		sum += costs[part]
	return minf(sum, 1.0)


func willingness(villager: Villager) -> float:
	var weights: Dictionary = _config["willingness"]
	var good_will: float = (villager.traits["driven"] + villager.traits["kind"]) / 2.0
	return (
		weights["trust"] * villager.trust
		+ weights["fear"] * villager.fear
		+ weights["traits"] * good_will
	)


## Each part of the cost that isn't 0, by its name in the config. The order is as
## in Villager.order; `goes_to` is the place it leads to and `meters` how far they
## walk for it.
func costs(
	villager: Villager, order: Dictionary, goes_to: String, meters: float, world: RefCounted
) -> Dictionary:
	var prices: Dictionary = _config["cost"]
	var found := {}
	if villager.doing() in [Routine.EAT, Routine.TALK]:
		found["interrupts_eating_or_talking"] = prices["interrupts_eating_or_talking"]
	# At bedtime they'd go home anyway.
	if world.is_bedtime() and goes_to != villager.house:
		found["interrupts_sleep"] = prices["interrupts_sleep"]
	if order["until_tick"] > 0 and world.routine != null:
		found["ignored_need_weight"] = (
			prices["ignored_need_weight"] * world.routine.worst_shortfall(villager)
		)
	found["trip_weight"] = prices["trip_weight"] * meters / (2.0 * world.island_radius)
	if villager.activity == Routine.WANDER and not villager.goals.is_empty():
		found["replaces_plan_goal"] = prices["replaces_plan_goal"]
	if villager.activity == Routine.Work.WORK:
		found["leaves_work"] = prices["leaves_work"]
	for part: String in found.keys():
		if found[part] <= 0.0:
			found.erase(part)
	return found


func trust_after(villager: Villager, outcome: String) -> float:
	return villager.trust + _config["trust_step"][outcome]


## The share of their usual speed they walk at.
func pace(outcome: String) -> float:
	return _config["grudging_walk_speed"] if outcome == GRUDGING else 1.0


## How much a villager remembers how they took an order, or `usual`.
func memory_importance(outcome: String, usual: float) -> float:
	return _config["memory_importance"].get(outcome, usual)
