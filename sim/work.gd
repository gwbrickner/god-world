extends RefCounted
## What adults do during work hours (decision 0028): build, make things, or gather one
## load at a time of what their job is about, or of what the village needs most if that has run out.

const Animals := preload("res://animals.gd")
const Ageing := preload("res://ageing.gd")
const Construction := preload("res://construction.gd")
const Crafting := preload("res://crafting.gd")
const Curiosity := preload("res://curiosity.gd")
const Families := preload("res://families.gd")
const Farming := preload("res://farming.gd")
const Gathering := preload("res://gathering.gd")
const Geese := preload("res://geese.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Rats := preload("res://rats.gd")
const Thinking := preload("res://thinking.gd")
const Tools := preload("res://tools.gd")
const Trades := preload("res://trades.gd")
const Villager := preload("res://villager.gd")

## Nobody fells a tree while the stores have so many times the wood that the village wants (#727).
## Otherwise a whole winter goes into the forest, because there's little else to gather then.
const TREES := "tree"
const PLENTY := 1.5

const WORK := "work"
## Minutes: they start 0 to 9 of them late (see late_by).
const LATEST_START := 10

## Everyone's trade, and how good they are at it.
var trades: Trades

var _jobs: Jobs
var _hours: Dictionary
var _expect := {}  # see _next_task
var _start := 0
var _end := 0
var _meal := 0
var _ageing: Ageing
var _curiosity: Curiosity
var _daily_ideas := 0  # for an ordinary scholar


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_hours = config["work_hours"]
	_start = _minute(_hours["start"])
	_end = _minute(_hours["end"])
	_meal = _minute(_hours["meal"])
	_ageing = Ageing.new(config)
	trades = Trades.new(config)
	_jobs = Jobs.new(config, _end - _start)
	_curiosity = Curiosity.new(config)
	_daily_ideas = int(config["thinking"]["scholar_extra_thoughts"])


## Has a job of their own. Older children only help with a parent's.
func is_worker(villager: Villager) -> bool:
	return _ageing.stage_of(villager) == "adult"


## Everybody begins a little after the hour, not all in the same minute: 0 to 9 minutes by their
## id, the same every day. It also keeps every choosing of a first task out of one tick.
static func late_by(villager: Villager) -> int:
	return absi(villager.id.hash()) % LATEST_START


func is_time(world: RefCounted) -> bool:
	var minute: int = world.calendar.minute_of_day(world.tick)
	return minute >= _start and minute < _end


## Every morning, once they're up.
func hand_out_jobs(world: RefCounted) -> void:
	if world.is_bedtime():
		return
	var workers := []
	for villager: Villager in world.entities_of("villager"):
		if is_worker(villager):
			workers.append(villager)
		elif not villager.job.is_empty():
			villager.job = ""  # too old by now, or a child: see below
			villager.has_fixed_job = false
	trades.pick(workers, world)
	world.debts.start_day(workers, world)
	_jobs.hand_out(workers, world)
	for villager: Villager in world.entities_of("villager"):
		if _ageing.is_helper(villager):
			villager.job = _job_to_help_with(villager, world)


## The first job of a parent that isn't building. "" if there's none, and then they just
## follow a parent around.
func _job_to_help_with(villager: Villager, world: RefCounted) -> String:
	for parent: Villager in Families.parents_of(villager, world):
		if parent.job == Jobs.farmer() and not parent.job.is_empty():
			return parent.job
		if not Jobs.items(parent.job).is_empty() or not Jobs.recipes(parent.job).is_empty():
			return parent.job
	return ""


## The scholars' extra thoughts, each at its time of the day.
func hand_out_thoughts(world: RefCounted) -> void:
	if not is_time(world):
		return
	var minute: int = world.calendar.minute_of_day(world.tick)
	for villager: Villager in world.entities_of("villager"):
		if villager.job == Jobs.scholar() and is_worker(villager):
			var count := _curiosity.daily(_daily_ideas, villager)
			if minute not in Thinking.times(count, _start, _end):
				continue
			var luck := Ageing.roll(villager.id, "idea %d" % world.tick, world)
			if luck >= world.punishments.idea_factor(villager):
				continue  # fear leaves little room for ideas
			if not world.ageing.stays_home(villager):
				world.idea_due.emit(world, villager)


## Gives everyone but those with a job from the god a new one, for example because
## there's something to build now.
func hand_out_again(world: RefCounted) -> void:
	for villager: Villager in world.entities_of("villager"):
		if not villager.has_fixed_job:
			villager.job_day = -1


## Makes this their job until the god says otherwise. With "" they get one by the
## rule again, right away. They stop what they were gathering, but not a load they
## already have in their hands.
func set_job(villager: Villager, job: String) -> void:
	villager.has_fixed_job = not job.is_empty()
	if villager.has_fixed_job:
		villager.job = job
	else:
		villager.job_day = -1
	if villager.activity == WORK:
		villager.activity = "idle"
		villager.task = {}


## As a share of the usual: children who help are slower, and practice at a trade makes faster.
func pace_of(villager: Villager) -> float:
	return _ageing.work_factor(villager) * trades.speed_of(villager)


## How short the village is of what a job is for, 0 to 1.
func shortage(job: String, world: RefCounted) -> float:
	return _jobs.shortage(job, world)


func scholars_wanted(world: RefCounted) -> int:
	return _jobs.scholars_wanted(world)


func day_minutes() -> int:
	return _end - _start


func starts_now(world: RefCounted) -> bool:
	return world.calendar.minute_of_day(world.tick) == _start


## The minute that everyone at work goes off to eat.
func is_meal(world: RefCounted) -> bool:
	return world.calendar.minute_of_day(world.tick) == _meal


## For a morning plan.
func hours_text() -> String:
	return (
		"you work from %s to %s, with a meal at %s, so plan only your free time"
		% [_hours["start"], _hours["end"], _hours["meal"]]
	)


## Whether they have work right now. After hours they still finish the load they're
## on. Gives them something to do if they have nothing yet.
func has_work(villager: Villager, world: RefCounted) -> bool:
	var has_job := _ageing.is_helper(villager) and not villager.job.is_empty()
	if not has_job and not is_worker(villager) or world.debts.has_day_off(villager, world):
		return false
	if villager.task.is_empty() and is_time(world) and _has_begun(villager, world):
		villager.task = _next_task(villager, world)
	return not villager.task.is_empty()


## Their work has started, but not for them yet: they wait where they are.
func is_waiting_to_begin(villager: Villager, world: RefCounted) -> bool:
	if not villager.task.is_empty() or not is_time(world) or _has_begun(villager, world):
		return false
	var has_job := _ageing.is_helper(villager) and not villager.job.is_empty()
	return (has_job or is_worker(villager)) and not world.debts.has_day_off(villager, world)


func _has_begun(villager: Villager, world: RefCounted) -> bool:
	return world.calendar.minute_of_day(world.tick) >= _start + late_by(villager)


## One tick of work. Returns false when there's nothing left to do.
func step(villager: Villager, world: RefCounted) -> bool:
	if villager.task.has("is_on_way") and villager.is_walking():
		return true
	villager.task["is_on_way"] = true
	if _go_on(villager, world):
		return true
	villager.task = {}
	return has_work(villager, world) and _go_on(villager, world)


func _go_on(villager: Villager, world: RefCounted) -> bool:
	var task := villager.task
	var is_time_up := not is_time(world)
	var goes_on := false
	match task["id"]:
		Construction.BUILD:
			goes_on = Construction.step(villager, task, is_time_up, false, world)
		Crafting.CRAFT:
			goes_on = Crafting.step(villager, task, is_time_up, world)
		Farming.FARM:
			goes_on = world.farming.step_work(villager, task, is_time_up, world)
		Animals.HERD:
			goes_on = world.animals.step_work(villager, task, is_time_up, world)
		Geese.GUARD:
			goes_on = world.geese.step_work(villager, task, is_time_up, world)
		Rats.CLEAR:
			goes_on = world.rats.step_work(villager, task, is_time_up, world)
		Thinking.THINK:
			goes_on = Thinking.step(villager, task, is_time_up, world)
		Tools.FETCH:
			goes_on = world.tools.step(villager, task, world)
		_:
			goes_on = Gathering.step(villager, task, is_time_up, false, world)
	return goes_on


## A load of what's lowest compared with what the village wants of it, from the
## nearest place that has some. What they already hold comes first. {} if there's
## nothing to gather anywhere.
func _next_task(villager: Villager, world: RefCounted) -> Dictionary:
	_expect = {}  # what's expected is counted once for a pick, and forgotten after it
	var task := _pick_task(villager, world)
	_expect = {}
	return task


func _pick_task(villager: Villager, world: RefCounted) -> Dictionary:
	if villager.job == Jobs.scholar():
		return Thinking.task_for(villager, world)
	var task := _craft_task(villager, world)
	if task.is_empty() and is_worker(villager):
		task = world.rats.task_for(villager, world)
	if task.is_empty() and is_worker(villager):
		task = world.tools.task_for(villager, world)
	if task.is_empty() and villager.job == Jobs.builder():
		task = Construction.task_for(villager, world)
	if task.is_empty() and villager.job == Jobs.farmer():
		task = world.geese.task_for(villager, world)
		if task.is_empty():
			task = world.farming.task_for(villager, world)
		if task.is_empty():
			task = world.animals.task_for(villager, world)
	if task.is_empty():
		var is_theirs := func(place: Place) -> bool:
			return Jobs.gathers_at(villager.job, place, world)
		task = _task_for(Jobs.items(villager.job), villager, world, is_theirs)
	if task.is_empty():
		task = _task_for(
			world.stores.wanted(), villager, world, func(_p: Place) -> bool: return true
		)
	return task


func _craft_task(villager: Villager, world: RefCounted) -> Dictionary:
	for recipe: String in Jobs.recipes(villager.job):
		if _is_wanted(recipe, villager, world):
			var craft := Crafting.task_for(recipe, villager, world)
			if not craft.is_empty():
				return craft
	return {}


## Whether the stores will have less than the village wants of what it makes.
func _is_wanted(recipe: String, villager: Villager, world: RefCounted) -> bool:
	return Crafting.recipe(recipe)["outputs"].keys().any(
		func(item: String) -> bool:
			return _expected(item, villager, world) < world.stores.target(item, world)
	)


## Only at places that `can_go` says yes to.
func _task_for(items: Array, villager: Villager, world: RefCounted, can_go: Callable) -> Dictionary:
	var best := {}
	var lowest := INF
	for item: String in items:
		if item not in world.stores.wanted():
			continue
		var spot := _nearest_spot(item, villager, world, can_go)
		if spot == null:
			continue
		var share: float = (
			float(_expected(item, villager, world)) / world.stores.target(item, world)
		)
		if item in villager.carrying:
			share = -INF
		elif spot.wild == TREES and share >= PLENTY:
			continue
		if share < lowest:
			lowest = share
			best = {"id": Gathering.GATHER, "target": spot.id, "until_tick": 0}
	return best


func _nearest_spot(item: String, villager: Villager, world: RefCounted, can_go: Callable) -> Place:
	var has_it := func(place: Place) -> bool:
		return place.has_some() and place.resource["item"] == item and can_go.call(place)
	var spots: Array = world.overuse.leave_alone(world.entities_of("place").filter(has_it), world)
	spots = world.taboos.keep_away(spots, world)
	return Place.nearest(world.feuds.keep_apart(villager, spots, world), villager, world)


## How many the stores will have once the others bring in what they're fetching, so
## they don't all go for the same thing. What buildings still need is taken off.
func _expected(item: String, villager: Villager, world: RefCounted) -> int:
	if _expect.is_empty():
		_expect = _count_expected(villager, world)
	var count: int = _expect["totals"].get(item, 0) - _expect["missing"].get(item, 0)
	return count + _expect["held"].get(item, 0)


## What the stores have, what buildings still need and what the others hold or are about to
## bring, for every item at once: nothing changes while one villager picks a task.
func _count_expected(villager: Villager, world: RefCounted) -> Dictionary:
	var held := {}
	for other: Villager in world.entities_of("villager"):
		if other == villager:
			continue
		var job := other.order if other.order.get("id") == Gathering.GATHER else other.task
		var items: Array = other.carrying.keys()
		if job.get("id") == Gathering.GATHER:
			items.append(world.entities[job["target"]].resource["item"])
		if other.task.get("id") == Crafting.CRAFT:
			items.append_array(Crafting.recipe(other.task["recipe"])["outputs"].keys())
		var mine := {}
		for item: String in items:
			mine[item] = _held_by(other, item, job, world)
		for item: String in mine:
			held[item] = held.get(item, 0) + mine[item]
	return {
		"totals": world.stores.totals(world),
		"missing": Construction.missing_everywhere(world),
		"held": held,
	}


## What one villager has of an item, or has set out to bring.
func _held_by(other: Villager, item: String, job: Dictionary, world: RefCounted) -> int:
	var held: int = other.carrying.get(item, 0)
	if job.get("id") == Gathering.GATHER and world.entities[job["target"]].resource["item"] == item:
		held = maxi(held, world.carts.load_of(other, item, world))
	if other.task.get("id") == Crafting.CRAFT:
		held = maxi(held, Crafting.recipe(other.task["recipe"])["outputs"].get(item, 0))
	return held


## "08:30" as minutes since midnight.
static func _minute(clock: String) -> int:
	return int(clock.get_slice(":", 0)) * 60 + int(clock.get_slice(":", 1))
