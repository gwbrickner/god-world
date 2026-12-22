extends RefCounted
## Low tide treasure (#343, decision 0046). A few times a season the sea goes out so far that it
## uncovers finds on the beach for some hours. Whoever has free time and is near goes to look.
## When it happens is rolled from the world's seed. The numbers are `tide` in the config.

const Ageing := preload("res://ageing.gd")
const Farming := preload("res://farming.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const BEACH := "shell_beach"
const TOOL := "tool"

const MINUTES_PER_HOUR := 60
const MINUTES_PER_DAY := 1440

## A tide comes this much later every day, in minutes, and only counts by daylight.
const LATER_EVERY_DAY := 50
const FIRST_HOUR := 8
const LAST_HOUR := 19

## Nobody goes looking with food for less than this many days.
const HUNGRY_DAYS := 3.0

## What's worth telling, next to anything strange.
const GOOD := ["ore", TOOL]

const MOST_TREASURES := 5

var is_on := true

## What's lying there now: {item, count} or {treasure}, and `who` is on the way to it, or "".
var finds: Array[Dictionary] = []

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["tide"]
	is_on = _rules["on"]


## The minute of the day when today's extra-low tide begins, or -1 without one.
func begins_at(day: int, world: RefCounted) -> int:
	if Ageing.roll("tide", "low %d" % day, world) >= _rules["chance_per_day"]:
		return -1
	var span := (LAST_HOUR - FIRST_HOUR) * MINUTES_PER_HOUR
	return FIRST_HOUR * MINUTES_PER_HOUR + day * LATER_EVERY_DAY % span


func is_low(world: RefCounted) -> bool:
	if not is_on or BEACH not in world.entities:
		return false
	var from := begins_at(world.calendar.days_elapsed(world.tick), world)
	var minute: int = world.calendar.minute_of_day(world.tick)
	return from >= 0 and minute >= from and minute < from + _length()


func _length() -> int:
	return int(_rules["hours"] * MINUTES_PER_HOUR)


## Once a tick: puts the finds there when the water goes, and takes them when it's back.
func step(world: RefCounted) -> void:
	if not is_on or BEACH not in world.entities:
		return
	var day: int = world.calendar.days_elapsed(world.tick)
	if world.calendar.minute_of_day(world.tick) == begins_at(day, world):
		_uncover(day, world)
	elif not finds.is_empty() and not is_low(world):
		finds.clear()


func _uncover(day: int, world: RefCounted) -> void:
	finds.clear()
	var range_of: Array = _rules["finds"]
	var roll := func(about: String) -> float:
		return Ageing.roll("tide", "%s %d" % [about, day], world)
	var count := mini(
		int(range_of[0]) + floori(roll.call("count") * (range_of[1] - range_of[0] + 1)),
		int(range_of[1])
	)
	for i in count:
		var find := {"who": ""}
		if roll.call("strange %d" % i) < _rules["strange_share"]:
			var strange: Array = _rules["strange"]
			find["treasure"] = strange[floori(roll.call("which %d" % i) * strange.size())]
		else:
			find["item"] = _pick(_rules["items"], roll.call("item %d" % i))
			find["count"] = int(_rules["items"][find["item"]][1])
		finds.append(find)


## `items` is item -> [weight, count], and `share` from 0 to 1.
static func _pick(items: Dictionary, share: float) -> String:
	var sum := 0.0
	for item: String in items:
		sum += items[item][0]
	var left := share * sum
	for item: String in items:
		left -= items[item][0]
		if left < 0.0:
			return item
	return items.keys()[-1]


## A minute of free time while the water is out. Returns false if they don't go to the beach.
func spend(villager: Villager, world: RefCounted) -> bool:
	if finds.is_empty() or not is_low(world):
		return false
	var beach: Place = world.entities[BEACH]
	var mine := _find_of(villager)
	if mine.is_empty():
		mine = _choose(villager, beach, world)
		if mine.is_empty():
			return false
		mine["who"] = villager.id
	if villager.place != BEACH:
		if villager.walk_to(BEACH, world):
			return true
		mine["who"] = ""
		return false
	finds.erase(mine)
	_take(villager, mine, world)
	return true


func _find_of(villager: Villager) -> Dictionary:
	for find in finds:
		if find["who"] == villager.id:
			return find
	return {}


## The first one nobody is on the way to, for someone near who can go.
func _choose(villager: Villager, beach: Place, world: RefCounted) -> Dictionary:
	if (
		villager.position.distance_to(beach.position) > _rules["near"]
		or world.ageing.stays_home(villager)
		or world.weather.is_storming()
		or not villager.carrying.is_empty()
		or Farming.days_of_food(world) < HUNGRY_DAYS
	):
		return {}
	for find in finds:
		if find["who"] == "":
			return find
	return {}


## Someone gets a treasure to keep. They only have room for a few, so the oldest one goes.
static func keep(villager: Villager, what: String) -> void:
	villager.treasures.append(what)
	if villager.treasures.size() > MOST_TREASURES:
		villager.treasures.pop_front()


## Goods stay in their hands until their next way to a store. Something strange is theirs.
func _take(villager: Villager, find: Dictionary, world: RefCounted) -> void:
	var name := villager.name.get_slice(" ", 0)
	var what := ""
	if "treasure" in find:
		what = find["treasure"]
		keep(villager, what)
	else:
		world.stores.make(villager, find["item"], find["count"])
		if find["item"] in GOOD:
			what = "an old tool" if find["item"] == TOOL else "a lump of ore"
	if not what.is_empty():
		var line := "%s found %s on the beach at low tide" % [name, what]
		world.happenings.tell("find", line, [villager.id], world, {"where": BEACH})


func save_rows() -> Array:
	return finds.duplicate(true)


func load_rows(rows: Array) -> void:
	finds.clear()
	for row: Dictionary in rows:
		finds.append(row.merged({"count": int(row["count"])}, true) if "count" in row else row)
