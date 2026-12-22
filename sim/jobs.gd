extends RefCounted
## Who does what during work hours (decision 0028, point 3). Each morning every adult
## gets a job from content/jobs/, by rule and with no AI: the job whose goods the
## village will be shortest of, over and over until everyone has one. A job the god
## gave someone stays theirs.

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Crafting := preload("res://crafting.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const GATHER := "gather"
const BUILD := "build"
const FARM := "farm"
const THINK := "think"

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


## Every job there is, as targets on a menu.
static func choices() -> Array:
	return _jobs().keys().map(func(id: String) -> Dictionary: return {"id": id, "label": label(id)})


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
	var builders := _builders_needed(workers, world)
	var farmers := mini(world.farming.farmers_needed(world), workers.size() / 2)
	var scholars: int = world.entities_of("villager").size() / _villagers_per_scholar
	var free := []
	for villager: Villager in workers:
		if villager.has_fixed_job or villager.job_day == today:
			_count_on(villager.job, stock, world)
			builders -= int(villager.job == builder())
			farmers -= int(villager.job == farmer())
			scholars -= int(villager.job == scholar())
		else:
			free.append(villager)
		villager.job_day = today
	# First of all, so that the most curious one becomes the scholar.
	var needed := []
	needed.resize(clampi(scholars, 0, free.size()))
	needed.fill(scholar())
	var fixed := needed.size()
	for i in free.size() - fixed:
		var job := builder()
		if i >= maxi(builders, 0):
			job = farmer() if i < maxi(builders, 0) + farmers else _most_needed(stock, world)
		if not job.is_empty():
			_count_on(job, stock, world)
		needed.append(job)
	_match(free, needed)


## At most a part of the workers, so that someone still gathers, and only for sites with something
## to work with: until then, whoever gets that is worth more at their own work (#372).
func _builders_needed(workers: Array, world: RefCounted) -> int:
	var places := 0
	for site: Place in Construction.sites(world):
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
		if item not in world.stores.wanted() or _minutes_per_unit(item, world) == 0:
			continue
		if best.is_empty() or _share(item, stock, world) < _share(best, stock, world):
			best = item
	for recipe: String in recipes(job):
		var item: String = Crafting.recipe(recipe)["outputs"].keys()[0]
		if item not in world.stores.wanted() or Crafting.shops(recipe, world).is_empty():
			continue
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
	return float(stock.get(item, 0)) / world.stores.target(item, world)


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
	stock[item] = stock.get(item, 0) + _work_minutes / _minutes_per_unit(item, world)


## At the quickest place that has some. 0 if there's none.
func _minutes_per_unit(item: String, world: RefCounted) -> int:
	var fewest := 0
	for place: Place in world.entities_of("place"):
		if place.has_some() and place.resource["item"] == item:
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
