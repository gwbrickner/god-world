extends RefCounted
## What the village lives on (#351): the food of the last year by where it came from, and what was
## lost of it. A store is always full after a harvest, so the days of food in it say little about
## how many people the island can feed. A year's food does. So a child, or a boat with newcomers,
## waits until it would feed them too, and fields go up by what's needed.

const Items := preload("res://items.gd")

const DAYS := 40

## What the year has to have more than everyone eats, and for how many more people fields are
## planned ahead, because a field feeds nobody before its first harvest. Placeholders.
const SPARE := 1.1
const AHEAD := 3

## What a field gives in an average year, as a share of a perfect one: some summers are bad.
const AVERAGE_SUMMER := 0.8

const CROPS := "crops"
const WILD := "wild"
const LOST := "lost"

## The last days, oldest first: {crops, wild, lost}, in hunger filled.
var days: Array[Dictionary] = []

var _told_season := -1  # when the village last said that it waits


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
	return floori((_sum(CROPS) + _sum(WILD) - _sum(LOST)) / (_eaten(world) * SPARE))


## Everyone, and the children on the way.
static func _mouths(world: RefCounted) -> int:
	return world.entities_of("villager").size() + world.births.on_the_way.size()


## Whether last year's food wouldn't do for one more, however much is in store right now.
func is_short(world: RefCounted) -> bool:
	return is_known() and feeds(world) <= _mouths(world)


## Whether there's food for so many more. If not, the village says so, once a season.
func has_room_for(more: int, world: RefCounted) -> bool:
	if world.routine == null or not is_known() or feeds(world) >= _mouths(world) + more:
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
	var people: int = _mouths(world) + AHEAD
	var made := _sum(CROPS) + _sum(WILD)
	var lost_share: float = minf(_sum(LOST) / made, 0.5) if made > 0.0 else 0.0
	var wanted := people * _eaten(world) * SPARE / (1.0 - lost_share) - _sum(WILD)
	var crop: float = Items.food(Items.foods()[0])
	var harvest: float = world.farming.usual_harvest() * world.techs.farming_harvest()
	return maxi(ceili(wanted / (harvest * AVERAGE_SUMMER * crop)), 0)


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
