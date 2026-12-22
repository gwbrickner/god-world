extends RefCounted
## Rats come to stores with a lot of food (decision 0046, #319). Every store has a level of them,
## 0 to 1, that moves once a day, and every day they eat a small share of what's there. A drying
## rack nearby keeps them down, cats catch some of them every day, and once they're bad, someone
## who brings in food spends an hour clearing them out. The numbers are `rats` in the config, and
## `on` turns them off.

const Farming := preload("res://farming.gd")
const Items := preload("res://items.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

## A task (see work.gd).
const CLEAR := "clear_rats"

var is_on := true

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["rats"]
	is_on = _rules["on"]


## Once a game day, at midnight.
func step(world: RefCounted) -> void:
	if world.routine == null or world.calendar.minute_of_day(world.tick) != 0:
		return
	for place: Place in world.entities_of("place"):
		if place.is_store and is_on:
			_eat(place, world)
			_come_and_go(place, world)
			place.rats -= place.rats * _caught(place, world)
			place.cat_days = 0 if place.cats == 0 else place.cat_days + 1
		elif place.rats > 0.0:
			place.rats = 0.0
			place.has_many_rats = false


## The more food past `plenty`, the faster they come.
func _come_and_go(store: Place, world: RefCounted) -> void:
	var plenty: float = _rules["plenty"]
	var food := _food_in(store)
	if food > plenty:
		var pull := minf(food / plenty - 1.0, 1.0)
		pull *= world.pets.rat_factor(store)
		store.rats += _rules["up_per_day"] * pull * _held_back(store, world)
	elif food < plenty / 2.0:
		store.rats -= _rules["down_per_day"]
	if not store.has_many_rats and store.rats >= _rules["bad_from"]:
		store.has_many_rats = true
		var name := store.label.to_lower().trim_prefix("the ")
		var more := {"where": store.id, "cause": "nature"}
		world.happenings.tell("rats", "Rats got into the %s" % name, [], world, more)
	elif store.rats < _rules["gone_below"]:
		store.has_many_rats = false
		store.lost_to_rats = 0


## The share of them that the cats catch today. A cat needs some days to know the place. So there
## are always a few rats where there's a lot of food, but never too many.
func _caught(store: Place, world: RefCounted) -> float:
	if store.cats == 0 or not world.pets.is_on:
		return 0.0
	var knows := minf(store.cat_days / float(_rules["cat_learns_days"]), 1.0)
	return minf(store.cats * _rules["cat_catches"] * knows, 1.0)


## What keeps them from coming, as a share.
func _held_back(store: Place, world: RefCounted) -> float:
	var has_rack: bool = world.entities_of("place").any(
		func(place: Place) -> bool:
			return (
				place.spoil_factor < 1.0
				and place.position.distance_to(store.position) <= _rules["rack_within"]
			)
	)
	return _rules["rack_factor"] if has_rack else 1.0


## Whole baskets, and the rest counts the next day. Never while food is short.
func _eat(store: Place, world: RefCounted) -> void:
	if store.rats == 0.0 or Farming.days_of_food(world) < _rules["spare_days"]:
		return
	for item: String in Items.foods():
		var due: float = (
			store.gnawed + store.stock.get(item, 0) * _rules["eat_per_day"] * store.rats
		)
		var gone := clampi(int(due), 0, world.stores.available(store.id, item, world))
		world.stores.use(store, item, gone)
		if store.has_many_rats:  # before that, nobody noticed
			world.mistakes.rats_ate(store, gone, world)
		store.gnawed = minf(due - gone, 1.0)


static func _food_in(store: Place) -> int:
	var count := 0
	for item: String in Items.foods():
		count += store.stock.get(item, 0)
	return count


## Clearing them out, for someone whose work brings food to the stores. {} if there's nothing to
## clear, or someone is at it.
func task_for(villager: Villager, world: RefCounted) -> Dictionary:
	if villager.job != Jobs.farmer() and not Jobs.brings_food(villager.job):
		return {}
	var bad: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return place.has_many_rats and not _is_taken(place, world)
	)
	var store: Place = Place.nearest(bad, villager, world)
	return {} if store == null else {"id": CLEAR, "target": store.id, "minutes": 0}


static func _is_taken(store: Place, world: RefCounted) -> bool:
	return world.entities_of("villager").any(
		func(other: Villager) -> bool:
			return other.task.get("id") == CLEAR and other.task["target"] == store.id
	)


## One tick of it, for someone who isn't on the way. Returns false once it's done, or the day is.
func step_work(villager: Villager, task: Dictionary, is_time_up: bool, world: RefCounted) -> bool:
	var store: Place = world.entities[task["target"]]
	if is_time_up or not store.has_many_rats:
		return false
	if villager.place != store.id:
		return villager.walk_to(store.id, world)
	task["minutes"] = int(task["minutes"]) + 1
	if task["minutes"] < int(_rules["clear_minutes"]):
		return true
	store.rats -= _rules["clear_by"]
	store.has_many_rats = store.rats >= _rules["bad_from"]
	return false


static func are_bad(world: RefCounted) -> bool:
	return world.entities_of("place").any(func(place: Place) -> bool: return place.has_many_rats)
