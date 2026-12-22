extends RefCounted
## Ordinary sickness (decision 0046, #317), next to the last illness of the old in ageing.gd.
## Once a day, when the night ends, anyone may catch it: rarely out of nowhere, more often in
## winter or from a poor diet, and from whoever they live with or talked to. They stay in bed for
## a few days, fewer with a healer at their side, and can't catch it again for a while. It kills
## only people who are starving or in their last illness already. The numbers are `sickness` in
## the config, and `on` turns it off.

const Ageing := preload("res://ageing.gd")
const Diet := preload("res://diet.gd")
const Villager := preload("res://villager.gd")

const MINUTES_PER_DAY := 1440
const WINTER := 4

var is_on := true

## Two or more have it, or did since nobody had it last.
var is_outbreak := false

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["sickness"]
	is_on = _rules["on"]


## Once a tick, after everyone has done what they do.
func step(world: RefCounted) -> void:
	if world.routine == null:
		return
	for villager: Villager in world.entities_of("villager"):
		if not villager.talk_partner.is_empty() and villager.talk_partner not in villager.met:
			villager.met.append(villager.talk_partner)
		if villager.sick_until > 0:
			_mend(villager, world)
	if world.routine.is_waking_time(world):
		_go_round(world)
	if is_outbreak and _sick(world).is_empty():
		is_outbreak = false
		world.happenings.tell("sickness", "The sickness is over", [], world)


## Everyone's chances for today, worked out before anyone falls sick of it.
func _go_round(world: RefCounted) -> void:
	var sick := _sick(world)
	for villager: Villager in sick:
		if villager.is_starving or villager.ill_until > 0:
			if _roll(villager, "sickness kills", world) < _rules["weak_death_chance"]:
				world.deaths.die(villager, world.deaths.SICKNESS, world)
	var catching := []
	if is_on:
		catching = world.entities_of("villager").filter(
			func(villager: Villager) -> bool:
				return (
					villager.sick_until == 0
					and world.tick >= villager.immune_until
					and _roll(villager, "sickness", world) < chance(villager, sick, world)
				)
		)
	for villager: Villager in world.entities_of("villager"):
		villager.met.clear()
	for villager: Villager in catching:
		fall_sick(villager, world)


## How likely they are to catch it today, 0 to 1, with these people sick.
func chance(villager: Villager, sick: Array, world: RefCounted) -> float:
	var stays_well: float = 1.0 - _start_chance(villager, world)
	for other: Villager in sick:
		if other.house == villager.house and not villager.house.is_empty():
			stays_well *= 1.0 - _rules["house_chance"]
		elif other.id in villager.met or villager.id in other.met:
			stays_well *= 1.0 - _rules["talk_chance"]
	return 1.0 - stays_well


func _start_chance(villager: Villager, world: RefCounted) -> float:
	var start: float = _rules["start_chance_per_day"]
	if world.calendar.season(world.tick) == WINTER:
		start *= _rules["winter_factor"]
	match world.diet.kind_of(villager, world):
		Diet.POOR:
			start *= _rules["poor_diet_factor"]
		Diet.VARIED:
			start *= _rules["varied_diet_factor"]
	return start * world.cold.sick_factor(villager, world)


func fall_sick(villager: Villager, world: RefCounted) -> void:
	if not world.ageing.stays_home(villager):
		Ageing.take_to_bed(villager, world)
	villager.sick_until = world.tick + roundi(_rules["days"] * MINUTES_PER_DAY)
	if not is_outbreak and _sick(world).size() > 1:
		is_outbreak = true
		world.happenings.tell("sickness", "A sickness is going around the village", [], world)


## A minute goes by, or more with a healer there.
func _mend(villager: Villager, world: RefCounted) -> void:
	if world.routine.work.trades.has_healer(villager, world):
		villager.sick_until -= int(_rules["healer_factor"]) - 1
	if world.tick >= villager.sick_until:
		get_well(villager, world)


func get_well(villager: Villager, world: RefCounted) -> void:
	villager.sick_until = 0
	villager.immune_until = world.tick + roundi(_rules["immune_days"] * MINUTES_PER_DAY)


static func _sick(world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.sick_until > 0
	)


static func _roll(villager: Villager, about: String, world: RefCounted) -> float:
	return Ageing.roll(
		villager.id, "%s %d" % [about, world.calendar.days_elapsed(world.tick)], world
	)
