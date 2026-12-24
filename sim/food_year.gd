extends RefCounted
## What the village lives on (#351): the food of the last year by where it came from, and what was
## lost of it. A store is always full after a harvest, so the days of food in it say little about
## how many people the island can feed. A year's food does. So a child, or a boat with newcomers,
## waits until it would feed them too, and fields go up by what's needed. The numbers are
## `food_year` in the config.

const Items := preload("res://items.gd")

const DAYS := 40

const CROPS := "crops"
const WILD := "wild"
const LOST := "lost"

## The last days, oldest first: {crops, wild, lost}, in hunger filled.
var days: Array[Dictionary] = []

var _told_season := -1  # when the village last said that it waits
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["food_year"]


## Once a day, at midnight: takes over what the stores counted since the last one.
func step(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	days.append(world.stores.food_today.duplicate())
	world.stores.food_today = today_from({})
	if days.size() > DAYS:
		days.pop_front()


## Before the first year is over there's nothing to go by.
func is_known() -> bool:
	return days.size() >= DAYS


func _sum(what: String) -> float:
	var sum := 0.0
	for day in days:
		sum += day[what]
	return sum


## What one villager eats in a year.
static func _eaten(world: RefCounted) -> float:
	return world.routine.hunger_a_day() * DAYS


## How many people last year's food would have fed.
func feeds(world: RefCounted) -> int:
	return floori((_sum(CROPS) + _sum(WILD) - _sum(LOST)) / (_eaten(world) * _rules["spare"]))


## Everyone, and the children on the way.
static func _mouths(world: RefCounted) -> int:
	return world.entities_of("villager").size() + world.births.on_the_way.size()


## Whether last year's food wouldn't do for one more, and there isn't enough in store to make up for
## it.
func is_short(world: RefCounted) -> bool:
	return is_known() and feeds(world) <= _mouths(world) and not has_plenty(world)


## More in store than they eat in a year. Then nobody waits with anything because of food.
func has_plenty(world: RefCounted) -> bool:
	return world.farming.days_of_food(world) >= _rules["enough_days"]


## Whether there's food for so many more. If not, the village says so, once a season.
func has_room_for(more: int, world: RefCounted) -> bool:
	if world.routine == null or not is_known() or feeds(world) >= _mouths(world) + more:
		return true
	if has_plenty(world):
		return true
	var season: int = world.calendar.days_elapsed(world.tick) / (DAYS / 4)
	if season != _told_season:
		_told_season = season
		var line := "They wait with more people until there's food for them"
		world.happenings.tell("waiting", line, [], world)
	return false


## How many fields the village needs: for what the wild doesn't give, after losses, in an average
## summer, and for a few more people.
func fields_needed(world: RefCounted) -> int:
	var people: int = _mouths(world) + int(_rules["ahead"])
	var made := _sum(CROPS) + _sum(WILD)
	var lost_share: float = minf(_sum(LOST) / made, 0.5) if made > 0.0 else 0.0
	var wanted: float = people * _eaten(world) * _rules["spare"] / (1.0 - lost_share) - _sum(WILD)
	var crop: float = Items.food(Items.BASKET)
	var harvest: float = world.farming.usual_harvest() * world.farming.harvest_share(world)
	return maxi(ceili(wanted / (harvest * _rules["average_summer"] * crop)), 0)


## How many fields they plant this spring: about as many as they need, every year. With full
## stores it's half of them, and never none. A spring without planting brings a year without a
## harvest, and after it one in which they plant everything at once.
func fields_to_plant(world: RefCounted) -> int:
	if not is_known():
		return world.farming.fields(world).size()
	var needed := maxi(fields_needed(world), 1)
	return ceili(needed / 2.0) if has_plenty(world) else needed


func save_state(world: RefCounted) -> Dictionary:
	return {"days": days.duplicate(true), "today": world.stores.food_today, "told": _told_season}


## What the stores had counted when it was saved.
static func today_from(saved: Dictionary) -> Dictionary:
	return _whole(saved.get("today", {CROPS: 0, WILD: 0, LOST: 0}))


static func _whole(day: Dictionary) -> Dictionary:
	return {CROPS: int(day[CROPS]), WILD: int(day[WILD]), LOST: int(day[LOST])}


func load_state(saved: Dictionary) -> void:
	days.clear()
	for day: Dictionary in saved.get("days", []):
		days.append(_whole(day))
	_told_season = int(saved.get("told", -1))
