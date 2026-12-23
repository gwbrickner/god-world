extends RefCounted
## Newcomers by boat (#356, decision 0051). A village that's cut off runs out of people who could
## marry. So now and then, and more often when that happens, a boat brings one or two strangers.
## They come to stay: they get a bed, and the trade the village is shortest of. The numbers are
## `newcomers` in the config.

const Ageing := preload("res://ageing.gd")
const Families := preload("res://families.gd")
const Farming := preload("res://farming.gd")
const Households := preload("res://households.gd")
const Jobs := preload("res://jobs.gd")
const Light := preload("res://light.gd")
const Looks := preload("res://looks.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const BEACH := "shell_beach"
const WELL := "well"

const DAYS_PER_SEASON := 10
const LANDING := 10 * 60

## Whose chances to marry count.
const FROM_AGE := 10.0
const TO_AGE := 40.0

## Newcomers haven't had a good night's sleep or a proper meal for days.
const NEEDS_ON_LANDING := 60.0

var is_on := true
var came := 0  # how many boats so far
var last_day := -99
var due_day := -1  # this season's boat, or -1

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["newcomers"]
	is_on = _rules["on"]


func step(world: RefCounted) -> void:
	if not is_on or world.routine == null:
		return
	var minute: int = world.calendar.minute_of_day(world.tick)
	var today: int = world.calendar.days_elapsed(world.tick)
	if minute == 0 and today % DAYS_PER_SEASON == 0:
		due_day = _roll_a_day(today, world)
	elif minute == LANDING and today == due_day:
		due_day = -1
		_land(today, world)


## The day of this season on which a boat comes, or -1.
func _roll_a_day(today: int, world: RefCounted) -> int:
	if Ageing.roll("boat", "season %d" % today, world) >= chance(world):
		return -1
	var after := floori(Ageing.roll("boat", "day %d" % today, world) * DAYS_PER_SEASON)
	return today + after


## This season's, 0 to 1.
func chance(world: RefCounted) -> float:
	return _rules["base_chance"] + _rules["need_factor"] * need(world)


## The share of single people who have nobody they could marry one day. And all of it when no
## couple can have children anymore: such a village dies out, also when nobody in it is single.
func need(world: RefCounted) -> float:
	var has_couple: bool = Households.couples(world).any(
		func(couple: Array) -> bool: return world.births.are_young_enough(couple[0], couple[1])
	)
	if not has_couple:
		return 1.0
	var singles := _singles(world)
	if singles.is_empty():
		return 0.0
	return _alone(singles, world).size() / float(singles.size())


func _singles(world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool:
			return (
				villager.age >= FROM_AGE
				and villager.age <= TO_AGE
				and world.relationships.stage_of(villager.id).is_empty()
			)
	)


func _alone(singles: Array, world: RefCounted) -> Array:
	return singles.filter(
		func(villager: Villager) -> bool:
			return not _could_meet(world).any(
				func(other: Villager) -> bool:
					return (
						other != villager
						and other.age >= FROM_AGE
						and world.courting.could_marry(villager, other, world)
					)
			)
	)


## Everyone someone from here could ever meet. One day, that's more than one village.
static func _could_meet(world: RefCounted) -> Array:
	return world.entities_of("villager")


## Whether a boat could stay now, for this many people.
func _is_welcome(count: int, today: int, world: RefCounted) -> bool:
	var people: int = world.entities_of("villager").size()
	return (
		today - last_day >= _rules["min_days"]
		and people + count <= world.births.most_villagers()
		and Farming.days_of_food(world) >= _rules["min_food_days"]
		and _beds(world).size() >= count
		and BEACH in world.entities
		and world.food_year.has_room_for(count, world)
	)


## The ids of houses with a free bed, one entry for each bed, the emptiest first.
static func _beds(world: RefCounted) -> Array:
	var free := []
	for house: Place in world.entities_of("place"):
		if "sleep" in house.provides and house.is_built():
			for i in maxi(world.births.free_beds(house, world), 0):
				free.append([-world.births.free_beds(house, world) + i, house.id])
	free.sort()
	return free.map(func(row: Array) -> String: return row[1])


func _land(today: int, world: RefCounted) -> void:
	var count := 1 + floori(Ageing.roll("boat", "people %d" % today, world) * _rules["most"])
	count = int(_rules["most"]) if need(world) == 1.0 else mini(count, int(_rules["most"]))
	var alone := _alone(_singles(world), world)
	while count > 0 and not _is_welcome(count, today, world):
		count -= 1
	if count == 0:
		return
	last_day = today
	came += 1
	var arrived := []
	for i in count:
		arrived.append(_welcome(i, today, alone.pop_front(), world))
	var names := arrived.map(func(villager: Villager) -> String: return villager.name)
	var ids := arrived.map(func(villager: Villager) -> String: return villager.id)
	var line := "A boat brought %s, who came to stay" % " and ".join(names)
	world.happenings.tell("arrival", line, ids, world, {"where": WELL, "near": _onlookers(world)})


## With `for_whom`, someone who has nobody to marry, they're of an age that fits.
func _welcome(number: int, today: int, for_whom: Villager, world: RefCounted) -> Villager:
	var about := "newcomer %d %d" % [number, today]
	var first: String = world.births.unused_name(about, world)
	var id := first.to_lower()
	var suffix := 1
	while id in world.entities or not world.deaths.find(id).is_empty():
		suffix += 1
		id = "%s_%d" % [first.to_lower(), suffix]
	var newcomer: Villager = world.spawn("villager", id)
	var surname := _surname(about, world)
	newcomer.name = "%s %s" % [first, surname]
	newcomer.family = surname.to_lower()
	Families.number_all(world)
	Looks.give(newcomer, world)
	var ages: Array = _rules["ages"].duplicate()
	if for_whom != null:
		var gap: float = world.courting.most_years_apart()
		ages[0] = clampf(ceilf(for_whom.age - gap), ages[0], ages[1])
		ages[1] = clampf(floorf(for_whom.age + gap), ages[0], ages[1])
	newcomer.age = float(floori(lerpf(ages[0], ages[1], Ageing.roll(id, "age", world))))
	world.ageing.set_birth_tick(newcomer, world)
	for trait_id: String in _trait_ids(world):
		var share := Ageing.roll(id, trait_id, world)
		newcomer.traits[trait_id] = ("%.2f" % lerpf(0.15, 0.95, share)).to_float()
	for need_id: String in _need_ids(world):
		newcomer.set_need(need_id, NEEDS_ON_LANDING)
	newcomer.house = _beds(world)[0]
	newcomer.trade = _shortest_trade(world)
	newcomer.position = world.free_spot_at(BEACH, Vector2.ZERO, newcomer)
	newcomer.place = BEACH
	newcomer.goals = [{"id": "go_to", "target": WELL, "is_reached": false}]
	return newcomer


## One that nobody here has or had, as long as there are any.
func _surname(about: String, world: RefCounted) -> String:
	var known := {}
	for villager: Villager in world.entities_of("villager"):
		known[villager.family] = true
	for one: Dictionary in world.deaths.dead:
		known[one["family"]] = true
	var all: Array = _rules["surnames"]
	var free := all.filter(func(name: String) -> bool: return name.to_lower() not in known)
	var pick := Ageing.roll("boat", "surname %s" % about, world)
	return (all if free.is_empty() else free)[floori(
		pick * (all if free.is_empty() else free).size()
	)]


static func _trait_ids(world: RefCounted) -> Array:
	for villager: Villager in world.entities_of("villager"):
		if not villager.traits.is_empty():
			return villager.traits.keys()
	return ["brave", "curious", "driven", "kind"]


static func _need_ids(world: RefCounted) -> Array:
	for villager: Villager in world.entities_of("villager"):
		if not villager.needs.is_empty():
			return villager.needs.keys()
	return []


static func _shortest_trade(world: RefCounted) -> String:
	var best := ""
	var most := -1.0
	for trade: String in Jobs.all():
		if Jobs.kind_of(trade) == Jobs.THINK:
			continue
		var has := 0
		for villager: Villager in world.entities_of("villager"):
			has += int(villager.trade == trade)
		var short: float = world.routine.work.shortage(trade, world) / (1 + has)
		if short > most:
			best = trade
			most = short
	return best


## People with nothing to do come to the well to look.
func _onlookers(world: RefCounted) -> Array:
	var found := []
	for villager: Villager in world.entities_of("villager"):
		if found.size() >= _rules["looked_at_by"]:
			break
		if villager.activity not in ["idle", "wander"] or world.ageing.stays_home(villager):
			continue
		if villager.place == BEACH and villager.trade == "" or villager.goals.size() > 0:
			continue
		villager.goals.push_front({"id": "go_to", "target": WELL, "is_reached": false})
		found.append(villager)
	return found


func save_state() -> Dictionary:
	return {"came": came, "last_day": last_day, "due_day": due_day}


func load_state(saved: Dictionary) -> void:
	came = int(saved.get("came", 0))
	last_day = int(saved.get("last_day", -99))
	due_day = int(saved.get("due_day", -1))
