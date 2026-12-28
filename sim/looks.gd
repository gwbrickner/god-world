extends RefCounted
## What the app needs to draw someone (#382): the word for what they do, a short gesture on
## top, what they carry, whether they're indoors, and their colours. Fixed words, unlike the
## activity text, which is only for reading. Nothing in the world depends on any of this.

const Animals := preload("res://animals.gd")
const Construction := preload("res://construction.gd")
const Crafting := preload("res://crafting.gd")
const Families := preload("res://families.gd")
const Farming := preload("res://farming.gd")
const Gathering := preload("res://gathering.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Relationships := preload("res://relationships.gd")
const Villager := preload("res://villager.gd")
const WashedAshore := preload("res://washed_ashore.gd")

const CARE := "care_for"
const SLEEP := "sleep"

const SKINS := 5
const HAIRS := 4

## A child younger than this has the smallest body.
const SMALL_BELOW := 6.0

## Every activity that isn't work, while they stand still.
const BY_ACTIVITY := {
	"eat": "eat",
	"sleep": "sleep",
	"talk": "talk",
	"funeral": "mourn",
	"wedding": "celebrate",
	"boats": "watch_boats",
	WashedAshore.ACTIVITY: "comb_beach",
	CARE: "tend",
}

## What they gather -> how. By where the food is from first, then by the item.
const BY_GOODS := {"fish": "fish", "wood": "chop", "stone": "dig", "ore": "dig", "clay": "dig"}

const BY_TASK := {
	Construction.BUILD: "build", Crafting.CRAFT: "craft", Jobs.THINK: "think", CARE: "tend"
}

const BY_FIELD := {Farming.EMPTY: "plant", Farming.GROWING: "tend", Farming.RIPE: "harvest"}

## Some of these come up while two people talk. The others are for two who don't get along.
const TALKING := ["nod", "laugh", "shrug", "point", "nod", "shake_head"]
const ARGUING := ["argue", "shake_head", "shrug"]
const DISLIKE := -0.2

const TIRED := 0.8
const EVENING := 17 * 60
const CANE_FROM := 70.0
const RUN_FOR := 5

## A moment to show is this many minutes old at most, and among the newest of what happened.
const MOMENT_FOR := 3
const MOMENTS := 10
## Two people have to be this close for it, in meters.
const CLOSE := 4.0

## Someone makes a gesture for the first few minutes of every so many.
const GESTURE_EVERY := 8
const GESTURE_FOR := 2


## Everything of it that's in a snapshot. What isn't so is left out.
static func now(villager: Villager, world: RefCounted) -> Dictionary:
	var state := {}
	var is_indoors := is_inside(villager, world)
	if is_indoors:
		state["inside"] = true
	var word := doing(villager, world)
	if not word.is_empty():
		state["doing"] = word
	var move := "" if is_indoors else gesture(villager, world)
	if not move.is_empty():
		state["gesture"] = move
	if not villager.carrying.is_empty():
		state["carrying"] = villager.carrying.keys()[0]
	if world.carts.has_one(villager):
		state["cart"] = true
	var trade := trade_of(villager, world)
	if not trade.is_empty():
		state["trade"] = trade
	return state


## What their clothes say they do. Whoever is too old to work keeps what they used to do, and so
## the hat of it (#533).
static func trade_of(villager: Villager, world: RefCounted) -> String:
	if villager.job.is_empty() and world.ageing.stage_of(villager) == "elder":
		return villager.trade
	return villager.job


## At home, or looking after someone in their house.
static func is_inside(villager: Villager, world: RefCounted) -> bool:
	if villager.is_walking():
		return false
	if villager.task.get("id") == Construction.BUILD and villager.activity == "work":
		return false  # at their own home, while they rebuild it
	var place := world.entities.get(villager.place) as Place
	var is_caring: bool = villager.order.get("id") == CARE or villager.activity == CARE
	return place != null and (place.id == villager.house or is_caring and SLEEP in place.provides)


## "" for just standing around.
static func doing(villager: Villager, world: RefCounted) -> String:
	if villager.is_listening:
		return "talk"
	if villager.is_walking():
		return _walking(villager, world) if villager.carrying.is_empty() else "carry"
	if villager.is_unwell and villager.activity != "eat":
		return "sit" if world.farewells.is_final(villager) else "rest_ill"
	if villager.activity == "forage":
		return gathering(world.entities.get(villager.place) as Place)
	if world.eras.is_celebrating(villager, world):
		return "celebrate"
	return BY_ACTIVITY.get(villager.activity, _busy_with(villager, world))


## With empty hands. What slows them most comes first.
static func _walking(villager: Villager, world: RefCounted) -> String:
	if Animals.is_leading(villager):
		return "lead_animal"
	if villager.injured_until > 0:
		return "limp"
	if not villager.order.is_empty() and villager.pace < 1.0:
		return "walk_grumpy"  # they only go because the god said so (see pushback.gd)
	if villager.age >= CANE_FROM:
		return "walk_cane"
	if _is_running(villager, world):
		return "run"
	var is_evening: bool = world.calendar.minute_of_day(world.tick) >= EVENING
	return "walk_tired" if is_evening and villager.tiredness >= TIRED else "walk"


## Out of a storm, and children now and then when they play.
static func _is_running(villager: Villager, world: RefCounted) -> bool:
	if world.weather.is_storming():
		return true
	var is_playing: bool = (
		villager.activity == "wander" and world.ageing.stage_of(villager) == "child"
	)
	return is_playing and _turn(villager, world) / RUN_FOR % 3 == 0


static func _turn(villager: Villager, world: RefCounted) -> int:
	return world.tick + absi(villager.id.hash() % 1009)


static func _busy_with(villager: Villager, world: RefCounted) -> String:
	var task := villager.order if not villager.order.is_empty() else _task_of(villager)
	if not task.is_empty():
		return _task_word(villager, task, world)
	var is_free: bool = villager.activity in ["wander", "idle"]
	return "play" if is_free and world.ageing.stage_of(villager) == "child" else ""


## What they work on, or gather because they planned to.
static func _task_of(villager: Villager) -> Dictionary:
	if villager.activity == "work":
		return villager.task
	if villager.activity == "wander" and not villager.goals.is_empty():
		return villager.goals[0]
	return {}


static func _task_word(villager: Villager, task: Dictionary, world: RefCounted) -> String:
	var place := world.entities.get(task.get("target", "")) as Place
	if place != null and villager.place != place.id:
		return ""  # at a store, say, to fetch or bring something
	var id: String = task.get("id", "")
	if place != null and id == Gathering.GATHER:
		var is_wild: bool = not place.wild.is_empty() and villager.thing in world.wilds.things
		if is_wild and place.wild == "tree" and not world.wilds.is_tree(villager.thing):
			return "gather"  # logs that lie there
		return gathering(place)
	if place != null and id == Farming.FARM:
		return BY_FIELD.get(place.crop["state"], "tend")
	if id == Jobs.THINK and world.studies.is_trying(villager):
		return "craft"
	return BY_TASK.get(id, "")


static func gathering(place: Place) -> String:
	var resource := {} if place == null else place.resource
	var by_item: String = BY_GOODS.get(resource.get("item", ""), "gather")
	return BY_GOODS.get(resource.get("food_source", ""), by_item)


## A short movement on top, now and then. Follows from who it is and the time, so nothing has to
## be saved and every client shows the same one.
static func gesture(villager: Villager, world: RefCounted) -> String:
	var moment := _at_a_moment(villager, world)
	if not moment.is_empty():
		return moment
	var turn := _turn(villager, world)
	if villager.is_walking() or turn % GESTURE_EVERY >= GESTURE_FOR:
		return ""
	var which := turn / GESTURE_EVERY
	var partner := world.entities.get(villager.talk_partner) as Villager
	if partner != null:
		var moves := ARGUING if _dislike(villager, partner, world) else TALKING
		return moves[which % moves.size()]
	if villager.sick_until > 0:
		return "cough"
	if villager.tiredness >= TIRED:
		return "yawn"
	return ""


## At a proposal, a wedding, or when someone gets well again, for a few minutes. Only a couple
## kisses or proposes, and only when both are there.
static func _at_a_moment(villager: Villager, world: RefCounted) -> String:
	if world.lantern_boats.lets_go(villager, world):
		return "let_go"
	var newest: Array = world.happenings.since(world.happenings.count - MOMENTS)
	newest.reverse()
	for one: Dictionary in newest:
		var who: Array = one["villager_ids"]
		if world.tick - one["tick"] >= MOMENT_FOR or villager.id not in who or who.size() != 2:
			continue
		var other := world.entities.get(who[1 - who.find(villager.id)]) as Villager
		if other == null or other.position.distance_to(villager.position) > CLOSE:
			continue
		var is_couple: bool = world.relationships.partner_of(villager.id) == other.id
		if one["kind"] == "recovered":
			return "hug"
		if one["kind"] == "wedding" and is_couple:
			return "kiss"
		var is_engaged: bool = (
			is_couple and world.relationships.stage_of(villager.id) == Relationships.ENGAGED
		)
		if one["kind"] == "courtship" and is_engaged:
			return "propose" if who[0] == villager.id else "laugh"
	return ""


static func _dislike(a: Villager, b: Villager, world: RefCounted) -> bool:
	return world.relationships.score(a, b) <= DISLIKE


static func body(villager: Villager, world: RefCounted) -> String:
	if villager.age < SMALL_BELOW:
		return "small_child"
	return world.ageing.stage_of(villager)


## Colours for everyone who has none yet, such as in an older save: parents before children.
static func give_all(world: RefCounted) -> void:
	var without: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.looks.is_empty()
	)
	without.sort_custom(func(a: Villager, b: Villager) -> bool: return a.age > b.age)
	for villager: Villager in without:
		give(villager, world)


## Skin and hair, each from one of their parents. Someone without parents here gets the skin
## most of their family has, or else any.
static func give(villager: Villager, world: RefCounted) -> void:
	var from: Array = Families.parents_of(villager, world).filter(
		func(parent: Villager) -> bool: return not parent.looks.is_empty()
	)
	if from.is_empty():
		villager.looks = {
			"skin": 1 + absi(villager.family.hash() % SKINS),
			"hair": 1 + absi(villager.id.hash() % HAIRS),
		}
		return
	var pick := func(what: String) -> int:
		var number := absi(("%s %s" % [villager.id, what]).hash())
		return from[number % from.size()].looks[what]
	villager.looks = {"skin": pick.call("skin"), "hair": pick.call("hair")}
