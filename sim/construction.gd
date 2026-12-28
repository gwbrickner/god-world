extends RefCounted
## Putting up the buildings from content/buildings/ (decisions 0028 and 0031). A site
## is a place with a `project` that isn't finished yet: `delivered` (item id -> count)
## and `minutes`, how much of the work is done. Nobody walks through it from the start.
##
## Builders fetch what's missing from the stores and work with what is there: with
## half of the wood, half of the building goes up.

const Clearing := preload("res://clearing.gd")
const Content := preload("res://content.gd")
const DepositWorks := preload("res://deposit_works.gd")
const Items := preload("res://items.gd")
const Levelling := preload("res://levelling.gd")
const Place := preload("res://place.gd")
const Starts := preload("res://starts.gd")
const Villager := preload("res://villager.gd")

const BUILD := "build"

## What the villagers' own buildings leave for making tools: two batches. A placeholder.
const KEPT := {"wood": 4, "stone": 2}

## Between a new building and anything else, in meters. That's room to walk all around
## it, so it can never close anything off.
const GAP := 2.0

## How far from the edge of a place still counts as near it, in meters.
const NEAR := 24.0

const SEARCH_STEP := 2.0
const SEARCH_DIRECTIONS := 16

## The village's middle, with its square.
const MIDDLE := "well"
const ROUNDING := 0.01

const MINUTES_PER_HOUR := 60.0

## A field may go this much further off for higher ground, in metres (#381).
const HIGHER_WITHIN := 8.0

static var _all: Dictionary[String, Dictionary] = {}


## What's in content/ about one kind of building.
static func kind(id: String) -> Dictionary:
	return _kinds()[id]


## Every building in content/buildings.
static func all_kinds() -> Array:
	return _kinds().values()


## The ids of everything they know how to build: what needs no tech, or only known ones.
static func known(world: RefCounted) -> Array:
	return _kinds().keys().filter(func(id: String) -> bool: return _knows(id, world))


## The build order as it is on a menu: what can be built, and near what.
static func menu_entry(order: Dictionary, world: RefCounted) -> Dictionary:
	var targets := []
	for id: String in known(world):
		targets.append({"id": id, "label": kind(id)["label"], "detail": detail(id, world)})
	var near := []
	for place: Place in world.entities_of("place"):
		if place.is_built():
			near.append({"id": place.id, "label": place.label})
	return {"id": order["id"], "hint": order["hint"], "targets": targets, "near": near}


## For example "2 builders, 30 wood, 10 stone, about 1 work day". That's the
## hours that villagers work in a day.
static func detail(id: String, world: RefCounted) -> String:
	var building := kind(id)
	var workers: int = building["workers"]
	var parts := ["%d builder%s" % [workers, "" if workers == 1 else "s"]]
	for item: String in building["cost"]:
		parts.append("%d %s" % [building["cost"][item], item])
	var hours := float(building["build_hours"]) / workers
	var day: float = world.routine.work.day_minutes() / MINUTES_PER_HOUR
	var count := maxi(roundi(hours if hours < day else hours / day), 1)
	var unit := "hour" if hours < day else "day"
	parts.append("about %d work %s%s" % [count, unit, "" if count == 1 else "s"])
	return ", ".join(parts)


## Some buildings are only for the beginning, and only once: a waterhole for people from a wreck.
static func _knows(id: String, world: RefCounted) -> bool:
	if kind(id).get("only_rebuilt", false):
		return false  # a home becomes one, see rebuilding.gd
	if "on_node" in kind(id) and DepositWorks.free_deposit(id, Vector2.ZERO, world) == null:
		return false  # every deposit of its kind has one (#727)
	if id not in Starts.once_only():
		return world.techs.knows_all(kind(id)["requires_tech"])
	return (
		id in Starts.once(world.start)
		and not world.entities_of("place").any(
			func(place: Place) -> bool: return place.building == id
		)
	)


## Why nothing like this can be built, or "". `near` is a place's id or null.
static func problem_with(id: Variant, near: Variant, world: RefCounted) -> String:
	if id == null or id not in _kinds() or not _knows(id, world):
		return "nobody knows how to build that"
	if near == null:
		return ""
	var place := world.entities.get(near) as Place
	return "" if place != null and place.is_built() else "there's no such place to build near"


## Where one fits, as close as possible to a place, or to the middle of the island if
## `near` is null, and outside the village's square. Vector2.INF if there's no room. With `away`
## it's at least so many metres from the middle of the village.
static func find_site(id: String, near: Place, world: RefCounted, away := 0.0) -> Vector2:
	var radius := _radius(kind(id))
	var center := Vector2.ZERO if near == null else near.position
	if "on_node" in kind(id):
		var deposit := DepositWorks.free_deposit(id, center, world)
		return Vector2.INF if deposit == null else deposit.position
	var closest := 0.0 if near == null else near.radius + radius + GAP
	# Starts on the side of the middle of the island.
	var towards := (-center).angle()
	if center == _middle(world):  # the square stays free
		closest = maxf(closest, maxf(world.self_build.square, away) + radius)
	var distance := closest
	var is_field: bool = "grows" in kind(id)["place"]
	var low := Vector2.INF  # the closest spot for a field, if a flood could reach it
	var farthest := closest + NEAR
	while distance <= farthest:
		for i in SEARCH_DIRECTIONS:
			var turn := TAU * i / SEARCH_DIRECTIONS
			var site := center + Vector2.from_angle(towards + turn) * distance
			if site.distance_to(_middle(world)) < away + radius - ROUNDING:
				continue
			if _fits(site, radius, world) and not world.deaths.has_grave(site, radius + 1.0):
				if not is_field or world.ground.is_high(site):
					return site
				if low == Vector2.INF:
					low = site
					farthest = minf(farthest, distance + HIGHER_WITHIN)
		distance += SEARCH_STEP
	return low


## Marks out the site. Whoever is in the way steps aside, or walks around it.
static func begin(id: String, site: Vector2, world: RefCounted) -> Place:
	var number := 1
	while "%s_%d" % [id, number] in world.entities:
		number += 1
	var building := kind(id)
	var room := _radius(building)
	if "on_node" in building:  # people go on digging at the edge of the deposit under it
		room = DepositWorks.free_deposit(id, site, world).radius
	var place: Place = world.spawn("place", "%s_%d" % [id, number])
	(
		place
		. setup(
			{
				"label": building["label"] + ("" if number == 1 else " %d" % number),
				"x": site.x,
				"z": site.y,
				"radius": room,
				"provides": [],
				"building": id,
				"era": world.eras.current,
				"w": building["footprint"]["w"],
				"d": building["footprint"]["d"],
				"project": {"delivered": {}, "minutes": 0.0},
			}
		)
	)
	_clear_the_plot(place, world)
	if "on_node" not in building:
		Levelling.level(place, world)
	world.terraform.keep_flat(site, place.radius)
	for villager: Villager in world.entities_of("villager"):
		villager.make_way(world)
	return place


## Whatever grows there goes. Its wood is for the site, and the rest for the stores.
static func _clear_the_plot(site: Place, world: RefCounted) -> void:
	var had: Dictionary = world.wilds.clear(site.position, site.radius + 1.0)
	for item: String in had:
		var wanted := mini(missing(site).get(item, 0), had[item])
		if wanted > 0:
			site.project["delivered"][item] = site.project["delivered"].get(item, 0) + wanted
		for counts: Dictionary in [world.stores.made, world.stores.used]:  # nobody carried it
			counts[item] = counts.get(item, 0) + had[item]
		if had[item] > wanted:
			world.stores.give_back(site, {item: had[item] - wanted}, world)


## Gives up on a site. What was brought there goes back to the nearest store, and everyone who
## was there or on the way walks off.
static func cancel(site: Place, world: RefCounted) -> void:
	world.stores.give_back(site, site.project["delivered"], world)
	Clearing.remove(site, world)


## The god's come first (#372), and then the oldest. `with_homes` also has the homes that families
## rebuild (#535), after all the others.
static func sites(world: RefCounted, with_homes := false) -> Array:
	var all: Array = world.entities_of("place").filter(
		func(p: Place) -> bool: return not p.is_built()
	)
	all = all.filter(is_from_god) + all.filter(func(p: Place) -> bool: return not is_from_god(p))
	if with_homes:
		for place: Place in world.entities_of("place"):
			if not place.rebuild.is_empty():
				all.append(_home_as_site(place))
	return all


## A home that's being rebuilt, as a site that only looks like one: people live in it. What's
## brought and done there is kept in the home's own `rebuild`.
static func _home_as_site(house: Place) -> Place:
	var site := Place.new()
	site.id = house.id
	site.label = house.label
	site.position = house.position
	site.building = house.rebuild["building"]
	site.project = house.rebuild
	return site


static func _is_home(site: Place) -> bool:
	return "cost" in site.project


## The site a task is at, or null when it's done.
static func _site_at(id: String, world: RefCounted) -> Place:
	var place := world.entities.get(id) as Place
	if place == null or place.is_built() and place.rebuild.is_empty():
		return null
	return _home_as_site(place) if place.is_built() else place


## How much of an item the stores have beyond what sites are waiting for, what tools take, and
## the firewood for the winter.
static func spare(item: String, world: RefCounted) -> int:
	var left: int = world.stores.totals(world).get(item, 0) - KEPT.get(item, 0)
	left -= missing_everywhere(world).get(item, 0)
	return left - ceili(world.cold.firewood_wanted(world)) if item == "wood" else left


static func _cost(site: Place) -> Dictionary:
	return site.project["cost"] if _is_home(site) else kind(site.building)["cost"]


## Whether he ordered it or granted it, instead of villagers starting it themselves.
static func is_from_god(site: Place) -> bool:
	return not site.project.get("self_started", false)


## Whether a builder could do something there now: with what's on the site, or with what they can
## fetch from a store.
static func has_material(site: Place, world: RefCounted) -> bool:
	return _can_build(site) or _fetchable(site, missing(site), world).size() > 0


## Which of these missing items there are in the stores for this site. What a building of the
## god's is waiting for doesn't go to another one.
static func _fetchable(site: Place, items: Dictionary, world: RefCounted) -> Array:
	if _is_home(site):
		return items.keys().filter(func(item: String) -> bool: return spare(item, world) > 0)
	var stock: Dictionary = world.stores.totals(world)
	var kept := {}
	if not is_from_god(site):
		for other: Place in sites(world).filter(is_from_god):
			kept.merge(missing(other))
	var for_tools: Dictionary = {} if is_from_god(site) else _kept_for_tools(stock, world)
	return items.keys().filter(
		func(item: String) -> bool:
			return stock.get(item, 0) > for_tools.get(item, 0) and item not in kept
	)


## While the village is short of tools and could make them, its own buildings leave this in the
## stores. Without that, a village that's always building never gets a tool.
static func _kept_for_tools(stock: Dictionary, world: RefCounted) -> Dictionary:
	var has_shop: bool = world.entities_of("place").any(
		func(place: Place) -> bool:
			return (
				not place.building.is_empty()
				and place.is_built()
				and kind(place.building)["place"].has("recipes")
			)
	)
	return KEPT if has_shop and stock.get("tool", 0) < world.stores.target("tool", world) else {}


## Item id -> how many still have to be brought to a site.
static func missing(site: Place) -> Dictionary:
	var left := {}
	var cost := _cost(site)
	for item: String in cost:
		var count: int = int(cost[item]) - site.project["delivered"].get(item, 0)
		if count > 0:
			left[item] = count
	return left


## With `is_only_his`, just at the sites that the god asked for.
static func missing_everywhere(world: RefCounted, is_only_his := false) -> Dictionary:
	var all := {}
	for site: Place in sites(world):
		if is_only_his and not is_from_god(site):
			continue
		var left := missing(site)
		for item: String in left:
			all[item] = all.get(item, 0) + left[item]
	return all


## The villagers building it right now.
static func builders_of(site: Place, world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return _job_at(villager) == site.id
	)


## How much of the work is done, 0 to 1.
static func progress(site: Place) -> float:
	return clampf(site.project["minutes"] / _minutes(site), 0.0, 1.0)


## For clients, as in a snapshot.
static func describe(site: Place, world: RefCounted) -> Dictionary:
	var stages: Array = kind(site.building)["stages"]
	var stage := mini(int(progress(site) * stages.size()), stages.size() - 1)
	var about := {
		"id": site.id,
		"building": site.building,
		"label": site.label,
		"x": site.position.x,
		"z": site.position.y,
		"w": site.w,
		"d": site.d,
		"stage": stage,
		"stage_label": stages[stage],
		"progress": progress(site),
		"look": site.look,
		"cost": kind(site.building)["cost"],
		"delivered": site.project["delivered"],
		"builders": builders_of(site, world).map(func(v: Villager) -> String: return v.id),
	}
	if site.era != Place.FIRST_ERA:
		about["era"] = site.era
	if site.project.get("self_started", false):
		about["self_started"] = true
	if not missing(site).is_empty():
		about["missing"] = missing(site)
	if world.tick < site.project.get("blessed_until", 0):
		about["blessed"] = true
	return about


## Something to do for a builder at work, at the first site that needs them. {} if there's
## nothing.
static func task_for(villager: Villager, world: RefCounted) -> Dictionary:
	for site: Place in sites(world, true):
		var others := builders_of(site, world)
		others.erase(villager)
		if others.size() < kind(site.building)["workers"] and _needs(site, villager, world):
			return {"id": BUILD, "target": site.id, "until_tick": 0}
	return {}


## One tick of building, for someone who isn't on the way to do it. `task` is a build
## order, or work. With `is_time_up` they only bring what they already carry. Returns
## false once there's nothing left for them to do.
static func step(
	villager: Villager, task: Dictionary, is_time_up: bool, is_interrupted: bool, world: RefCounted
) -> bool:
	var site := _site_at(task["target"], world)
	if site == null or is_interrupted:
		villager.reserved = {}
		return false
	if villager.place == villager.reserved.get("place", "") and not is_time_up:
		world.stores.take(villager, world)
	var item := _needed_in_hands(villager, site)
	if not item.is_empty():
		if villager.place != site.id:
			return villager.walk_to(site.id, world)
		var count: int = mini(villager.carrying[item], missing(site)[item])
		var delivered: Dictionary = site.project["delivered"]
		delivered[item] = delivered.get(item, 0) + world.stores.use(villager, item, count)
	if is_time_up:
		villager.reserved = {}
		return false
	if not villager.carrying.is_empty():  # of no use here
		return world.stores.put_away(villager, world)
	return _fetch(villager, site, world) or _build(villager, site, world)


## Reserves a load of something that's missing and goes to get it.
static func _fetch(villager: Villager, site: Place, world: RefCounted) -> bool:
	var wanted := _still_to_fetch(site, villager, world)
	for item: String in _fetchable(site, wanted, world):
		var store: Place = world.stores.nearest_with(item, villager, world)
		if store == null:
			continue
		var count := mini(wanted[item], Items.carry(item))
		if world.stores.reserve(villager, store.id, item, count, world) == 0:
			continue
		if villager.place != store.id:
			return villager.walk_to(store.id, world)
		world.stores.take(villager, world)
		return villager.walk_to(site.id, world)
	return false


## A minute of work with what's there. Waits if someone is bringing more.
static func _build(villager: Villager, site: Place, world: RefCounted) -> bool:
	if not _can_build(site) and not _is_more_coming(site, villager, world):
		return false
	if villager.place != site.id:
		return villager.walk_to(site.id, world)
	if _can_build(site):
		var pace: float = world.routine.work_pace(villager, world) * world.tools.speed_of(villager)
		pace *= world.powers.build_pace(site, world)
		site.project["minutes"] = minf(site.project["minutes"] + pace, _minutes(site))
		world.tools.wear(villager, pace / MINUTES_PER_HOUR, world)
	if site.project["minutes"] < _minutes(site):
		return true
	if _is_home(site):
		world.rebuilding.finish(world.entities[site.id], world)
		return false
	var is_first := _is_first(site, world)
	site.finish(kind(site.building)["place"])
	site.since = world.tick
	var what: String = "first %s" % kind(site.building)["label"] if is_first else site.label
	var line := "The %s was finished" % what
	world.happenings.tell("first" if is_first else "built", line, [], world, {"where": site.id})
	print("world: the %s is finished" % site.label)
	return false


## Whether the village has nothing like it yet. What was there from the start counts too: those
## houses and the food store have no `building`, but people sleep there, or it's a store.
static func _is_first(site: Place, world: RefCounted) -> bool:
	var becomes: Dictionary = kind(site.building)["place"]
	return not world.entities_of("place").any(
		func(other: Place) -> bool:
			if not other.building.is_empty():
				return other.building == site.building and other.project.is_empty()
			var is_like_it: bool = becomes["provides"].any(
				func(activity: String) -> bool: return activity in other.provides
			)
			return is_like_it or becomes.get("stores", false) and other.is_store
	)


static func _needs(site: Place, villager: Villager, world: RefCounted) -> bool:
	if _can_build(site) or not _needed_in_hands(villager, site).is_empty():
		return true
	if _is_more_coming(site, villager, world):
		return true
	return _fetchable(site, _still_to_fetch(site, villager, world), world).any(
		func(item: String) -> bool: return world.stores.nearest_with(item, villager, world) != null
	)


## Whether what's there is enough to go on.
static func _can_build(site: Place) -> bool:
	var share := 1.0
	var cost := _cost(site)
	for item: String in cost:
		share = minf(share, site.project["delivered"].get(item, 0) / float(cost[item]))
	return site.project["minutes"] < share * _minutes(site)


static func _needed_in_hands(villager: Villager, site: Place) -> String:
	var left := missing(site)
	for item: String in left:
		if item in villager.carrying:
			return item
	return ""


static func _is_more_coming(site: Place, villager: Villager, world: RefCounted) -> bool:
	return _still_to_fetch(site, villager, world) != missing(site)


## What's missing and that nobody else is bringing.
static func _still_to_fetch(site: Place, villager: Villager, world: RefCounted) -> Dictionary:
	var left := missing(site)
	for other: Villager in builders_of(site, world):
		if other == villager:
			continue
		for item: String in left.keys():
			var coming: int = other.carrying.get(item, 0)
			if other.reserved.get("item") == item:
				coming += other.reserved["count"]
			left[item] -= coming
			if left[item] <= 0:
				left.erase(item)
	return left


## The site they're building at, or "".
static func _job_at(villager: Villager) -> String:
	for task: Dictionary in [villager.order, villager.task]:
		if task.get("id") == BUILD:
			return task["target"]
	return ""


static func _minutes(site: Place) -> float:
	var hours: float = site.project.get("hours", kind(site.building)["build_hours"])
	return hours * MINUTES_PER_HOUR


## Of the circle around the footprint, which is what villagers walk around.
static func _radius(building: Dictionary) -> float:
	return Vector2(building["footprint"]["w"], building["footprint"]["d"]).length() / 2.0


## The middle of the village, with the square around it.
static func _middle(world: RefCounted) -> Vector2:
	var well := world.entities.get(MIDDLE) as Place
	return Vector2.ZERO if well == null else well.position


static func _fits(site: Vector2, radius: float, world: RefCounted) -> bool:
	if (
		site.length() + radius + GAP > world.island_radius
		or site.distance_to(_middle(world)) < world.self_build.square + radius - ROUNDING
		or world.terraform.has_stream(site, radius, world)
	):
		return false
	return world.entities_of("place").all(
		func(place: Place) -> bool:
			var far := site.distance_to(place.position)
			return not place.wild.is_empty() or far >= place.room() + radius + GAP
	)


static func _kinds() -> Dictionary[String, Dictionary]:
	if _all.is_empty():
		for content in Content.load_all("buildings"):
			_all[content["id"]] = content
	return _all
