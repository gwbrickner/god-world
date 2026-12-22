extends RefCounted
## How everyone gets older, and what their age lets them do (decisions 0039 and 0040). They
## age by some years as each season begins, faster than the calendar's own years go by.
## Tuning that number only changes how they age from then on.
##
## Below `thinks_from` they stay at home and think nothing. Children after that follow a
## parent, and help with their work from `helps_from`. Elders walk slower, and from
## `death_chance_from` each birthday can be their last.

const Calendar := preload("res://calendar.gd")
const Villager := preload("res://villager.gd")

## The order to look after someone who is ill.
const CARE_FOR := "care_for"

## Ages are kept to this many years, so that adding a tenth ten times makes one whole year.
const PRECISION := 0.001

## Children who think make a plan once in this many days.
const DAYS_PER_CHILD_PLAN := 2

## How often an elder gets well again after the god eased their illness. A placeholder.
const EASED_CHANCE := 0.75

var _rules: Dictionary
var _stages: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["ageing"]
	_stages = config["life_stages"]


## Once a tick, after everyone has moved.
func step(world: RefCounted) -> void:
	for villager: Villager in world.entities_of("villager"):
		if villager.ill_until > 0 and world.tick >= villager.ill_until:
			_end_illness(villager, world)
	if world.calendar.seasons_elapsed(world.tick) == world.calendar.seasons_elapsed(world.tick - 1):
		return
	for villager: Villager in world.entities_of("villager"):
		_grow_older(villager, world)


## Fills in when someone was born from how old they are, for whoever was there before that was
## known. Before the world began it's below 0.
func set_birth_tick(villager: Villager, world: RefCounted) -> void:
	var seasons: float = villager.age / years_per_season()
	villager.birth_tick = world.tick - roundi(seasons * Calendar.MINUTES_PER_SEASON)


func years_per_season() -> float:
	return _rules["years_per_season"]


## "child", "adult" or "elder".
func stage_of(villager: Villager) -> String:
	return villager.life_stage(_stages)


## Whether the birthday they just had made them an adult.
func has_come_of_age(villager: Villager) -> bool:
	var adult: float = _stages["child_below"]
	return villager.age >= adult and villager.age - years_per_season() < adult


## Too young to go anywhere, talk or be told to do something.
func is_small(villager: Villager) -> bool:
	return villager.age < _rules["thinks_from"]


## Whether they're looked after at home, and don't choose what to do.
func stays_home(villager: Villager) -> bool:
	return is_small(villager) or villager.is_unwell


## Children only think about their day, and only now and then.
func thinks_freely(villager: Villager) -> bool:
	return stage_of(villager) != "child"


func plans_on(villager: Villager, day: int) -> bool:
	if stays_home(villager):
		return false
	var turn := day + villager.id.hash()
	return thinks_freely(villager) or turn % DAYS_PER_CHILD_PLAN == 0


## Sick from hunger, and neither small nor in their last illness.
func can_forage_while_sick(villager: Villager) -> bool:
	return villager.is_starving and villager.ill_until == 0 and not is_small(villager)


## How fast they find food by themselves, as a share of the usual.
func forage_factor(villager: Villager) -> float:
	return _rules["help_factor"] if villager.is_starving else 1.0


## Old enough to help a parent at work, and too young for a job of their own.
func is_helper(villager: Villager) -> bool:
	return stage_of(villager) == "child" and villager.age >= _rules["helps_from"]


## As a share of what an adult does.
func work_factor(villager: Villager) -> float:
	return _rules["help_factor"] if is_helper(villager) else 1.0


## As a share of the usual walking speed.
func walk_factor(villager: Villager) -> float:
	return _rules["elder_walk_factor"] if stage_of(villager) == "elder" else 1.0


## For turning this age, from 0 to 1.
func death_chance(age: int) -> float:
	var years: int = age - int(_rules["death_chance_from"]) + 1
	return clampf(years * _rules["death_chance_per_year"], 0.0, 1.0)


## Who is at their side right now, on the god's order (decision 0041) or as a healer, or null.
static func carer_of(villager: Villager, world: RefCounted) -> Villager:
	for other: Villager in world.entities_of("villager"):
		var is_theirs: bool = (
			other.order.get("id") == CARE_FOR and other.order["target"] == villager.id
		)
		if is_theirs and not other.is_walking():
			return other
	return null


## The god can't save an elder every time, or nobody would ever die (decision 0041). He can do
## more than the best care, though.
static func ease_illness(villager: Villager) -> void:
	villager.is_eased = true


func _end_illness(villager: Villager, world: RefCounted) -> void:
	var carer := carer_of(villager, world)
	var luck := roll(villager.id, "recovers %d" % villager.ill_until, world)
	var chance: float = _rules["recover_chance"]
	if carer != null and world.routine != null:
		chance += world.routine.work.trades.healer_bonus(carer)
	if villager.is_eased:
		chance = maxf(chance, EASED_CHANCE)
	if (carer == null and not villager.is_eased) or luck >= chance:
		villager.is_dying = true
		return
	villager.ill_until = 0
	villager.is_eased = false
	world.requests.close_help(villager.id, world.requests.CARE)
	world.recovered.emit(world, villager, carer)


## They drop whatever they were doing. The routine sends them home.
static func take_to_bed(villager: Villager, world: RefCounted) -> void:
	villager.leave_talk(world)
	villager.order = {}
	villager.task = {}
	villager.reserved = {}
	villager.goals.clear()
	villager.activity = "idle"


func _grow_older(villager: Villager, world: RefCounted) -> void:
	var before := floori(villager.age)
	villager.settle(world)  # an elder walks on at another speed
	villager.age = snappedf(villager.age + years_per_season(), PRECISION)
	villager.settle(world)
	if floori(villager.age) == before:
		return
	world.birthday.emit(world, villager)
	for age in range(before + 1, floori(villager.age) + 1):
		if villager.ill_until == 0 and roll(villager.id, str(age), world) < death_chance(age):
			_fall_ill(villager, world)


## They don't get up again.
func _fall_ill(villager: Villager, world: RefCounted) -> void:
	take_to_bed(villager, world)
	villager.is_eased = false
	villager.ill_until = world.tick + int(_rules["ill_minutes"])
	world.requests.ask_for_help(villager, world.requests.CARE, world)
	print("world: %s fell ill at %d" % [villager.name, floori(villager.age)])


## From 0 to 1, and always the same for the same world, villager and question.
static func roll(id: String, about: String, world: RefCounted) -> float:
	var seed_text := "%s %s %s" % [world.world_id, id, about]
	return seed_text.md5_buffer().decode_u32(0) / float(1 << 32)
