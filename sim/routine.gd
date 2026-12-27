extends RefCounted
## What villagers do on their own, with no AI: needs change every tick, and
## each villager does whatever scores highest (utility scoring). The same world
## state always gives the same choices.

const Ageing := preload("res://ageing.gd")
const Construction := preload("res://construction.gd")
const Courting := preload("res://courting.gd")
const Deaths := preload("res://deaths.gd")
const Families := preload("res://families.gd")
const Gathering := preload("res://gathering.gd")
const Jobs := preload("res://jobs.gd")
const Meals := preload("res://meals.gd")
const Place := preload("res://place.gd")
const Shelter := preload("res://shelter.gd")
const Villager := preload("res://villager.gd")
const WashedAshore := preload("res://washed_ashore.gd")
const Work := preload("res://work.gd")

## Free time: strolling between places near home (decision 0021), or, for two
## lonely villagers, one walking over while the other waits (decision 0019).
const WANDER := "wander"
const IDLE := "idle"

## While someone is being buried (see deaths.gd).
const FUNERAL := "funeral"

## How much higher the need for company is when a couple already wants to talk. Placeholder.
const COUPLES_TALK_SOONER := 15.0

## The other activities are also the ids content uses in a need's `satisfied_by`.
const EAT := Meals.EAT
const FORAGE := Meals.FORAGE
const SLEEP := "sleep"
const TALK := "talk"

const FULL := 100.0
const PACE_STEP := 1.0 / 1024.0
const MINUTES_PER_HOUR := 60.0

## A need scores by how far it is below its own `act_below` (content/needs/).
## Free time scores 0, so villagers act on a need once it's below that.
const FREE_TIME_SCORE := 0.0

## Finishing a meal or a talk beats starting something else, but bedtime
## beats everything.
const BUSY_SCORE := 200.0
const BEDTIME_SCORE := 300.0

## Work hours, and what there is to do.
var work: Work

var _needs: Array[Dictionary] = []

## Activity -> the active needs it fills. Asked for everyone, several times a tick.
var _filled_by := {}

## What everyone goes to right now: a funeral, a wedding or "". Worked out once a tick.
var _event := ""
var _sleep_from := 0
var _sleep_to := 0
var _talk_radius := 0.0
var _talk_minutes := 0
var _wander_radius := 0.0
var _wander_linger_minutes := 0
var _urgent_need_below := 0.0
var _hungry_pace := 0.0
var _hungry_trust_step := 0.0


## Takes the parsed content/needs/, a content/schedules/ file and
## content/config/world.json.
func _init(needs: Array[Dictionary], schedule: Dictionary, config: Dictionary) -> void:
	_needs = needs
	for need in needs:
		if need["active"]:
			_filled_by.get_or_add(need["satisfied_by"], []).append(need)
	work = Work.new(config)
	_sleep_from = int(schedule["sleep_from"])
	_sleep_to = int(schedule["sleep_to"])
	_talk_radius = config["talk_radius"]
	_talk_minutes = int(config["talk_minutes"])
	_wander_radius = config["wander_radius"]
	_wander_linger_minutes = int(config["wander_linger_minutes"])
	_urgent_need_below = config["urgent_need_below"]
	_hungry_pace = config["economy"]["hungry_work_factor"]
	_hungry_trust_step = config["economy"]["hungry_trust_step"]


## Runs one tick. Everyone's needs change before anyone chooses, so the order
## of villagers doesn't favor anybody.
func step(world: RefCounted) -> void:
	var villagers: Array = world.entities_of("villager")
	for villager: Villager in villagers:
		_change_needs(villager, world)
		_lose_trust_when_hungry(villager, world)
	work.hand_out_jobs(world)
	work.hand_out_thoughts(world)
	for villager: Villager in villagers:
		_plan_day(villager, world)
	_event = _event_now(world)
	for villager: Villager in villagers:
		if not villager.is_listening:  # to the god, and everything else waits
			_choose(villager, villagers, world)
	work.trades.step(world)


## The minute the night ends.
func is_waking_time(world: RefCounted) -> bool:
	return world.calendar.minute_of_day(world.tick) == _sleep_to


## What they're doing, also while they look after someone, or "" on the way to it.
func doing_of(villager: Villager, world: RefCounted) -> String:
	return _doing_while_caring(villager, world) if _cares(villager) else villager.doing()


func is_very_hungry(villager: Villager) -> bool:
	return _shortfall(villager, EAT, _urgent_need_below) > 0.0


func is_bedtime(minute_of_day: int) -> bool:
	if _sleep_from <= _sleep_to:
		return minute_of_day >= _sleep_from and minute_of_day < _sleep_to
	return minute_of_day >= _sleep_from or minute_of_day < _sleep_to


func _change_needs(villager: Villager, world: RefCounted) -> void:
	var doing := doing_of(villager, world)
	for need in _needs:
		var id: String = need["id"]
		if id not in villager.needs:
			villager.set_need(id, need["start"])
		if not need["active"]:
			continue
		if need["satisfied_by"] == TALK and world.ageing.is_small(villager):
			continue  # there's always someone with them
		var per_hour := 0.0
		if doing == need["satisfied_by"]:
			per_hour = need["refill_per_hour"]
			if doing == EAT:
				per_hour = _eat(villager, need, world)
			elif doing == SLEEP:
				per_hour *= Shelter.rest_share(villager, world)
		elif doing != SLEEP or need["decays_while_asleep"]:
			per_hour = -need["decay_per_hour"]
		var before: float = villager.needs[id]
		villager.set_need(id, before + per_hour / MINUTES_PER_HOUR)
		if before >= _urgent_need_below and villager.needs[id] < _urgent_need_below:
			world.need_got_urgent.emit(world, villager, need)


## Returns how much it refills, per hour. With nothing left to eat they stop, and
## choose what to do again.
func _eat(villager: Villager, need: Dictionary, world: RefCounted) -> float:
	var most: float = minf(
		need["refill_per_hour"] / MINUTES_PER_HOUR, FULL - villager.needs[need["id"]]
	)
	var eaten := Meals.bite(villager, most, world)
	if eaten >= FULL - villager.needs[need["id"]]:
		Meals.finish(villager, world)
	elif eaten == 0.0:
		villager.activity = IDLE
	return eaten * MINUTES_PER_HOUR


## Once for each day they're very hungry because the stores are empty.
func _lose_trust_when_hungry(villager: Villager, world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	if villager.hungry_day == today or _shortfall(villager, EAT, _urgent_need_below) == 0.0:
		return
	if Meals.is_famine(world):
		villager.hungry_day = today
		villager.set_trust(villager.trust - _hungry_trust_step)


## How much of the need to eat everyone loses in a day.
func hunger_a_day() -> float:
	var sum := 0.0
	for need in _needs:
		if need["active"] and need["satisfied_by"] == EAT:
			var hours := 24.0
			if not need["decays_while_asleep"]:
				hours -= posmod(_sleep_to - _sleep_from, 1440) / float(MINUTES_PER_HOUR)
			sum += need["decay_per_hour"] * hours
	return sum


## How fast they work, as a share of the usual: slower while they're very hungry, tired (#316)
## or a child. Known techs can make a job faster (#310). In small exact steps, because it's
## added up every minute, and a save has to have exactly the same sum.
func work_pace(villager: Villager, world: RefCounted) -> float:
	var pace: float = work.pace_of(villager) * world.techs.work_speed(villager.job)
	pace *= world.tiredness.work_factor(villager) * world.guilds.speed_of(villager, world)
	pace *= world.water.pace_of(villager, world) * world.favor.work_pace()
	pace *= _hungry_pace if is_very_hungry(villager) else 1.0
	return snappedf(pace, PACE_STEP)


## Asks for a plan when they get up, and forgets what's left of it at bedtime.
func _plan_day(villager: Villager, world: RefCounted) -> void:
	if world.is_bedtime():
		villager.goals.clear()
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	if villager.planned_day != today:
		villager.planned_day = today
		villager.goals.clear()
		world.day_started.emit(world, villager)


## Whether an order from the god keeps them from choosing for themselves. It's
## done once they get there, or, with an end time, at that tick. Waiting ends
## early at bedtime or when a need gets urgent (decision 0020), and so does gathering.
func _is_under_orders(villager: Villager, world: RefCounted) -> bool:
	if villager.order.is_empty():
		return false
	if villager.is_walking():
		return true
	var is_interrupted: bool = world.is_bedtime() or _has_urgent_need(villager)
	if villager.order["id"] == Gathering.GATHER:
		var until: int = villager.order["until_tick"]
		var is_time_up: bool = until > 0 and world.tick >= until
		if Gathering.step(villager, villager.order, is_time_up, is_interrupted, world):
			return true
	elif villager.order["id"] == Construction.BUILD:
		if Construction.step(villager, villager.order, false, is_interrupted, world):
			return true
	elif world.tick < villager.order["until_tick"] and not is_interrupted:
		return true
	villager.order = {}
	# As if they had strolled over: with nothing better to do, they stay a while.
	villager.activity = WANDER
	villager.linger_until = world.tick + _wander_linger_minutes
	return false


## How far the need that's worst off is below the point where they act on it, from
## 0 (none is) to 1 (it's at 0).
func worst_shortfall(villager: Villager) -> float:
	var worst := 0.0
	for need in _needs:
		if need["active"] and need["act_below"] > 0.0:
			var below: float = need["act_below"] - villager.needs[need["id"]]
			worst = maxf(worst, below / need["act_below"])
	return worst


func is_hungry_or_tired(villager: Villager) -> bool:
	return ["hunger", "rest"].any(
		func(need: String) -> bool: return villager.needs.get(need, FULL) < _urgent_need_below
	)


func _has_urgent_need(villager: Villager) -> bool:
	return _needs.any(
		func(need: Dictionary) -> bool:
			return need["active"] and villager.needs[need["id"]] < _urgent_need_below
	)


## A funeral, a wedding, the lantern boats, or the first morning by the wreck.
func _takes_part(villager: Villager, world: RefCounted) -> bool:
	if _attends(villager, world) or world.lantern_boats.takes(villager, world):
		return true
	return not _has_urgent_need(villager) and WashedAshore.takes(villager, world)


func _choose(villager: Villager, villagers: Array, world: RefCounted) -> void:
	if world.ageing.stays_home(villager):
		if not world.farewells.takes(villager, world):
			_stay_home(villager, world)
		return
	if _is_caring(villager, world):
		return
	if _is_under_orders(villager, world):
		return
	if _takes_part(villager, world):
		return
	if villager.activity == TALK and world.tick >= villager.talk_until:
		villager.end_talk(world)
	if (
		_warms_up(villager, world)
		or _works(villager, villagers, world)
		or _waits_to_begin(villager, world)
	):
		return

	if world.light.sits_up(villager, world):
		_stay_in(villager, world)
		return
	var is_night: bool = world.is_bedtime() or world.light.is_early_night(villager, world)
	var scores := {
		SLEEP: BEDTIME_SCORE if is_night else 0.0,
		EAT: _score(villager, EAT, world),
		TALK: _score(villager, TALK, world),
		FORAGE: _score(villager, FORAGE, world),
	}
	var is_lonely: bool = scores[TALK] > FREE_TIME_SCORE
	var best := IDLE if is_lonely and _has_company(villager, villagers, world) else WANDER
	var best_score := FREE_TIME_SCORE
	for activity: String in scores:
		if scores[activity] > best_score and _can_do(activity, villager, villagers, world):
			best = activity
			best_score = scores[activity]
	if best in [WANDER, IDLE] and world.weather.is_storming():
		_stay_in(villager, world)
		best = ""  # and nothing else now
	elif best != villager.activity:
		_start(best, villager, villagers, world)
	elif best == FORAGE and not Meals.forage(villager, world):
		_start(EAT if Meals.can_eat(villager, world) else IDLE, villager, villagers, world)
	if best == IDLE and not villager.is_walking():
		_seek_company(villager, villagers, world)
	elif best == WANDER and not villager.is_walking():
		_spend_free_time(villager, world)


## A few minutes late for work, like everyone else, and no walk of their own meanwhile, so
## both detail levels stay the same.
func _waits_to_begin(villager: Villager, world: RefCounted) -> bool:
	var is_off: bool = world.is_bedtime() or world.eras.is_festival(world)
	return (
		not is_off and work.is_waiting_to_begin(villager, world) and not _has_urgent_need(villager)
	)


## Too cold to go on: they go home to the fire, unless it's night or they have to eat first.
func _warms_up(villager: Villager, world: RefCounted) -> bool:
	if not world.cold.goes_home(villager, world):
		return false
	if world.is_bedtime() or is_very_hungry(villager) or villager.activity == EAT:
		return false
	_stay_in(villager, world)
	return true


## By the lamp at night, while there's a storm, or to get warm.
func _stay_in(villager: Villager, world: RefCounted) -> void:
	villager.task = {}
	if villager.activity == TALK and villager.place == villager.house:
		return  # they're in already, and talk to the end (#770)
	if villager.activity != IDLE:
		villager.settle(world)
		villager.leave_talk(world)
		villager.linger_until = 0
		villager.activity = IDLE
	if villager.place != villager.house or villager.is_walking():
		villager.walk_to(villager.house, world)


## Someone sick from hunger still gets up for food when the stores are empty, so that a famine
## ends for everyone once something has grown back.
func _finds_food_while_sick(villager: Villager, world: RefCounted) -> bool:
	if not world.ageing.can_forage_while_sick(villager):
		return false
	if Meals.has_food(villager):
		villager.task = {}
		villager.activity = EAT
		return true
	if not Meals.is_famine(world) or not Meals.forage(villager, world):
		return false
	villager.activity = FORAGE
	return true


static func _event_now(world: RefCounted) -> String:
	if not world.deaths.funeral_of(world, Deaths.COMES_EARLY).is_empty():
		return FUNERAL
	var soon: Array = world.courting.weddings(world, Courting.COMES_EARLY)
	return "" if soon.is_empty() else Courting.WEDDING


## Everyone goes to the grave while someone is buried, and to the well for a wedding, before
## anything else but an order.
func _attends(villager: Villager, world: RefCounted) -> bool:
	var event := _event
	if event.is_empty():
		if villager.activity in [FUNERAL, Courting.WEDDING]:
			villager.activity = IDLE
		return false
	if villager.activity != event:
		villager.settle(world)
		villager.leave_talk(world)
		villager.task = {}
		villager.reserved = {}
		villager.linger_until = 0
		villager.activity = event
		var is_on_the_way: bool = event == FUNERAL and world.deaths.gather(villager, world)
		if not is_on_the_way and Deaths.MEETING_PLACE in world.entities:
			villager.walk_to(Deaths.MEETING_PLACE, world)
	return true


static func _cares(villager: Villager) -> bool:
	return villager.order.get("id") == Ageing.CARE_FOR and not villager.is_walking()


## Whether they're at someone's bedside, or on the way. It takes a whole day, so food is
## brought to them too, and nothing calls them away until it's over.
func _is_caring(villager: Villager, world: RefCounted) -> bool:
	if villager.order.get("id") != Ageing.CARE_FOR:
		return false
	if villager.is_walking():
		return true
	var ill := world.entities.get(villager.order["target"]) as Villager
	if ill == null or not ill.needs_care:
		return false  # over, see _is_under_orders()
	if _score(villager, EAT, world) > FREE_TIME_SCORE and villager.meal <= 0.0:
		Meals.bring_to(villager, FULL - _shortfall(villager, EAT, FULL), world)
	return true


## They eat what's in their hands, and doze at night.
func _doing_while_caring(villager: Villager, world: RefCounted) -> String:
	var has_food := Meals.has_food(villager) or villager.meal > 0.0
	if has_food and _shortfall(villager, EAT, FULL) > 0.0:
		return EAT
	return SLEEP if world.is_bedtime() else villager.activity


## What small children and the ill do: sleep, and eat what's brought to them.
func _stay_home(villager: Villager, world: RefCounted) -> void:
	villager.goals.clear()
	if not world.is_bedtime() and _finds_food_while_sick(villager, world):
		return
	villager.task = {}
	if villager.place != villager.house or villager.is_walking():
		villager.activity = IDLE
		if villager.house in world.entities:
			villager.walk_to(villager.house, world)
		return
	if world.is_bedtime():
		if villager.activity != SLEEP:
			villager.activity = SLEEP
			_end_day(villager, world)
		return
	if villager.activity == EAT and _shortfall(villager, EAT, FULL) > 0.0:
		return
	villager.activity = SLEEP if villager.is_unwell else IDLE
	var hunger := FULL - _shortfall(villager, EAT, FULL)
	if _score(villager, EAT, world) > FREE_TIME_SCORE and Meals.bring_to(villager, hunger, world):
		villager.activity = EAT


## Has them work, if that's what comes first now. A meal or a talk they're in the
## middle of is finished first, and so is an urgent need they can do something about.
func _works(villager: Villager, villagers: Array, world: RefCounted) -> bool:
	if villager.activity != Work.WORK and _score(villager, villager.activity, world) == BUSY_SCORE:
		return false
	var is_off: bool = world.is_bedtime() or world.eras.is_festival(world)
	if is_off or not work.has_work(villager, world):
		return false
	if world.weather.is_storming() and not Jobs.is_indoors(villager.job):
		return _not_now(villager)
	if work.is_meal(world) and _shortfall(villager, EAT, FULL) > 0.0:
		if _can_do(EAT, villager, villagers, world):
			_start(EAT, villager, villagers, world)
			return true
	for activity: String in [EAT, FORAGE, TALK]:
		if (
			_shortfall(villager, activity, _urgent_need_below) > 0.0
			and _can_do(activity, villager, villagers, world)
		):
			return _not_now(villager)
	if villager.activity != Work.WORK:
		villager.settle(world)
		villager.leave_talk(world)
		villager.linger_until = 0
		villager.activity = Work.WORK
	return work.step(villager, world)


## has_work() has already picked a task, and someone who does something else has none.
static func _not_now(villager: Villager) -> bool:
	if villager.activity != Work.WORK:
		villager.task = {}
	return false


## How far the lowest need that an activity fills is below `level`, or 0.
func _shortfall(villager: Villager, activity: String, level: float) -> float:
	var most := 0.0
	var fills := EAT if activity == FORAGE else activity
	for need: Dictionary in _filled_by.get(fills, []):
		most = maxf(most, level - villager.needs[need["id"]])
	return most


## Whether anyone else wants to talk too, even if they're still walking. If so,
## it's worth waiting for them instead of wandering off.
func _has_company(villager: Villager, villagers: Array, world: RefCounted) -> bool:
	for other: Villager in villagers:  # a loop, because it's asked of everyone about everyone
		if other != villager and _wants_company(other, world):
			return true
	return false


## Has nothing to do, and wants to talk more than they want to eat.
func _wants_company(villager: Villager, world: RefCounted) -> bool:
	var is_free: bool = villager.activity == IDLE or villager.activity == WANDER
	if not is_free or world.ageing.stays_home(villager):
		return false
	var wants_to_talk := _score(villager, TALK, world)  # asked first: mostly it's not enough
	return wants_to_talk > FREE_TIME_SCORE and wants_to_talk > _score(villager, EAT, world)


## Walks over to the villager they like most of those who also want to talk
## (decisions 0019 and 0022).
## They stay put, because someone who is walking isn't company to seek.
func _seek_company(villager: Villager, villagers: Array, world: RefCounted) -> void:
	var company := _find_partner(villager, villagers, INF, world)
	if company != null:
		villager.walk_beside(company, _talk_radius / 2.0, world)


## What comes before anything they planned: gifts from the god, water, a
## festival, then what the sea left on the beach.
static func _has_something_on(villager: Villager, world: RefCounted) -> bool:
	return [world.powers, world.water, world.eras, world.planting, world.tide].any(
		func(what: RefCounted) -> bool: return what.spend(villager, world)
	)


## Stays a while after arriving somewhere, then moves on.
func _spend_free_time(villager: Villager, world: RefCounted) -> void:
	if _has_something_on(villager, world):
		return
	if villager.goals.is_empty() and _keeps_company(villager, world):
		return
	if villager.goals.is_empty():
		if world.evenings.spend(villager, world):
			return
		if world.habits.begin(villager, world):
			villager.linger_until = 0
			_move_on(villager, world)
			return
	if world.tick < villager.linger_until:
		return
	var goal: Dictionary = {} if villager.goals.is_empty() else villager.goals[0]
	if goal.get("id") == Gathering.GATHER:
		_gather_as_planned(goal, villager, world)
		return
	var is_going: bool = not goal.is_empty() and not goal["is_reached"]
	if is_going and _is_at_goal(goal, villager, world):
		goal["is_reached"] = true
		villager.linger_until = world.tick + _wander_linger_minutes
		_reached(goal, villager, world)
	elif villager.linger_until == 0 and not is_going:
		villager.linger_until = world.tick + _wander_linger_minutes
	else:
		_move_on(villager, world)


## A minute of a goal to gather. Once the load is in a store, or if there's nothing
## left to gather, they go on with the next goal.
func _gather_as_planned(goal: Dictionary, villager: Villager, world: RefCounted) -> void:
	if goal.get("last_tick", -1) != world.tick - 1:
		goal.erase("work_until")  # something came in between, so they start that unit again
	goal["last_tick"] = world.tick
	var item: String = world.entities[goal["target"]].resource["item"]
	var had_some := item in villager.carrying
	if Gathering.step(villager, goal, false, false, world):
		return
	if had_some and item not in villager.carrying:
		_reached(goal, villager, world)
	villager.goals.pop_front()
	_move_on(villager, world)


## Something they planned is worth remembering, and a habit isn't.
func _reached(goal: Dictionary, villager: Villager, world: RefCounted) -> void:
	world.habits.note(villager, goal["id"], goal["target"], world)
	if not goal.get("is_habit", false):
		world.goal_reached.emit(world, villager, goal)


## Sets off for the next goal of their plan, or strolls if there's none left. One
## they can't get to is given up.
func _move_on(villager: Villager, world: RefCounted) -> void:
	villager.linger_until = 0
	while not villager.goals.is_empty():
		var goal: Dictionary = villager.goals[0]
		if goal["id"] == Gathering.GATHER:
			return  # see _gather_as_planned()
		if not goal["is_reached"]:
			var other := world.entities.get(goal["target"]) as Villager
			if _is_at_goal(goal, villager, world):
				return
			if other != null and other.is_walking():
				if _is_worth_waiting(goal, world):
					return
			elif other != null and villager.walk_beside(other, _talk_radius / 2.0, world):
				return
			if goal["target"] in world.entities and other == null:
				if villager.walk_to(goal["target"], world):
					return
		villager.goals.pop_front()
	_stroll(villager, world)


## Someone they want to see is walking, so they wait to see where that goes. The
## time counts from the first wait, so nobody is chased around all day.
func _is_worth_waiting(goal: Dictionary, world: RefCounted) -> bool:
	if "wait_until" not in goal:
		goal["wait_until"] = world.tick + _wander_linger_minutes
	return world.tick < goal["wait_until"]


func _is_at_goal(goal: Dictionary, villager: Villager, world: RefCounted) -> bool:
	var other := world.entities.get(goal["target"]) as Villager
	if other == null:
		return villager.place == goal["target"]
	if other.is_walking():
		return false
	return villager.position.distance_to(other.position) <= _talk_radius


## Goes where someone else is or is going: a child with the parent they spend the day with, or
## a couple with each other.
func _keeps_company(villager: Villager, world: RefCounted) -> bool:
	var guide := Families.guide_of(villager, world)
	if guide == null:
		guide = world.courting.date_of(villager, world)
	if guide == null:
		return false
	villager.linger_until = 0
	if guide.is_walking():
		if guide.destination in world.entities and guide.destination != villager.place:
			villager.walk_to(guide.destination, world)
	elif villager.position.distance_to(guide.position) > _talk_radius:
		if not villager.walk_beside(guide, _talk_radius / 2.0, world):
			villager.walk_to(guide.place, world)
	return true


## Sets off for another place near home, or stays put if there isn't one.
func _stroll(villager: Villager, world: RefCounted) -> void:
	if _keeps_company(villager, world):
		return
	villager.linger_until = 0
	var home: Place = world.entities.get(villager.house)
	if home == null:
		return
	var nearby: Array[String] = []
	for place: Place in world.entities_of("place"):
		var distance := home.position.distance_to(place.position)
		if place.id != villager.place and distance <= _wander_radius:
			nearby.append(place.id)
	if not nearby.is_empty():
		villager.walk_to(nearby[_pick(villager.id, world.tick, nearby.size())], world)


## A number from 0 to `count` - 1 that looks random but is always the same for
## the same villager and tick, so a loaded world plays out like the original.
func _pick(id: String, tick: int, count: int) -> int:
	return ("%s %d" % [id, tick]).md5_buffer().decode_u32(0) % count


## How much a villager wants to do something: how far the need it fills is
## below the point where they act on it.
func _score(villager: Villager, activity: String, world: RefCounted) -> float:
	if activity == FORAGE:
		return BUSY_SCORE if villager.activity == FORAGE else _score(villager, EAT, world)
	var score := FREE_TIME_SCORE
	var is_full := true
	for need: Dictionary in _filled_by.get(activity, []):
		var value: float = villager.needs[need["id"]]
		var act_below: float = need["act_below"]
		# Only asked when it could make a difference, because everyone asks it of everyone.
		if activity == TALK and act_below + COUPLES_TALK_SOONER - value > score:
			if world.courting.sweetheart_of(villager, world) != null:
				act_below += COUPLES_TALK_SOONER
		score = maxf(score, act_below - value)
		is_full = is_full and value >= FULL
	if villager.activity == activity and (activity == TALK or not is_full):
		return BUSY_SCORE
	return score


func _can_do(activity: String, villager: Villager, villagers: Array, world: RefCounted) -> bool:
	if activity == villager.activity:
		return true
	match activity:
		TALK:
			return _find_partner(villager, villagers, _talk_radius, world) != null
		EAT:
			return Meals.can_eat(villager, world)
		FORAGE:
			return Meals.can_forage(villager, world)
	return villager.house in world.entities  # to sleep


func _start(activity: String, villager: Villager, villagers: Array, world: RefCounted) -> void:
	# What they do next can depend on where they are on the way.
	villager.settle(world)
	villager.leave_talk(world)
	villager.task = {}
	if activity == TALK:
		var partner := _find_partner(villager, villagers, _talk_radius, world)
		partner.task = {}
		villager.start_talking(partner, world.tick + _talk_minutes)
		partner.start_talking(villager, world.tick + _talk_minutes)
		world.talks.start(villager, partner, world)
		world.talk_started.emit(world, villager, partner)
		return
	if activity == WANDER:
		villager.activity = activity
		_move_on(villager, world)
		return
	if activity in [EAT, SLEEP]:
		villager.reserved = {}
	if activity == EAT:
		var hunger := FULL - _shortfall(villager, EAT, FULL)
		villager.activity = EAT if Meals.set_off_to_eat(villager, hunger, world) else IDLE
	elif activity == FORAGE:
		villager.activity = FORAGE if Meals.forage(villager, world) else IDLE
	elif activity == IDLE:
		villager.activity = IDLE
	elif villager.walk_to(villager.house, world):
		villager.activity = activity
		_end_day(villager, world)


## Only once a night, even if an order gets them out of bed. Nights run past
## midnight, so the day they got up on is what counts.
func _end_day(villager: Villager, world: RefCounted) -> void:
	if villager.reflected_day != villager.planned_day:
		villager.reflected_day = villager.planned_day
		world.day_ended.emit(world, villager)


## The one they're courting, or else the villager they like most, of those within `reach`
## meters who have nothing to do and also want to talk more than they want to eat. If they
## like several as much, the closest.
func _find_partner(
	villager: Villager, villagers: Array, reach: float, world: RefCounted
) -> Villager:
	var best: Villager = null
	var best_rank := []
	if villager.is_walking():
		return null
	for other: Villager in villagers:
		if other == villager or other.is_walking():
			continue
		var distance := villager.position.distance_to(other.position)
		if distance > reach or not _wants_company(other, world):
			continue
		if world.talks.is_too_soon(villager, other, world):
			continue
		var is_sweetheart: bool = world.courting.sweetheart_of(villager, world) == other
		if world.feuds.are_feuding(villager, other) and not is_sweetheart:
			continue
		var rank := [not is_sweetheart, -world.relationships.score(villager, other), distance]
		if best == null or rank < best_rank:
			best = other
			best_rank = rank
	return best
