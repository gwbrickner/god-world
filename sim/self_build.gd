extends RefCounted
## Villagers put up the buildings they need themselves (decision 0043), by the rules in
## village_needs.gd and without a thought. Every morning they start at most one,
## and after a shipwreck two, the first of them right when the world begins. What they
## can't build themselves they ask their god for, see requests.gd. The numbers are
## `self_build` in the config.

const Animals := preload("res://animals.gd")
const Construction := preload("res://construction.gd")
const Families := preload("res://families.gd")
const Jobs := preload("res://jobs.gd")
const Messages := preload("res://client_messages.gd")
const Mistakes := preload("res://mistakes.gd")
const Place := preload("res://place.gd")
const Shelter := preload("res://shelter.gd")
const VillageNeeds := preload("res://village_needs.gd")
const Villager := preload("res://villager.gd")
const Water := preload("res://water.gd")

## The god's orders about it.
const CANCEL := "cancel_building"
const STOP := "stop_self_building"
const ALLOW := "allow_self_building"

## The part of a working day that goes into gathering, and not into walking and eating. A
## placeholder.
const SHARE_AT_IT := 0.6

## How many days a building of the god's may wait for material before they start something else.
## A placeholder too.
const PATIENCE := 2

## What also lies about loose, but never much of it, and clay only after rain (#727).
const LOOSE := ["stone", "clay", "ore"]
const MINUTES_PER_DAY := 1440
const MINUTES_PER_HOUR := 60

const HOME := "house"
const WELL := "well"
const STORE := "food_store"

## In metres from the well: there and closer no field goes.
const FIELDS_AWAY := 20.0

## Whether they do. The god can change it, and it's saved with the world.
var is_on := true

## Building -> the tick until which they don't start one, because the god canceled one (#302).
var stopped: Dictionary = {}

## Buildings that the god said yes to (#706): they put these up next, without asking him again.
var wanted: Array[String] = []

## So many metres around the middle of the village nothing new gets built and nobody is buried, so
## that there's room for weddings, festivals and evenings (#470). What stands there stays.
var square := 0.0

var _max_projects := 0
var _stop_minutes := 0
var _max_cost := 0.0


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	is_on = config["self_build"]["on"]
	_max_projects = int(config["self_build"]["max_projects"])
	_max_cost = config["self_build"]["max_cost"]
	square = config["self_build"].get("square", 0.0)
	_stop_minutes = int(config["self_build"]["cancel_days"]) * MINUTES_PER_DAY


func step(world: RefCounted) -> void:
	if world.routine == null:
		return
	if world.calendar.minute_of_day(world.tick) % MINUTES_PER_HOUR == 0:
		_start_wanted(world)
	var has_no_home := Shelter.of(world) != null
	var is_morning: bool = world.calendar.minute_of_day(world.tick) == world.calendar.MORNING_MINUTE
	var is_beginning: bool = has_no_home and world.tick == 1  # the first morning is over by then
	if is_morning or is_beginning:
		_start_one(world)
		if has_no_home:  # they don't wait until tomorrow, and on the first day a home is next
			_start_one(world, HOME if is_beginning else "")


## What he said yes to is made now. If it's a building that they don't have, they put one up.
func want(building: String, world: RefCounted) -> void:
	if building in Construction.known(world) and building not in wanted:
		if not _is_there(building, world):
			wanted.append(building)


## Whether they have one, also one that was always there: the first houses and the food store have
## no `building`.
static func has_one(building: String, world: RefCounted) -> bool:
	var becomes: Dictionary = Construction.kind(building)["place"]
	return world.entities_of("place").any(
		func(place: Place) -> bool:
			if not place.building.is_empty():
				return place.building == building
			var is_home: bool = "sleep" in becomes["provides"] and "sleep" in place.provides
			return is_home or becomes.get("stores", false) and place.is_store
	)


static func _is_there(building: String, world: RefCounted) -> bool:
	return world.entities_of("place").any(
		func(place: Place) -> bool: return place.building == building
	)


## The next of those, as soon as there's what it takes and they aren't busy with others.
func _start_wanted(world: RefCounted) -> void:
	for building: String in wanted.duplicate():
		if _is_there(building, world):
			wanted.erase(building)
	if wanted.is_empty() or world.is_bedtime():
		return
	var own := Construction.sites(world).filter(
		func(site: Place) -> bool: return site.project.get("self_started", false)
	)
	if own.size() >= _max_projects:
		return
	for building: String in wanted.duplicate():
		# His yes counts more than an earlier order not to build on their own.
		if _is_possible(building, world) and _can_afford(building, world):
			if _start(building, world.entities.get(STORE), world):
				wanted.erase(building)
				return


## The god canceled a building like this. They don't start another for a season, but may ask
## for one.
func stop(building: String, world: RefCounted) -> void:
	stopped[building] = world.tick + _stop_minutes


## Whether a building is for them to put up, and not to ask for: they know how, it doesn't
## cost too much, there's a way to get what it takes, and the god didn't just cancel one.
func is_theirs(building: String, world: RefCounted) -> bool:
	if not is_on or world.tick < stopped.get(building, 0):
		return false
	return _is_possible(building, world)


## They know how, it doesn't cost too much, and there's a way to get what it takes.
func _is_possible(building: String, world: RefCounted) -> bool:
	if not Construction.problem_with(building, null, world).is_empty():
		return false
	var cost: Dictionary = Construction.kind(building)["cost"]
	var sum := 0
	for item: String in cost:
		sum += int(cost[item])
		if not _can_get(item, int(cost[item]), world):
			return false
	return sum <= _max_cost


static func _can_get(item: String, count: int, world: RefCounted) -> bool:
	var there: int = world.stores.totals(world).get(item, 0)
	var can_count_on_it := false
	for place: Place in world.entities_of("place"):
		if place.resource.get("item") != item:
			continue
		if _is_loose(place):
			there += int(place.left)
		elif _comes_back(place):
			can_count_on_it = true
	return can_count_on_it or there >= count


## Whether a building of the god's still keeps them from starting their own: while there's
## something to do or fetch there, and for PATIENCE days after that (#372). Without an end to it,
## one that can never be finished would stop the village for good. Looked at every morning.
static func _goes_on(site: Place, world: RefCounted) -> bool:
	if Construction.has_material(site, world):
		site.project.erase("waits_since")
		return true
	var since: int = site.project.get_or_add("waits_since", world.tick)
	return world.tick - since < PATIENCE * MINUTES_PER_DAY


## Whether the stores have what it takes, or will within about a day, and enough is left for
## tools (#372). What other sites still need isn't there for this one.
func _can_afford(building: String, world: RefCounted) -> bool:
	var stock: Dictionary = world.stores.totals(world)
	var promised := Construction.missing_everywhere(world)
	var cost: Dictionary = Construction.kind(building)["cost"]
	return cost.keys().all(
		func(item: String) -> bool:
			var there: int = (
				stock.get(item, 0) - promised.get(item, 0) - Construction.KEPT.get(item, 0)
			)
			return there + _in_a_day(item, world) >= int(cost[item])
	)


## About what one villager gathers of it in a working day, with the walking.
static func _in_a_day(item: String, world: RefCounted) -> int:
	var fastest := INF
	for place: Place in world.entities_of("place"):
		if place.resource.get("item") == item and place.has_some():
			fastest = minf(fastest, place.resource["minutes_per_unit"])
	return int(world.routine.work.day_minutes() * SHARE_AT_IT / fastest)


static func _is_loose(place: Place) -> bool:
	return not place.wild.is_empty() and place.resource.get("item") in LOOSE


static func _comes_back(place: Place) -> bool:
	var grows_back: bool = place.resource.get("regrow_per_day", 0.0) > 0.0
	return place.has_some() or grows_back or not place.wild.is_empty()


## For the first need that a building of theirs answers. With `before_others`, one for that
## building comes first.
func _start_one(world: RefCounted, before_others := "") -> void:
	var going_up := Construction.sites(world)
	var his := going_up.filter(Construction.is_from_god)
	if his.any(_goes_on.bind(world)):
		return  # his comes first
	var for_him := Construction.missing_everywhere(world, true)
	var own := going_up.filter(
		func(site: Place) -> bool: return site.project.get("self_started", false)
	)
	if own.size() >= _max_projects:
		return
	for extra: Array in [
		[Mistakes.MONUMENT, world.mistakes.wants_monument(world), world.entities.get(WELL)],
		[Animals.PEN, world.animals.wants_pen(world), world.entities.get(STORE)],
		[Water.WATERHOLE, world.water.wants_waterhole(world), world.entities.get(WELL)],
		[Water.DUG_WELL, world.water.wants_well(world), world.water.where_next(world)],
	]:
		if extra[1] and is_theirs(extra[0], world) and _can_afford(extra[0], world):
			if _start(extra[0], extra[2] as Place, world):
				return
	var coming := going_up.map(func(site: Place) -> String: return site.building)
	var needs := VillageNeeds.find(Construction.known(world), world)
	var is_first := func(need: Dictionary) -> bool: return need["building"] == before_others
	for need: Dictionary in needs.filter(is_first) + needs:
		if need["building"] in coming or not is_theirs(need["building"], world):
			continue
		# For that one they gather while it goes up.
		if need["building"] != before_others and not _can_afford(need["building"], world):
			continue
		var cost: Dictionary = Construction.kind(need["building"])["cost"]
		if cost.keys().any(func(item: String) -> bool: return item in for_him):
			continue
		if _start(need["building"], need["near"], world):
			return


## Near what it's for, or else around the middle, or else near any other place with room.
func _start(building: String, near: Place, world: RefCounted) -> bool:
	var is_field: bool = "grows" in Construction.kind(building)["place"]
	var spot := Vector2.INF
	if is_field:
		spot = _beside_the_fields(building, world)
	if spot == Vector2.INF:
		spot = Construction.find_site(building, near, world)
	if spot == Vector2.INF:
		for other: Place in [null] + world.entities_of("place"):
			near = other
			spot = Construction.find_site(building, near, world)
			if spot != Vector2.INF:
				break
	if spot == Vector2.INF:
		return false
	var site := Construction.begin(building, spot, world)
	site.project["self_started"] = true
	world.routine.work.hand_out_again(world)
	var where := "" if near == null or is_field else " by %s" % Messages.place_text(near.id, world)
	var what: String = Construction.kind(building)["label"]
	var line := "%s started a %s%s" % [_who(world), what, where]
	world.happenings.tell("started", line, [], world, {"where": site.id})
	print("world: %s" % line)
	return true


## Fields lie together at the edge of the village, so that the middle stays free for homes and
## workshops (#729): beside another field, or for the first one out there.
static func _beside_the_fields(building: String, world: RefCounted) -> Vector2:
	var fields: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return place.building == building
	)
	var middle := world.entities.get(WELL) as Place
	for near: Place in fields + [middle]:
		var spot := Construction.find_site(building, near, world, FIELDS_AWAY)
		if spot != Vector2.INF:
			return spot
	return Vector2.INF


## The family of whoever likes building most, for example "The Fenns".
static func _who(world: RefCounted) -> String:
	var best := keenest_builder(world)
	if best == null:
		return "The village"
	var family := best.name.get_slice(" ", 1) if " " in best.name else ""
	return best.name if family.is_empty() else "The %s" % Families.plural(family)


static func keenest_builder(world: RefCounted) -> Villager:
	var best: Villager = null
	for villager: Villager in world.entities_of("villager"):
		if not world.routine.work.is_worker(villager):
			continue
		if best == null or _likes_it(villager) > _likes_it(best):
			best = villager
	return best


static func _likes_it(villager: Villager) -> float:
	return villager.traits.get(Jobs.trait_for(Jobs.builder()), 0.0)
