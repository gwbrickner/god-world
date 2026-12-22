extends RefCounted
## Asks for each villager's morning plan, and gives them its goals (decision
## 0022). Without a brain, or with no usable answer, they have no goals and wander.
##
## They think about the day while they sleep (#391): from midnight on, one after the other, so
## that never more plans wait than the model gets done. Who went without a plan the longest goes
## first. The plan starts when they get up. Whoever has none by then asks in the morning.
## A plan can come with a building they ask their god for, or a request of someone else
## that they back (decisions 0031 and 0036), with what they do about courting, and
## with a name for the child they're expecting (0040).

const Ageing := preload("res://ageing.gd")
const Families := preload("res://families.gd")
const Goals := preload("res://goals.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

## How many plans can wait for the brain at night: one it's busy with, and the next.
const MOST_AT_NIGHT := 2

## And in the morning, so that they don't push each other out of the brain's queue.
const MOST_IN_THE_MORNING := 10

## How often it's tried for one villager and day.
const MOST_TRIES := 2

var _thoughts: Thoughts
var _asked: Dictionary[String, int] = {}  # villager id -> the number of their latest request
var _waiting: Dictionary[int, bool] = {}  # the numbers of requests without an answer yet
var _tries: Dictionary[String, int] = {}  # villager id -> how often, since midnight
var _number := 0


func _init(world: World, thoughts: Thoughts) -> void:
	_thoughts = thoughts
	world.day_started.connect(_on_day_started)
	world.minute_passed.connect(_on_minute_passed)
	world.midnight.connect(_on_midnight)
	world.died.connect(_on_died)
	world.child_born.connect(_on_child_born)


## An answer that comes now would be too late, so nobody waits for one from yesterday.
func _on_midnight(_world: World) -> void:
	_asked.clear()
	_waiting.clear()
	_tries.clear()


## At night, the next one asks as soon as there's room.
func _on_minute_passed(world: World) -> void:
	if world.calendar.minute_of_day(world.tick) >= world.calendar.MORNING_MINUTE:
		return
	if _waiting.size() >= MOST_AT_NIGHT:
		return
	var next := _next(world)
	if next != null:
		_ask(world, next)


## Who still needs a plan for today and hasn't asked, whoever has a dream first. Null if there's
## nobody.
func _next(world: World) -> Villager:
	var today: int = world.calendar.days_elapsed(world.tick)
	var best: Villager = null
	var best_rank := []
	for villager: Villager in world.entities_of("villager"):
		if villager.planned_day == today or villager.night_plan.get("day", -1) == today:
			continue
		if villager.id in _asked or _tries.get(villager.id, 0) >= MOST_TRIES:
			continue
		if not world.ageing.plans_on(villager, today):
			continue
		var turn := Ageing.roll(villager.id, "plans %d" % today, world)
		var rank := [int(villager.dream.is_empty()), villager.last_plan_day, turn]
		if best == null or rank < best_rank:
			best = villager
			best_rank = rank
	return best


## What happened tonight changes what they want to do tomorrow, so they think again.
func _on_died(_world: World, _one: Dictionary, mourners: Array) -> void:
	for villager: Villager in mourners:
		_think_again(villager)


func _on_child_born(world: World, child: Villager) -> void:
	for villager: Villager in Families.parents_of(child, world):
		_think_again(villager)


func _think_again(villager: Villager) -> void:
	villager.night_plan = {}
	_asked.erase(villager.id)
	_tries.erase(villager.id)


func _on_day_started(world: World, villager: Villager) -> void:
	var plan: Dictionary = villager.night_plan
	villager.night_plan = {}
	if plan.get("day", -1) == villager.planned_day:
		_follow(world, plan["answer"], villager)
	elif world.ageing.plans_on(villager, villager.planned_day):
		if villager.id not in _asked and _waiting.size() < MOST_IN_THE_MORNING:
			_ask(world, villager)


func _ask(world: World, villager: Villager) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	_number += 1
	var on_answer := _on_answer.bind(villager.id, today, _number)
	var menu := Goals.menu(villager, world)
	var others := world.entities_of("villager")
	others.erase(villager)
	var trigger := {"kind": "morning_plan"}
	if world.routine.work.is_worker(villager):
		trigger["detail"] = world.routine.work.hours_text()
	var offer := world.requests.offer(villager, world)
	var extra := {} if offer.is_empty() else {"proposals": offer}
	var courtship := world.courting.offer(villager, world)
	if not courtship.is_empty():
		extra["courtship"] = courtship
	var names := world.births.names_for(villager, world)
	if not names.is_empty():
		extra["name_child"] = {"names": names}
	var is_night: bool = villager.planned_day != today
	if is_night:
		extra["time_text"] = world.calendar.time_text(world.calendar.next_morning(world.tick))
		if not villager.dream.is_empty():
			extra["dream"] = villager.dream
	if _thoughts.ask(world, villager, trigger, menu, on_answer, others, extra):
		_asked[villager.id] = _number
		_waiting[_number] = true
		_tries[villager.id] = _tries.get(villager.id, 0) + 1


func _on_answer(world: World, body: Dictionary, villager_id: String, day: int, number: int) -> void:
	_waiting.erase(number)
	if _asked.get(villager_id, 0) != number:
		return  # something happened since, and they think again
	_asked.erase(villager_id)
	var villager := world.entities.get(villager_id) as Villager
	if villager == null or body["status"] != "ok":
		return
	if world.calendar.days_elapsed(world.tick) != day or world.ageing.stays_home(villager):
		return  # too late
	villager.last_plan_day = day
	if villager.planned_day != day:
		villager.night_plan = {"day": day, "answer": body}  # for when they get up
	elif not world.is_bedtime():
		_follow(world, body, villager)


func _follow(world: World, body: Dictionary, villager: Villager) -> void:
	if world.ageing.stays_home(villager):
		return
	if "propose" in body and not world.requests.ask_for(villager, body["propose"], world):
		print("plan: %s can't ask for %s" % [villager.id, body["propose"]["building"]])
	if "back" in body and not world.requests.back(villager, body["back"]["request_id"]):
		print("plan: %s can't back %s" % [villager.id, body["back"]["request_id"]])
	if "courtship" in body:
		var chosen: Dictionary = body["courtship"]
		if not world.courting.choose(villager, chosen["choice"], chosen["villager_id"], world):
			print("plan: %s can't %s %s" % [villager.id, chosen["choice"], chosen["villager_id"]])
	if "child_name" in body:
		world.births.choose_name(villager, body["child_name"], world)
	var choices: Array = [{"action": body["action"], "target": body["target"]}]
	choices.append_array(body.get("then", []))
	villager.goals = Goals.from_choices(choices, villager, world)
	if villager.goals.size() < choices.size():
		print("plan: %s has %d of %d goals" % [villager.id, villager.goals.size(), choices.size()])
	if villager.activity == "wander" and not villager.goals.is_empty():
		villager.activity = "idle"  # so that they start on the plan at the next tick
