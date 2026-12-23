extends RefCounted
## Who does what during work hours (decisions 0028 and 0043), a job from content/jobs/, by rule
## and with no AI. Each morning the adults go to their own trade (trades.gd). If that has no
## work today, they do what the village will be shortest of. When it badly needs builders,
## farmers or food, others help out for the day too. A job the god gave someone stays theirs.

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Crafting := preload("res://crafting.gd")
const Items := preload("res://items.gd")
const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Tools := preload("res://tools.gd")
const Villager := preload("res://villager.gd")

const GATHER := "gather"
const BUILD := "build"
const CRAFT := "craft"
const FARM := "farm"
const HEAL := "heal"
const THINK := "think"

const BREAD := "bread"

## The kinds of work that are done inside.
const INDOORS := [CRAFT, HEAL, THINK]

## Food workers bring in this many times what everyone eats while food is short. A placeholder.
const SPARE_FOOD := 1.25

## With food for less than this many days, it comes before everything else: nobody goes building
## while the only one who could bring food is needed for it (#351). A placeholder too.
const HUNGRY_DAYS := 5.0

static var _all: Dictionary[String, Dictionary] = {}

var _work_minutes := 0
var _max_builder_share := 0.0
var _villagers_per_scholar := 0


## Takes the parsed content/config/world.json. `work_minutes` is how long a working day is.
func _init(config: Dictionary, work_minutes: int) -> void:
	var economy: Dictionary = config["economy"]
	_max_builder_share = economy["max_builder_share"]
	_work_minutes = work_minutes
	_villagers_per_scholar = int(config["thinking"]["villagers_per_scholar"])


## The job's name, for example "woodcutter".
static func label(id: String) -> String:
	return _jobs()[id]["label"]


static func plural(id: String) -> String:
	return "%ss" % label(id)


## Every job there is, as targets on a menu.
static func choices() -> Array:
	return _jobs().keys().map(func(id: String) -> Dictionary: return {"id": id, "label": label(id)})


static func all() -> Array:
	return _jobs().keys()


## "gather", "build" and so on. "" for no job.
static func kind_of(id: String) -> String:
	return _jobs()[id]["kind"] if exists(id) else ""


## Whether it goes on in a storm.
static func is_indoors(id: String) -> bool:
	return kind_of(id) in INDOORS


static func exists(id: String) -> bool:
	return id in _jobs()


## The items a job brings in. Empty for one that isn't about gathering.
static func items(id: String) -> Array:
	return _jobs()[id].get("items", []) if exists(id) else []


## The recipes someone with this job makes. Empty for one that isn't about that.
static func recipes(id: String) -> Array:
	return _jobs()[id].get("recipes", []) if exists(id) else []


## The job of putting up buildings, or "".
static func builder() -> String:
	return _of_kind(BUILD)


## The job of working the fields, or "".
static func farmer() -> String:
	return _of_kind(FARM)


## The trait that suits a job, or "".
static func trait_for(job: String) -> String:
	return "" if job.is_empty() else _jobs()[job].get("trait", "")


## The job of thinking up ideas, or "".
static func scholar() -> String:
	return _of_kind(THINK)


static func _of_kind(kind: String) -> String:
	for id: String in _jobs():
		if _jobs()[id]["kind"] == kind:
			return id
	return ""


## Gives each of these villagers who has none yet their job for today.
func hand_out(workers: Array, world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	if workers.all(func(villager: Villager) -> bool: return villager.job_day == today):
		return
	# What buildings still need isn't there for anything else.
	var stock: Dictionary = world.stores.totals(world).duplicate()
	var wanted := Construction.missing_everywhere(world)
	for item: String in wanted:
		stock[item] = stock.get(item, 0) - wanted[item]
	var in_stores := stock.duplicate()
	var hands := {
		scholar(): scholars_wanted(world),
		builder(): _builders_needed(workers, world),
		farmer(): mini(world.farming.farmers_needed(world), workers.size() / 2),
	}
	var at_trade := []
	var free := []
	for villager: Villager in workers:
		if not villager.has_fixed_job and villager.job_day != today:
			free.append(villager)
			continue
		_count_on(villager.job, stock, world)
		if villager.job in hands:
			hands[villager.job] -= 1
	for villager: Villager in free.duplicate():
		if not _has_work(villager.trade, hands, stock, world):
			continue
		if villager.trade in hands:
			hands[villager.trade] -= 1
		villager.job = villager.trade
		_count_on(villager.job, stock, world)
		at_trade.append(villager)
		free.erase(villager)
	var needed := _badly_needed(hands, in_stores, workers, free, world)
	_call_in(free, at_trade, needed.size(), hands, workers.size() / 2)
	needed = needed.slice(0, free.size())
	for job: String in needed:
		_count_on(job, stock, world)
	while needed.size() < free.size():
		var job := _most_needed(stock, world)
		if not job.is_empty():
			_count_on(job, stock, world)
		needed.append(job)
	_match(free, needed)
	for villager: Villager in workers:
		villager.job_day = today


## Whether there's anything to do in a trade today. Healers go to the ill by themselves.
func _has_work(trade: String, hands: Dictionary, stock: Dictionary, world: RefCounted) -> bool:
	if trade in hands:
		return hands[trade] > 0
	var item := _lowest_item(trade, stock, world)
	if item.is_empty():
		return false
	return kind_of(trade) != CRAFT or _share(item, stock, world) < 1.0


## The jobs that still need someone today, the most urgent first: what buildings and fields need,
## what the village has none of but could make (tools), and food while it's short. Only so many are
## called in, so tools go before the villagers' own buildings, but not before the god's (#372).
## With less food than for HUNGRY_DAYS, that comes before everything.
func _badly_needed(
	hands: Dictionary, stock: Dictionary, workers: Array, free: Array, world: RefCounted
) -> Array:
	var needed := []
	for job: String in hands:
		for i in maxi(hands[job], 0):
			needed.append(job)
	for job: String in _jobs():
		var item := _lowest_item(job, stock, world) if kind_of(job) == CRAFT else ""
		if item == Tools.TOOL and stock.get(item, 0) <= 0:
			if not workers.any(func(v: Villager) -> bool: return v not in free and v.job == job):
				needed.insert(needed.size() if _is_his_going_up(world) else 0, job)
	var food_job := _quickest_food_job(world)
	if food_job.is_empty() or not world.farming.is_food_short(world):
		return needed
	var food: String = items(food_job)[0]
	var people: int = world.entities_of("villager").size()
	var eaten: float = world.routine.hunger_a_day() * people / Items.food(food)
	var a_day := _work_minutes / float(_minutes_per_unit(food, food_job, world))
	var wanted := ceili(eaten * SPARE_FOOD / a_day)
	for villager: Villager in workers:
		wanted -= int(villager not in free and brings_food(villager.job))
	var for_food := []
	for i in maxi(wanted, 0):
		for_food.append(food_job)
	if world.farming.days_of_food(world) >= HUNGRY_DAYS:
		return needed + for_food
	var is_farming := func(job: String) -> bool: return job == farmer()  # a harvest is food too
	var others := needed.filter(func(job: String) -> bool: return job != farmer())
	return needed.filter(is_farming) + for_food + others


static func _is_his_going_up(world: RefCounted) -> bool:
	return Construction.sites(world).any(
		func(site: Place) -> bool:
			return Construction.is_from_god(site) and Construction.has_material(site, world)
	)


static func brings_food(job: String) -> bool:
	return items(job).any(func(item: String) -> bool: return item in Items.foods())


static func _quickest_food_job(world: RefCounted) -> String:
	var best := ""
	var fewest := 0
	for id: String in _jobs():
		if not brings_food(id):
			continue
		var minutes := _minutes_per_unit(items(id)[0], id, world)
		if minutes > 0 and (best.is_empty() or minutes < fewest):
			best = id
			fewest = minutes
	return best


## Frees some who are at their trade, the least practised first, until there are `count` to
## help out. Never more than `most`, and nobody who's badly needed where they are.
static func _call_in(
	free: Array, at_trade: Array, count: int, hands: Dictionary, most: int
) -> void:
	var others := at_trade.filter(
		func(v: Villager) -> bool: return v.trade not in hands and not brings_food(v.trade)
	)
	others.sort_custom(
		func(a: Villager, b: Villager) -> bool:
			return [a.practice_days, a.id] < [b.practice_days, b.id]
	)
	for villager: Villager in others.slice(0, most):
		if free.size() >= count:
			return
		free.append(villager)


## How short the village is of what a job is for, 0 to 1.
func shortage(job: String, world: RefCounted) -> float:
	match kind_of(job):
		BUILD:
			return 0.5 if Construction.sites(world).is_empty() else 1.0
		FARM:
			return float(world.farming.is_food_short(world))
		HEAL:
			return 0.5
		THINK:
			return 1.0
	var stock: Dictionary = world.stores.totals(world)
	var item := _lowest_item(job, stock, world)
	return 0.0 if item.is_empty() else clampf(1.0 - _share(item, stock, world), 0.0, 1.0)


## Whether it's part of this job to gather at a place. Some spots are for one job, such as the
## fisher's, and that job sticks to them if there are any.
static func gathers_at(job: String, place: Place, world: RefCounted) -> bool:
	var whose: String = place.resource.get("job", "")
	if not whose.is_empty():
		return whose == job
	return not world.entities_of("place").any(
		func(other: Place) -> bool: return other.resource.get("job", "") == job
	)


func scholars_wanted(world: RefCounted) -> int:
	return world.entities_of("villager").size() / _villagers_per_scholar


## At most a part of the workers, so that someone still gathers, and only for sites with something
## to work with: until then, whoever gets that is worth more at their own work (#372).
func _builders_needed(workers: Array, world: RefCounted) -> int:
	var places := 0
	for site: Place in Construction.sites(world, true):
		if Construction.has_material(site, world):
			places += int(Construction.kind(site.building)["workers"])
	return mini(places, int(workers.size() * _max_builder_share))


## The gathering or crafting job with the item that's lowest compared with what the village
## wants of it. "" if there's nothing to do.
func _most_needed(stock: Dictionary, world: RefCounted) -> String:
	var best := ""
	var lowest := INF
	for id: String in _jobs():
		var item := _lowest_item(id, stock, world)
		if not item.is_empty() and _share(item, stock, world) < lowest:
			best = id
			lowest = _share(item, stock, world)
	return best


func _lowest_item(job: String, stock: Dictionary, world: RefCounted) -> String:
	var best := ""
	for item: String in items(job):
		if item not in world.stores.wanted() or _minutes_per_unit(item, job, world) == 0:
			continue
		if best.is_empty() or _share(item, stock, world) < _share(best, stock, world):
			best = item
	for recipe: String in recipes(job):
		var item: String = Crafting.recipe(recipe)["outputs"].keys()[0]
		if item not in world.stores.wanted() or Crafting.shops(recipe, world).is_empty():
			continue
		if item in [Light.OIL, BREAD] and world.farming.is_food_short(world):
			continue  # not now
		if Crafting.batches(recipe, _spare_for_tools(world)) == 0:
			continue
		if best.is_empty() or _share(item, stock, world) < _share(best, stock, world):
			best = item
	return best


## Tools come before the villagers' own buildings, but not before the god's (#372).
static func _spare_for_tools(world: RefCounted) -> Dictionary:
	var spare: Dictionary = world.stores.totals(world).duplicate()
	var his := Construction.missing_everywhere(world, true)
	for item: String in his:
		spare[item] = spare.get(item, 0) - his[item]
	return spare


func _share(item: String, stock: Dictionary, world: RefCounted) -> float:
	var share: float = float(stock.get(item, 0)) / world.stores.target(item, world)
	return (1.0 + share) / 2.0 if item == Light.OIL else share  # nice to have, no more


## Adds what someone with this job can bring in today.
func _count_on(job: String, stock: Dictionary, world: RefCounted) -> void:
	var item := _lowest_item(job, stock, world)
	if item.is_empty():
		return
	for recipe: String in recipes(job):
		var about := Crafting.recipe(recipe)
		if item not in about["outputs"]:
			continue
		var count := mini(
			_work_minutes / int(about["minutes"]), Crafting.batches(recipe, _spare_for_tools(world))
		)
		for input: String in about["inputs"]:
			stock[input] -= count * int(about["inputs"][input])
		stock[item] = stock.get(item, 0) + count * int(about["outputs"][item])
		return
	stock[item] = stock.get(item, 0) + _work_minutes / _minutes_per_unit(item, job, world)


## For someone with this job, at the quickest place that has some. 0 if there's none.
static func _minutes_per_unit(item: String, job: String, world: RefCounted) -> int:
	var fewest := 0
	for place: Place in world.entities_of("place"):
		if not place.has_some() or place.resource["item"] != item:
			continue
		if gathers_at(job, place, world):
			var minutes := int(place.resource["minutes_per_unit"])
			fewest = minutes if fewest == 0 else mini(fewest, minutes)
	return fewest


## Whoever has most of the trait that suits a job gets it. If that's a tie, whoever
## had it yesterday, and then the first in order.
func _match(villagers: Array, needed: Array) -> void:
	var left := villagers.duplicate()
	for job: String in needed:
		var best: Villager = left[0]
		for villager: Villager in left:
			if _suits(villager, job) > _suits(best, job):
				best = villager
		best.job = job
		left.erase(best)


## Traits come in steps of 0.1, so having had the job only decides ties.
func _suits(villager: Villager, job: String) -> float:
	return villager.traits.get(trait_for(job), 0.0) + (0.001 if villager.job == job else 0.0)


static func _jobs() -> Dictionary[String, Dictionary]:
	if _all.is_empty():
		for content in Content.load_all("jobs"):
			_all[content["id"]] = content
	return _all
