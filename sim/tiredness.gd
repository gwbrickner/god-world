extends RefCounted
## How long days wear people out (decision 0046, #316). It isn't the `rest` need, which is about
## tonight's sleep: this builds up and goes away over days. Each morning the hours that someone
## worked and went hungry since the last one add to it, and the hours they slept pay it back.
## With the usual work and sleep that never adds up. The more tired, the slower they work.
## The numbers are `tiredness` in the config.

const Construction := preload("res://construction.gd")
const Gathering := preload("res://gathering.gd")
const Villager := preload("res://villager.gd")

const SLEEP := "sleep"
const MINUTES_PER_HOUR := 60.0

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["tiredness"]


## Once a tick, after everyone has done what they do.
func step(world: RefCounted) -> void:
	if world.routine == null:
		return
	var is_morning: bool = world.routine.is_waking_time(world)
	for villager: Villager in world.entities_of("villager"):
		if is_working(villager):
			villager.minutes_worked += 1
		elif world.routine.doing_of(villager, world) == SLEEP:
			villager.minutes_slept += 1
		if world.routine.is_very_hungry(villager):
			villager.minutes_hungry += 1
		if is_morning:
			_add_up(villager, world)


## Whether they're at work, also on the way there or for the god.
static func is_working(villager: Villager) -> bool:
	var order: String = villager.order.get("id", "")
	return villager.activity == "work" or order in [Gathering.GATHER, Construction.BUILD]


func _add_up(villager: Villager, world: RefCounted) -> void:
	var change: float = (
		villager.minutes_worked * _rules["per_work_hour"]
		+ villager.minutes_hungry * _rules["per_hungry_hour"]
		- villager.minutes_slept * _rules["per_sleep_hour"]
	)
	villager.tiredness += change / MINUTES_PER_HOUR + world.cold.tiredness_from(villager)
	villager.hours_cold = 0
	villager.minutes_worked = 0
	villager.minutes_slept = 0
	villager.minutes_hungry = 0


## How fast they work, as a share of the usual.
func work_factor(villager: Villager) -> float:
	return lerpf(1.0, _rules["slowest_work"], villager.tiredness)
