extends RefCounted
## The trade that every adult keeps (decision 0043): a job, picked once from their traits and
## what the village needs. Most mornings it's also their job for the day, see jobs.gd. Days
## of practice make them faster at it. The numbers are `trades` in the config.
##
## A healer also goes to whoever is ill by themselves, at any hour, with the same `care_for`
## order that the god can give, marked as their `own`.

const Ageing := preload("res://ageing.gd")
const Construction := preload("res://construction.gd")
const Crafting := preload("res://crafting.gd")
const Families := preload("res://families.gd")
const Farming := preload("res://farming.gd")
const Gathering := preload("res://gathering.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Thinking := preload("res://thinking.gd")
const Villager := preload("res://villager.gd")

const MINUTES_PER_HOUR := 60

## One healer is enough for so many villagers. A placeholder, like the weights below.
const VILLAGERS_PER_HEALER := 8

## What counts when a trade is picked, next to how much they like it (0 to 1).
const SHORT_WEIGHT := 0.5
const TAKEN_WEIGHT := 0.5
const TODAY_WEIGHT := 0.2

## A day counts as practice after this many minutes at it.
const PRACTICE_MINUTES := 120

## Speeds go in steps of this, so that work adds up to exactly the same after a save and load.
const STEP := 1.0 / 64.0

## How close to stand to someone who is ill, in meters.
const BESIDE := 1.5

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["trades"]


## Once a tick, after everyone has done what they do.
func step(world: RefCounted) -> void:
	for villager: Villager in world.entities_of("villager"):
		if not villager.trade.is_empty() and is_at_it(villager):
			_practise(villager, world.calendar.days_elapsed(world.tick), world)
	if world.tick % MINUTES_PER_HOUR == 0:
		_send_healers(world)


## Gives a trade to each of these who has none, the best match first.
func pick(workers: Array, world: RefCounted) -> void:
	var without := workers.filter(func(v: Villager) -> bool: return v.trade.is_empty())
	var short := {}
	for id: String in Jobs.all() if not without.is_empty() else []:
		short[id] = world.routine.work.shortage(id, world)
	_pick_scholars(without, world)
	while not without.is_empty():
		var best: Villager = null
		var trade := ""
		var most := -INF
		for id: String in short:
			var taken := _count(id, world)
			if taken >= _most(id, world):
				continue
			var fits: float = SHORT_WEIGHT * short[id] / (1 + taken) - TAKEN_WEIGHT * taken
			for villager: Villager in without:
				var score := fits + _likes(villager, id, world)
				score += world.guilds.welcome(villager, id, short[id], world)
				if score > most:
					best = villager
					trade = id
					most = score
		best.trade = trade
		without.erase(best)


## First of all, so that the most curious ones think for the village.
static func _pick_scholars(without: Array, world: RefCounted) -> void:
	var scholar := Jobs.scholar()
	while not without.is_empty() and _count(scholar, world) < _most(scholar, world):
		var best: Villager = without[0]
		for villager: Villager in without:
			if _curiosity(villager) > _curiosity(best):
				best = villager
		best.trade = scholar
		without.erase(best)


static func _curiosity(villager: Villager) -> float:
	return villager.traits.get(Jobs.trait_for(Jobs.scholar()), 0.0)


static func _count(trade: String, world: RefCounted) -> int:
	return (
		world
		. entities_of("villager")
		. filter(
			func(v: Villager) -> bool: return v.trade == trade and world.routine.work.is_worker(v)
		)
		. size()
	)


## A village needs only a few healers and scholars.
static func _most(trade: String, world: RefCounted) -> int:
	match Jobs.kind_of(trade):
		Jobs.HEAL:
			return ceili(_people(world) / float(VILLAGERS_PER_HEALER))
		Jobs.THINK:
			return world.routine.work.scholars_wanted(world)
	return _people(world)


static func _people(world: RefCounted) -> int:
	return world.entities_of("villager").size()


func _likes(villager: Villager, id: String, world: RefCounted) -> float:
	var score: float = villager.traits.get(Jobs.trait_for(id), 0.0)
	if villager.job == id:
		score += TODAY_WEIGHT
	if Families.parents_of(villager, world).any(func(v: Villager) -> bool: return v.trade == id):
		score += _rules["family_bonus"]
	return score


## How far they are, 0 to 1.
func practice_of(villager: Villager) -> float:
	return minf(villager.practice_days / float(_rules["days_to_master"]), 1.0)


## How fast they do what they're doing, as a share of the usual.
func speed_of(villager: Villager) -> float:
	if villager.trade.is_empty() or not is_at_it(villager):
		return 1.0
	return snappedf(1.0 + (_rules["max_speed"] - 1.0) * practice_of(villager), STEP)


## Whether what they do right now is work of their own trade.
static func is_at_it(villager: Villager) -> bool:
	return is_working_at(villager, villager.trade)


## Whether what they do right now is work of this job, as their job or as a healer's care.
static func is_working_at(villager: Villager, job: String) -> bool:
	var kind := Jobs.kind_of(job)
	if kind == Jobs.HEAL:
		return villager.order.get("id") == Ageing.CARE_FOR and not villager.is_walking()
	if villager.activity != "work" or villager.job != job:
		return false
	var work := {
		Jobs.GATHER: Gathering.GATHER,
		Jobs.BUILD: Construction.BUILD,
		Jobs.CRAFT: Crafting.CRAFT,
		Jobs.FARM: Farming.FARM,
		Jobs.THINK: Thinking.THINK,
	}
	return villager.task.get("id") == work.get(kind, "")


static func _practise(villager: Villager, today: int, world: RefCounted) -> void:
	if villager.practice_day != today:
		villager.practice_day = today
		villager.practice_minutes = 0
	villager.practice_minutes += 1
	if villager.practice_minutes == PRACTICE_MINUTES:
		villager.practice_days += 2 if world.guilds.is_taught(villager, today, world) else 1


## What a healer adds to the chance that someone recovers.
func healer_bonus(carer: Villager) -> float:
	return _rules["healer_bonus"] if Jobs.kind_of(carer.trade) == Jobs.HEAL else 0.0


func has_healer(patient: Villager, world: RefCounted) -> bool:
	var carer := Ageing.carer_of(patient, world)
	return carer != null and healer_bonus(carer) > 0.0


## The nearest healer who is free goes to whoever is ill, sick or hurt and has nobody with them, the
## gravely ill first.
func _send_healers(world: RefCounted) -> void:
	var everyone: Array = world.entities_of("villager")
	# Not those who can't be helped any more (farewells.gd).
	var in_need: Array = everyone.filter(
		func(v: Villager) -> bool: return v.ill_until > 0 and not world.farewells.has(v.id)
	)
	in_need += everyone.filter(func(v: Villager) -> bool: return v.ill_until == 0 and v.needs_care)
	for ill: Villager in _own_first(in_need, everyone, world):
		if ill.is_walking() or _has_carer(ill, world):
			continue
		var free: Array = world.entities_of("villager").filter(_is_free_healer.bind(ill, world))
		for healer: Villager in free:
			healer.settle(world)
		var healer: Villager = Place.nearest(free, ill, world)
		if healer != null and healer.walk_beside(ill, BESIDE, world):
			healer.leave_talk(world)
			healer.linger_until = 0
			healer.task = {}
			healer.reserved = {}
			healer.activity = Ageing.CARE_FOR
			healer.order = {
				"id": Ageing.CARE_FOR, "target": ill.id, "until_tick": 0, "is_own": true
			}


## In each group, those from a healer's own family, or from one tied to it by a marriage (#339).
static func _own_first(in_need: Array, everyone: Array, world: RefCounted) -> Array:
	var close := {}
	for healer: Villager in everyone:
		if Jobs.kind_of(healer.trade) == Jobs.HEAL:
			close[healer.family] = true
			for tied: String in world.feuds.tied_to(healer.family, world):
				close[tied] = true
	var sorted := []
	for is_grave: bool in [true, false]:
		for is_close: bool in [true, false]:
			sorted += in_need.filter(
				func(v: Villager) -> bool:
					return (v.ill_until > 0) == is_grave and close.has(v.family) == is_close
			)
	return sorted


static func _has_carer(ill: Villager, world: RefCounted) -> bool:
	return world.entities_of("villager").any(
		func(other: Villager) -> bool:
			return other.order.get("id") == Ageing.CARE_FOR and other.order["target"] == ill.id
	)


## Not one the god has given another job. They leave someone who is only sick or hurt for
## the gravely ill.
static func _is_free_healer(villager: Villager, ill: Villager, world: RefCounted) -> bool:
	return (
		villager != ill
		and Jobs.kind_of(villager.trade) == Jobs.HEAL
		and world.routine.work.is_worker(villager)
		and not world.ageing.stays_home(villager)
		and not (villager.has_fixed_job and villager.job != villager.trade)
		and (villager.order.is_empty() or _can_leave(villager, ill, world))
		and villager.considering.is_empty()
	)


static func _can_leave(healer: Villager, ill: Villager, world: RefCounted) -> bool:
	if ill.ill_until == 0 or not healer.order.get("is_own", false):
		return false
	var patient := world.entities.get(healer.order.get("target", "")) as Villager
	return healer.order["id"] == Ageing.CARE_FOR and patient != null and patient.ill_until == 0
