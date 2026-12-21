extends RefCounted
## Buildings that villagers ask their god for (decisions 0028 point 4 and 0031). They
## can add one to their morning plan, so it costs no thought of its own. A villager has
## at most one open, in `proposal`: `building`, `near` (a place id, or null), `reason`,
## the `day` they asked, and how many there were of that building (`count`).

const Construction := preload("res://construction.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const VillageNeeds := preload("res://village_needs.gd")

const MINUTES_PER_HOUR := 60

var _max_open := 0
var _expire_days := 0
var _offers_per_day := 0
var _stock_targets: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_max_open = int(config["proposals"]["max_open"])
	_expire_days = int(config["proposals"]["expire_days"])
	_offers_per_day = int(config["proposals"]["offers_per_day"])
	_stock_targets = config["economy"]["stock_targets"]


## Once a game hour: closes the ones that nobody answered in time, or that don't make
## sense anymore.
func step(world: RefCounted) -> void:
	if world.tick % MINUTES_PER_HOUR != 0:
		return
	for villager: Villager in _open(world):
		if _is_over(villager.proposal, world):
			villager.proposal = {}


## What a villager can ask for in this morning's plan, as in a thought_request. {} if
## it isn't their turn, or if the village lacks nothing (decision 0033).
func offer(villager: Villager, world: RefCounted) -> Dictionary:
	if not _has_turn(villager, world):
		return {}
	var offered := _choices(villager, world)
	if offered.is_empty():
		return {}
	var ids: Array = offered["buildings"].map(
		func(target: Dictionary) -> String: return target["id"]
	)
	var needs := VillageNeeds.lines(ids, _stock_targets, world)
	return {} if needs.is_empty() else offered.merged({"village_needs": needs})


## The adults take turns by the day, so nothing about it needs saving.
func _has_turn(villager: Villager, world: RefCounted) -> bool:
	var adults: Array = world.entities_of("villager").filter(world.routine.work.is_worker)
	var turn := adults.find(villager)
	if turn == -1:
		return false
	var first: int = world.calendar.days_elapsed(world.tick) * _offers_per_day
	return posmod(turn - first, adults.size()) < _offers_per_day


## The buildings and places. What's going up or asked for already isn't in it.
func _choices(villager: Villager, world: RefCounted) -> Dictionary:
	var asking := _open(world)
	if villager in asking or asking.size() >= _max_open:
		return {}
	var taken := asking.map(func(other: Villager) -> String: return other.proposal["building"])
	for site: Place in Construction.sites(world):
		taken.append(site.building)
	var menu := Construction.menu_entry({"id": Construction.BUILD, "hint": ""}, world)
	var buildings: Array = menu["targets"].filter(
		func(target: Dictionary) -> bool: return target["id"] not in taken
	)
	return {} if buildings.is_empty() else {"buildings": buildings, "near": menu["near"]}


## Opens the one from a plan. Returns whether it's still one they can make.
func open(villager: Villager, asked: Dictionary, world: RefCounted) -> bool:
	var building: String = asked["building"]
	var is_offered: bool = _choices(villager, world).get("buildings", []).any(
		func(target: Dictionary) -> bool: return target["id"] == building
	)
	if not is_offered or not _has_room(building, asked["near"], world):
		return false
	villager.proposal = {
		"building": building,
		"near": asked["near"],
		"reason": asked["reason"],
		"day": world.calendar.days_elapsed(world.tick),
		"count": _count(building, world),
	}
	return true


## The god's answer. Approving one makes a site, and hands out the day's jobs again so
## that it gets builders. Does nothing for one that's closed by now.
func answer(id: String, is_approved: bool, world: RefCounted) -> void:
	for villager: Villager in _open(world):
		if _id_of(villager) != id:
			continue
		var proposal := villager.proposal
		villager.proposal = {}
		if is_approved:
			if _is_over(proposal, world):
				return
			var site := Construction.find_site(
				proposal["building"], _place(proposal["near"], world), world
			)
			Construction.begin(proposal["building"], site, world)
			world.routine.work.hand_out_again(world)
		world.proposal_answered.emit(world, villager, proposal, is_approved)
		return


## The open ones, as in a snapshot.
func describe(world: RefCounted) -> Array:
	return _open(world).map(
		func(villager: Villager) -> Dictionary:
			var building: String = villager.proposal["building"]
			var near := _place(villager.proposal["near"], world)
			var about := {
				"id": _id_of(villager),
				"villager_id": villager.id,
				"name": villager.name,
				"building": building,
				"label": Construction.kind(building)["label"],
				"near": villager.proposal["near"],
				"reason": villager.proposal["reason"],
				"detail": Construction.detail(building, world),
			}
			if near != null:
				about["near_label"] = near.label
			return about
	)


func _open(world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return not villager.proposal.is_empty()
	)


func _is_over(proposal: Dictionary, world: RefCounted) -> bool:
	var building: String = proposal["building"]
	return (
		world.calendar.days_elapsed(world.tick) - proposal["day"] >= _expire_days
		or _count(building, world) > proposal["count"]
		or not _has_room(building, proposal["near"], world)
	)


static func _has_room(building: String, near: Variant, world: RefCounted) -> bool:
	if not Construction.problem_with(building, near, world).is_empty():
		return false
	return Construction.find_site(building, _place(near, world), world) != Vector2.INF


static func _place(id: Variant, world: RefCounted) -> Place:
	return null if id == null else world.entities.get(id)


## How many there are of a building, finished or not.
static func _count(building: String, world: RefCounted) -> int:
	return (
		world
		. entities_of("place")
		. filter(func(place: Place) -> bool: return place.building == building)
		. size()
	)


## New each time they ask, so an answer can't be about a later one.
static func _id_of(villager: Villager) -> String:
	return "proposal-%s-%d" % [villager.id, villager.proposal["day"]]
