extends "res://entity.gd"
## A named place on the island with a solid round footprint, from
## content/places/. Positions are meters from the island center (x, z).

const Entity := preload("res://entity.gd")

## How the name of a house that belongs to a family ends, as in "Holt house".
const FAMILY_HOUSE := " house"

const FIRST_ERA := "medieval"

var label := ""
var position := Vector2.ZERO
var radius := 0.0

## How far around it nothing gets built or dug, where that's more than its footprint. The beach
## where the wreck lay can be walked across (shelter.gd).
var open_ground := 0.0

## What villagers built here, an id from content/buildings/, and its footprint in
## meters. "" for a place that was always there.
var building := ""

## The era it was built or rebuilt in, and so what it looks like. A new era changes nothing that
## stands (decision 0060).
var era := FIRST_ERA
var w := 0.0
var d := 0.0

## The tick when it was built or last rebuilt, so that one sees its years (#445). 0 for what was
## there at the beginning.
var since := 0

## While it's being built, how far that is (see construction.gd). {} once it's done.
## For how many days nobody has lived in this house. See ruins.gd.
var empty_days := 0

## What a home becomes while its family rebuilds it, or {}. See rebuilding.gd.
var rebuild := {}

var project := {}

## Which of its kind's models the app shows: this number modulo how many there are (#382). Chosen
## when it goes up and saved, so a new model never changes an old house.
var look := 0

## How many times as fast food spoils in a village that has this place. Below 1 for a
## drying rack.
var spoil_factor := 1.0

## What a field grows, an item id, and how its crop is doing (see farming.gd). "" and {} for
## any other place.
var grows := ""
var crop := {}

## This place is only a name for things that grow anywhere (#727): a group or a kind in
## content/wilds/. What's `left` is counted from them, and it's where the nearest to the well is.
var wild := ""

## In a store: item id -> the part of a unit that has spoiled so far, since only
## whole units go. See Stores.step().
var spoiling: Dictionary[String, float] = {}

## In a store: how many rats there are, 0 to 1, whether there are so many that people do
## something about it, and the part of a basket they've eaten so far. See rats.gd.
var rats := 0.0:
	set(value):
		rats = PackedFloat32Array([clampf(value, 0.0, 1.0)])[0]  # the same after a save and load
var has_many_rats := false
var gnawed := 0.0:
	set(value):
		gnawed = PackedFloat32Array([value])[0]

## In a house: the tick its lamp goes out. See light.gd.
var lamp_until := 0

## And until when its fire has wood in the cold, and the last day it had none (cold.gd).
var fire_until := 0
var torn_until := 0  # the roof is open until then (punishments.gd)
var cold_day := -99

## At a store: how many cats live there (pets.gd).
var cats := 0
var cat_days := 0  # since when there are any

## In a pen: the animals, what they gave, and its fence. See animals.gd.
var herd: Dictionary = {}

## Of a wreck that people sleep in until they have a home (shelter.gd): `beds`, `rest_share` and
## what it `gives` in the end. {} for everything else.
var shelter: Dictionary = {}

## How many baskets the rats ate here since they came (mistakes.gd).
var lost_to_rats := 0

## The year whose harvest is better because of silt (floods.gd). 0 for none.
var silt_year := 0

## Activities villagers can do here, such as "eat" or "sleep".
var provides: Array[String] = []

## Whether villagers keep goods here.
var is_store := false

## Item id -> how many are here. Change it through stores.gd only.
var stock: Dictionary[String, int] = {}

## How many of the baskets of food in stock are of each source. See diet.gd.
var food_from: Dictionary[String, int] = {}

## What villagers can gather here, as in content/places/. {} if nothing.
var resource := {}

## How much there is left to gather, with what has grown back so far. Only counts
## if the resource has an `amount`: without one it never runs out.
var left := 0.0

## Whether the village took too much here, and it hasn't recovered yet. See overuse.gd.
var is_overused := false


## Inside a sentence, after "the": "food store", but "Holt house", since a family's name keeps its
## capital (#646).
func name_in_text() -> String:
	if label.ends_with(FAMILY_HOUSE):
		return label
	return label.to_lower().trim_prefix("the ")


func setup(content: Dictionary) -> void:
	spoil_factor = content.get("spoil_factor", 1.0)
	label = content["label"]
	position = Vector2(content["x"], content["z"])
	radius = PackedFloat32Array([content["radius"]])[0]  # the same after a save and load
	provides.assign(content["provides"])
	is_store = content.get("stores", false)
	_set_field(content.get("grows", ""), content.get("crop", {}))
	building = content.get("building", "")
	era = content.get("era", FIRST_ERA)  # new in #535, and before it all of them were medieval
	w = content.get("w", 0.0)
	d = content.get("d", 0.0)
	project = content.get("project", {}).duplicate(true)
	resource = content.get("resource", {}).duplicate()
	_set_left(resource.get("amount", content.get("left", 0.0)))
	wild = content.get("wild", "")


## Below 840, which any number of models up to 8 divides, so that the remainder is that of the
## whole number: a house in an older save keeps the face it had.
static func look_from(text: String) -> int:
	return text.hash() % 840


## How far around it has to stay as it is.
func room() -> float:
	return maxf(radius, open_ground)


func is_built() -> bool:
	return project.is_empty()


## The building is done. `becomes` is the `place` of its content.
func finish(becomes: Dictionary) -> void:
	project = {}
	provides.assign(becomes["provides"])
	is_store = becomes.get("stores", false)
	spoil_factor = becomes.get("spoil_factor", 1.0)
	_set_field(becomes.get("grows", ""), {})


func _set_field(item: String, state: Dictionary) -> void:
	grows = item
	crop = {}
	if not grows.is_empty():
		crop = {"state": "empty", "minutes": 0.0, "tended": 0, "left": 0}.merged(state, true)
		crop["tended"] = int(crop["tended"])
		crop["left"] = int(crop["left"])
		if "bare" in crop:  # new in #729
			crop["bare"] = int(crop["bare"])


## The one of these places closest to a villager, or null. Settles them first, since
## it depends on where they really are.
static func nearest(places: Array, villager: Entity, world: RefCounted) -> Entity:
	villager.settle(world)
	var closest: Entity = null
	var shortest := INF
	for candidate: Entity in places:
		var at: Vector2 = candidate.position
		if candidate.kind == "place" and not candidate.wild.is_empty():
			at = world.wilds.harvest.nearest_spot(candidate.wild, villager.position, at, world)
		var distance: float = villager.position.distance_to(at)
		if distance < shortest:
			closest = candidate
			shortest = distance
	return closest


## Once a game day, at midnight, some of it grows back: less when it's nearly empty.
func step(world: RefCounted) -> void:
	if "regrow_per_day" in resource and world.calendar.minute_of_day(world.tick) == 0:
		var grown: float = resource["regrow_per_day"] * world.overuse.regrowth(self)
		_set_left(minf(left + grown, resource["amount"]))


## From the things themselves, see wilds.gd: how much there is in all, and where the nearest is.
func recount(units: int, at: Vector2) -> void:
	_set_left(float(units))
	position = at


## An older world has it as a spot of its own (#727).
func become_wild(content: Dictionary) -> void:
	wild = content["wild"]
	radius = PackedFloat32Array([content["radius"]])[0]
	resource = content["resource"].duplicate()
	is_overused = false


## Whether there's at least one more to gather.
func has_some() -> bool:
	if not wild.is_empty():
		return left >= 1.0
	return not resource.is_empty() and ("amount" not in resource or left >= 1.0)


## Someone gathered one. Returns false if there wasn't any.
func take_one() -> bool:
	if not has_some():
		return false
	if "amount" in resource or not wild.is_empty():
		_set_left(left - 1.0)
	return true


func save_state() -> Dictionary:
	return {
		"label": label,
		"x": position.x,
		"z": position.y,
		"radius": radius,
		"provides": provides,
		"stores": is_store,
		"stock": stock,
		"food_from": food_from,
		"resource": resource,
		"left": left,
		"wild": wild,
		"is_overused": is_overused,
		"rats": rats,
		"lamp_until": lamp_until,
		"fire_until": fire_until,
		"torn_until": torn_until,
		"cold_day": cold_day,
		"silt_year": silt_year,
		"lost_to_rats": lost_to_rats,
		"herd": herd,
		"cats": cats,
		"cat_days": cat_days,
		"has_many_rats": has_many_rats,
		"gnawed": gnawed,
		"building": building,
		"era": era,
		"since": since,
		"rebuild": rebuild,
		"empty_days": empty_days,
		"w": w,
		"d": d,
		"project": project,
		"look": look,
		"spoil_factor": spoil_factor,
		"shelter": shelter,
		"open_ground": open_ground,
		"spoiling": spoiling,
		"grows": grows,
		"crop": crop,
	}


func load_state(state: Dictionary) -> void:
	look = int(state.get("look", look_from(id)))  # new in #382, and the app went by the id before
	setup(state)
	for item: String in project.get("delivered", {}):  # new in #199
		project["delivered"][item] = int(project["delivered"][item])
	empty_days = int(state.get("empty_days", 0))  # new in #535
	since = int(state.get("since", 0))  # new in #445, and before it nobody knows
	rebuild = state.get("rebuild", {}).duplicate(true)  # new in #535
	for item: String in rebuild.get("delivered", {}):
		rebuild["delivered"][item] = int(rebuild["delivered"][item])
	if "blessed_until" in project:  # new in #326
		project["blessed_until"] = int(project["blessed_until"])
	if "waits_since" in project:  # new in #372
		project["waits_since"] = int(project["waits_since"])
	stock.clear()
	for item: String in state.get("stock", {}):  # new in #186
		stock[item] = int(state["stock"][item])
	food_from.clear()
	for source: String in state.get("food_from", {}):  # new in #317
		food_from[source] = int(state["food_from"][source])
	_set_left(state.get("left", left))  # new in #190
	is_overused = state.get("is_overused", false)  # new in #318
	lamp_until = int(state.get("lamp_until", 0))  # new in #341
	torn_until = int(state.get("torn_until", 0))  # new in #330
	fire_until = int(state.get("fire_until", 0))  # these three: new in #345
	cold_day = int(state.get("cold_day", -99))
	silt_year = int(state.get("silt_year", 0))
	lost_to_rats = int(state.get("lost_to_rats", 0))  # new in #342
	herd = _herd_from(state.get("herd", {}))  # new in #346
	cats = int(state.get("cats", 0))  # new in #347
	cat_days = int(state.get("cat_days", 0))  # new in #351
	rats = state.get("rats", 0.0)  # these three: new in #319
	has_many_rats = state.get("has_many_rats", false)
	gnawed = state.get("gnawed", 0.0)
	open_ground = state.get("open_ground", 0.0)  # new in #593
	shelter = state.get("shelter", {}).duplicate(true)  # new in #385
	if not shelter.is_empty():
		shelter["beds"] = int(shelter["beds"])
		for item: String in shelter["gives"]:
			shelter["gives"][item] = int(shelter["gives"][item])
	for item: String in state.get("spoiling", {}):  # new in #202
		set_spoiling(item, state["spoiling"][item])


## As a 32-bit float, like `left`.
func set_spoiling(item: String, value: float) -> void:
	spoiling[item] = PackedFloat32Array([value])[0]


## A planted tree is big enough now: there's room for so much more, it's there already, and more
## grows back each day.
func grow_bigger(by: float) -> void:
	var before: float = resource["amount"]
	resource["amount"] = before + by
	if "regrow_per_day" in resource:
		var a_day: float = resource["regrow_per_day"] * resource["amount"] / before
		resource["regrow_per_day"] = snappedf(a_day, 0.001)
	_set_left(left + by)


## As a 32-bit float, so that it's exactly the same after a save and load.
func _set_left(value: float) -> void:
	left = PackedFloat32Array([value])[0]


## A save has every number as a float.
static func _herd_from(saved: Dictionary) -> Dictionary:
	var whole := saved.duplicate(true)
	for part: Dictionary in [whole, whole.get("loose", {})]:
		for field: String in ["sheep", "chicken", "meat", "hungry_days", "told"]:
			if field in part:
				part[field] = int(part[field])
	return whole
