extends RefCounted
## How everyone gets older (decision 0039): by some years as each season begins, faster than
## the calendar's own years go by. Tuning that number only changes how they age from then on.

const Calendar := preload("res://calendar.gd")
const Villager := preload("res://villager.gd")

## Ages are kept to this many years, so that adding a tenth ten times makes one whole year.
const PRECISION := 0.001

var _years_per_season: float


## `rules` is ageing from content/config/world.json.
func _init(rules: Dictionary) -> void:
	_years_per_season = rules["years_per_season"]


## Once a tick.
func step(world: RefCounted) -> void:
	if world.calendar.seasons_elapsed(world.tick) == world.calendar.seasons_elapsed(world.tick - 1):
		return
	for villager: Villager in world.entities_of("villager"):
		var before := floori(villager.age)
		villager.age = snappedf(villager.age + _years_per_season, PRECISION)
		if floori(villager.age) > before:
			world.birthday.emit(world, villager)


## Fills in when someone was born from how old they are, for whoever was there before that was
## known. Before the world began it's below 0.
func set_birth_tick(villager: Villager, world: RefCounted) -> void:
	var seasons := villager.age / _years_per_season
	villager.birth_tick = world.tick - roundi(seasons * Calendar.MINUTES_PER_SEASON)
