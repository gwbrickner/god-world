extends RefCounted
## Who does what during work hours (decision 0028, point 3). Each morning every adult
## gets a job from content/jobs/, by rule and with no AI: the job whose goods the
## village will be shortest of, over and over until everyone has one. A job the god
## gave someone stays theirs.

const Content := preload("res://content.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const GATHER := "gather"

static var _all: Dictionary[String, Dictionary] = {}

var _stock_targets: Dictionary
var _work_minutes := 0


## `work_minutes` is how long a working day is.
func _init(stock_targets: Dictionary, work_minutes: int) -> void:
	_stock_targets = stock_targets
	_work_minutes = work_minutes


## The job's name, for example "woodcutter".
static func label(id: String) -> String:
	return _jobs()[id]["label"]


static func exists(id: String) -> bool:
	return id in _jobs()


## The items a job brings in. Empty for one that isn't about gathering.
static func items(id: String) -> Array:
	return _jobs()[id].get("items", []) if exists(id) else []


## Once a day: gives each of these villagers their job for today.
func hand_out(workers: Array, world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	if workers.all(func(villager: Villager) -> bool: return villager.job_day == today):
		return
	var stock: Dictionary = world.stores.totals(world).duplicate()
	var free := []
	for villager: Villager in workers:
		villager.job_day = today
		if villager.has_fixed_job:
			_count_on(villager.job, stock, world)
		else:
			free.append(villager)
	var needed := []
	for i in free.size():
		var job := _most_needed(stock, world)
		if not job.is_empty():
			_count_on(job, stock, world)
		needed.append(job)
	_match(free, needed)


## The gathering job with the item that's lowest compared with what the village
## wants of it. "" if there's nothing to gather.
func _most_needed(stock: Dictionary, world: RefCounted) -> String:
	var best := ""
	var lowest := INF
	for id: String in _jobs():
		var item := _lowest_item(id, stock, world)
		if not item.is_empty() and _share(item, stock) < lowest:
			best = id
			lowest = _share(item, stock)
	return best


func _lowest_item(job: String, stock: Dictionary, world: RefCounted) -> String:
	var best := ""
	for item: String in items(job):
		if item not in _stock_targets or _minutes_per_unit(item, world) == 0:
			continue
		if best.is_empty() or _share(item, stock) < _share(best, stock):
			best = item
	return best


func _share(item: String, stock: Dictionary) -> float:
	return float(stock.get(item, 0)) / _stock_targets[item]


## Adds what someone with this job can bring in today.
func _count_on(job: String, stock: Dictionary, world: RefCounted) -> void:
	var item := _lowest_item(job, stock, world)
	if not item.is_empty():
		stock[item] = stock.get(item, 0) + _work_minutes / _minutes_per_unit(item, world)


## At the quickest place that has some. 0 if there's none.
func _minutes_per_unit(item: String, world: RefCounted) -> int:
	var fewest := 0
	for place: Place in world.entities_of("place"):
		if place.has_some() and place.resource["item"] == item:
			var minutes := int(place.resource["minutes_per_unit"])
			fewest = minutes if fewest == 0 else mini(fewest, minutes)
	return fewest


## Whoever had a job yesterday keeps it if it's needed again. The rest go in order.
func _match(villagers: Array, needed: Array) -> void:
	var left := []
	for villager: Villager in villagers:
		if villager.job in needed:
			needed.erase(villager.job)
		else:
			left.append(villager)
	for villager: Villager in left:
		villager.job = needed.pop_front()


static func _jobs() -> Dictionary[String, Dictionary]:
	if _all.is_empty():
		for content in Content.load_all("jobs"):
			_all[content["id"]] = content
	return _all
