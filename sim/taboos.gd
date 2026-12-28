extends RefCounted
## Taboos (#342, decision 0046). When people get hurt at the same place twice within a year, the
## village may start to avoid it, only in the morning or the afternoon if it happened then both
## times. There's always another place with the same things, so nobody goes hungry for it. It
## ends after quiet years, or when some dared and nothing happened. The numbers are `taboos` in
## the config.

const Ageing := preload("res://ageing.gd")
const DepositWorks := preload("res://deposit_works.gd")
const Messages := preload("res://client_messages.gd")
const Place := preload("res://place.gd")
const Tiredness := preload("res://tiredness.gd")
const Villager := preload("res://villager.gd")

const MORNING := "morning"
const AFTERNOON := "afternoon"
const ALL_DAY := ""

const MINUTES_PER_HOUR := 60
const NOON := 720

var is_on := true

## Place id -> {half, last_bad, good}: which half of the day it's for, the day something bad
## last happened there, and how many have dared since.
var taboos: Dictionary = {}

var _bad: Array[Dictionary] = []  # {place, half, day}, oldest first
var _dared: Dictionary = {}  # today: place id -> the ids of who worked there

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["taboos"]
	is_on = _rules["on"]


## Someone got hurt at a place, or on the way there.
func hurt(where: String, world: RefCounted) -> void:
	var place := world.entities.get(where) as Place
	if not is_on or place == null or not place.resource.has("item"):
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	_dared.erase(where)
	if where in taboos:
		taboos[where]["last_bad"] = today
		taboos[where]["good"] = 0
		return
	_bad = _bad.filter(
		func(one: Dictionary) -> bool: return today - one["day"] < _rules["within_days"]
	)
	_bad.append({"place": where, "half": half_of(world), "day": today})
	var here := _bad.filter(func(one: Dictionary) -> bool: return one["place"] == where)
	if here.size() < _rules["times"] or taboos.size() >= _rules["most"]:
		return
	if not _has_other(place, world):
		return
	if Ageing.roll(where, "taboo %d" % world.tick, world) < _rules["chance"]:
		_start(place, here, today, world)


func _start(place: Place, here: Array, today: int, world: RefCounted) -> void:
	var half: String = here[0]["half"]
	if here.any(func(one: Dictionary) -> bool: return one["half"] != half):
		half = ALL_DAY
	taboos[place.id] = {"half": half, "last_bad": today, "good": 0}
	_bad = _bad.filter(func(one: Dictionary) -> bool: return one["place"] != place.id)
	var line := "After what happened there, nobody goes to %s" % _where(place.id, world)
	world.happenings.tell("taboo", line + _when(half) + " any more", [], world, {"where": place.id})


## Whether the same thing is somewhere else, where no taboo keeps them away. What lies about loose
## isn't enough to do without the quarry (#727).
func _has_other(place: Place, world: RefCounted) -> bool:
	var is_deposit := not DepositWorks.node_of(place).is_empty()
	return world.entities_of("place").any(
		func(other: Place) -> bool:
			return (
				other != place
				and other.id not in taboos
				and not (is_deposit and DepositWorks.node_of(other).is_empty())
				and other.resource.get("item") == place.resource["item"]
				and other.resource.get("job", "") == place.resource.get("job", "")
			)
	)


static func half_of(world: RefCounted) -> String:
	return MORNING if world.calendar.minute_of_day(world.tick) < NOON else AFTERNOON


static func _when(half: String) -> String:
	return "" if half == ALL_DAY else " in the %s" % half


static func _where(place_id: String, world: RefCounted) -> String:
	return Messages.place_text(place_id, world)


## Whether people avoid a place at this time.
func is_taboo(place_id: String, world: RefCounted) -> bool:
	return is_on and place_id in taboos and taboos[place_id]["half"] in [ALL_DAY, half_of(world)]


## These places without the ones people avoid now, unless that's all of them.
func keep_away(places: Array, world: RefCounted) -> Array:
	if taboos.is_empty():
		return places
	var others := places.filter(func(place: Place) -> bool: return not is_taboo(place.id, world))
	return places if others.is_empty() else others


## Once a tick.
func step(world: RefCounted) -> void:
	if not is_on or taboos.is_empty():
		return
	if world.tick % MINUTES_PER_HOUR == 0:
		for villager: Villager in world.entities_of("villager"):
			if Tiredness.is_working(villager) and is_taboo(villager.place, world):
				_dared.get_or_add(villager.place, {})[villager.id] = true
	if world.calendar.minute_of_day(world.tick) == 0:
		_end_some(world)


func _end_some(world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	for place_id: String in taboos.keys():
		var one: Dictionary = taboos[place_id]
		one["good"] += _dared.get(place_id, {}).size()
		var went_well: bool = one["good"] >= _rules["ends_after_good"]
		if not went_well and today - one["last_bad"] < _rules["ends_after_days"]:
			continue
		taboos.erase(place_id)
		var line := "People go to %s again" % _where(place_id, world)
		if went_well:
			line += ": some dared, and nothing happened"
		world.happenings.tell("taboo_over", line, [], world, {"where": place_id})
	_dared.clear()


## What it adds to the cost of an order that sends someone there.
func order_cost(target: String, world: RefCounted) -> float:
	return _rules["order_cost"] if is_taboo(target, world) else 0.0


## For the brain, like "nobody goes to the forest in the morning".
func texts(world: RefCounted) -> Array:
	return taboos.keys().map(
		func(place_id: String) -> String:
			return (
				"nobody goes to %s%s, since people got hurt there"
				% [_where(place_id, world), _when(taboos[place_id]["half"])]
			)
	)


func save_state() -> Dictionary:
	return {
		"taboos": taboos.duplicate(true),
		"bad": _bad.duplicate(true),
		"dared": _dared.duplicate(true),
	}


func load_state(saved: Dictionary) -> void:
	taboos.clear()
	for place_id: String in saved.get("taboos", {}):
		var one: Dictionary = saved["taboos"][place_id]
		var whole := {"last_bad": int(one["last_bad"]), "good": int(one["good"])}
		taboos[place_id] = one.merged(whole, true)
	_bad.clear()
	for one: Dictionary in saved.get("bad", []):
		_bad.append(one.merged({"day": int(one["day"])}, true))
	_dared = saved.get("dared", {}).duplicate(true)
