extends RefCounted
## People get hurt at work now and then (decision 0046, #316): adults only, more often when
## they're tired or their tool is nearly worn out. They rest at home for some days, and mend
## sooner with a healer at their side. Nobody dies of it. The numbers are `accidents` in the
## config, and `on` turns it off.

const Ageing := preload("res://ageing.gd")
const Tiredness := preload("res://tiredness.gd")
const Villager := preload("res://villager.gd")

const MINUTES_PER_DAY := 1440

var is_on := true

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["accidents"]
	is_on = _rules["on"]


## Once a tick, after everyone has done what they do.
func step(world: RefCounted) -> void:
	if world.routine == null:
		return
	var is_work_start: bool = is_on and world.routine.work.starts_now(world)
	for villager: Villager in world.entities_of("villager"):
		if villager.injured_until > 0:
			_mend(villager, world)
		if is_work_start:
			_look_ahead(villager, world)
		if villager.accident_at > 0 and world.tick >= villager.accident_at:
			villager.accident_at = 0
			if is_on and _luck(villager, world) < chance(villager, world):
				hurt(villager, world)


## Once per villager and working day: the minute when they may get hurt, for the few who could.
func _look_ahead(villager: Villager, world: RefCounted) -> void:
	villager.accident_at = 0
	if not world.routine.work.is_worker(villager) or _luck(villager, world) >= _most():
		return
	var share := Ageing.roll(villager.id, "accident at %d" % _day(world), world)
	villager.accident_at = world.tick + 1 + floori(share * (world.routine.work.day_minutes() - 1))


## The chance for them today, 0 if they aren't working right now.
func chance(villager: Villager, world: RefCounted) -> float:
	if world.ageing.stays_home(villager) or not Tiredness.is_working(villager):
		return 0.0
	var is_worn: bool = world.tools.is_worn(villager, _rules["worn_tool_below"])
	return (
		_rules["chance_per_day"]
		* (1.0 + _rules["tired_factor"] * villager.tiredness)
		* (_rules["worn_tool_factor"] if is_worn else 1.0)
	)


## The chance for someone as tired as can be, with a worn tool.
func _most() -> float:
	return (
		_rules["chance_per_day"]
		* (1.0 + _rules["tired_factor"])
		* maxf(_rules["worn_tool_factor"], 1.0)
	)


static func _luck(villager: Villager, world: RefCounted) -> float:
	return Ageing.roll(villager.id, "accident on %d" % _day(world), world)


static func _day(world: RefCounted) -> int:
	return world.calendar.days_elapsed(world.tick)


func hurt(villager: Villager, world: RefCounted) -> void:
	world.taboos.hurt(villager.destination if villager.is_walking() else villager.place, world)
	Ageing.take_to_bed(villager, world)
	villager.injured_until = world.tick + roundi(_rules["days"] * MINUTES_PER_DAY)
	world.was_hurt.emit(world, villager)


## A minute goes by, or more with a healer there.
func _mend(villager: Villager, world: RefCounted) -> void:
	if world.routine.work.trades.has_healer(villager, world):
		villager.injured_until -= int(_rules["healer_factor"]) - 1
	if world.tick >= villager.injured_until:
		villager.injured_until = 0
