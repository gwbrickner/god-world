extends RefCounted
## Message bodies of the sim-client contract (docs/contracts/sim-client.md).
## Only reads the world.

const FISH := "fish"
const Animal := preload("res://animal.gd")
const Animals := preload("res://animals.gd")
const Cloaks := preload("res://cloaks.gd")
const Closeness := preload("res://closeness.gd")
const Construction := preload("res://construction.gd")
const Crafting := preload("res://crafting.gd")
const Entity := preload("res://entity.gd")
const Families := preload("res://families.gd")
const Farming := preload("res://farming.gd")
const Gathering := preload("res://gathering.gd")
const Geese := preload("res://geese.gd")
const Goals := preload("res://goals.gd")
const Households := preload("res://households.gd")
const Habits := preload("res://habits.gd")
const Items := preload("res://items.gd")
const Looks := preload("res://looks.gd")
const Jobs := preload("res://jobs.gd")
const Meals := preload("res://meals.gd")
const Mistakes := preload("res://mistakes.gd")
const Place := preload("res://place.gd")
const Shelter := preload("res://shelter.gd")
const Speed := preload("res://speed.gd")
const Punishments := preload("res://punishments.gd")
const Rats := preload("res://rats.gd")
const Studies := preload("res://studies.gd")
const Thinking := preload("res://thinking.gd")
const Tools := preload("res://tools.gd")
const Starts := preload("res://starts.gd")
const Techs := preload("res://techs.gd")
const Villager := preload("res://villager.gd")
const WashedAshore := preload("res://washed_ashore.gd")
const Work := preload("res://work.gd")

const DOING_TEXT := {
	"idle": "idle",
	"wander": "idle",
	"eat": "eating",
	"sleep": "sleeping",
	"talk": "talking",
	"boats": "watching the lantern boats",
}

## These have words of their own, also on the way there.
const SPECIAL := ["funeral", "wedding", WashedAshore.ACTIVITY]

## As many as fit in a message.
const MOST_TODAY := 20

## What someone in bed is doing, by their health.
const IN_BED := {
	"starving": "sick from hunger",
	"ill": "ill in bed",
	"injured": "hurt, in bed",
	"sick": "sick in bed",
}


static func welcome(world: RefCounted, speed: Speed, max_snapshots_per_second: float) -> Dictionary:
	return {
		"world_id": world.world_id,
		"sim_version": str(ProjectSettings.get_setting("application/config/version")),
		"time_text": world.time_text(),
		"max_snapshots_per_second": max_snapshots_per_second,
		"speed": speed.to_message(world.calendar),
	}


## By somebody, once: what was built, and the homes and stores that were there at the beginning.
static func _is_made(place: Place) -> bool:
	if not place.building.is_empty():
		return true
	return not Shelter.is_shelter(place) and (place.is_store or "sleep" in place.provides)


static func world_static(world: RefCounted) -> Dictionary:
	var places := []
	for place: Place in world.entities_of("place"):
		if not place.is_built() or not place.wild.is_empty():
			continue  # it's in the snapshot, or only a name for wild things (#727)
		var known := {"id": place.id, "label": place.label, "radius": place.room()}
		known["x"] = place.position.x
		known["z"] = place.position.y
		known["provides"] = place.provides
		known["look"] = place.look
		var looks_like := Starts.looks_like(world.start, place.id)
		if place.id == Shelter.LANDING:
			looks_like = Shelter.LANDING  # it has no model, and the app keeps its bay
		if not looks_like.is_empty():
			known["looks_like"] = looks_like
		if "amount" in place.resource:
			known["amount"] = int(place.resource["amount"])
		if not place.building.is_empty():
			known.merge({"building": place.building, "w": place.w, "d": place.d})
		if _is_made(place):
			known["since"] = place.since
		if place.era != Place.FIRST_ERA:
			known["era"] = place.era
		if place.building == Mistakes.MONUMENT:
			known["lines"] = world.mistakes.describe(world)
		places.append(known)
	var villagers := []
	for villager: Villager in world.entities_of("villager"):
		var known := {"id": villager.id, "name": villager.name, "family": villager.family}
		if not villager.looks.is_empty():
			known["looks"] = villager.looks.merged({"body": Looks.body(villager, world)})
		villagers.append(known)
	return {
		"island_radius": world.island_radius,
		"places": places,
		"villagers": villagers,
		"era": world.eras.describe(),
		"powers": world.powers.describe(),
	}


static func snapshot(world: RefCounted, speed: Speed) -> Dictionary:
	var stores := {}
	var resources := {}
	for place: Place in world.entities_of("place"):
		if place.is_store:
			stores[place.id] = place.stock
		if "amount" in place.resource and place.wild.is_empty():
			resources[place.id] = int(place.left)
	var villagers := []
	var beside := Closeness.all(world)
	var cloaks := Cloaks.worn(world)
	for villager: Villager in world.entities_of("villager"):
		var moving := _current_state(villager, world)
		if villager.id in beside:
			moving["beside"] = beside[villager.id]
		if villager.id in cloaks:
			moving["cloak"] = cloaks[villager.id]
		if not villager.mourning.is_empty():
			moving["mourns"] = true
		var feels := Closeness.feels(villager)
		if not feels.is_empty():
			moving["feels"] = feels
		moving["x"] = villager.position.x
		moving["z"] = villager.position.y
		moving.merge(Looks.now(villager, world))
		villagers.append(moving)
	var body := {
		"time_text": world.time_text(),
		"minute_of_day": world.calendar.minute_of_day(world.tick),
		"season": world.calendar.season_name(world.tick),
		"season_day": world.calendar.day(world.tick),
		"year": world.calendar.year(world.tick),
		"speed": speed.to_message(world.calendar),
		"villagers": villagers,
		"stores": stores,
		"resources": resources,
	}
	var projects := Construction.sites(world).map(Construction.describe.bind(world))
	if not projects.is_empty():
		body["projects"] = projects
	var requests: Array = world.requests.describe(world)
	if not requests.is_empty():
		body["requests"] = requests
	body["era"] = world.eras.describe()
	if world.eras.is_festival(world):
		body["festival"] = {"until_tick": world.eras.festival_until}
	if world.weather.is_on:
		body["weather"] = world.weather.describe(world)
	var says: Array = world.favor.texts(world)
	if not says.is_empty():
		body["village_says"] = says
	var dreaming: Array = world.omens.dreaming(world)
	if not dreaming.is_empty():
		body["dreaming"] = dreaming
	var big_days := {
		"wedding": world.courting.describe_wedding(world),
		"funeral": world.deaths.describe_funeral(world),
		"lantern_boats": world.lantern_boats.describe(world),
		"farewell": world.farewells.describe(world),
	}
	for day: String in big_days:
		if not big_days[day].is_empty():
			body[day] = big_days[day]
	if world.omens.is_there(world):
		body["omen"] = {"until_tick": world.omens.until_tick}
	if not world.powers.gifts.is_empty():
		body["gifts"] = world.powers.gifts
	if world.water.is_on:
		body["water"] = world.water.describe()
	if world.tide.is_low(world):
		body["tide"] = "low"
	var fields := Farming.describe(world)
	if not fields.is_empty():
		body["fields"] = fields
	var walking: Array = world.entities_of("animal").map(_describe_animal)
	if not walking.is_empty():
		body["animals"] = walking
	var cats := {}
	for place: Place in world.entities_of("place"):
		if place.cats > 0:
			cats[place.id] = place.cats
	if not cats.is_empty():
		body["cats"] = cats
	var pens := Animals.describe(world)
	if not pens.is_empty():
		body["pens"] = pens
	var houses := Households.describe(world)
	if not houses.is_empty():
		body["houses"] = houses
	if villagers.is_empty():
		body["village_empty"] = true
	return body


## Everyone who has a grave, from the beginning of their funeral. Sent once and when there's a new
## one, because it only grows.
static func graves(world: RefCounted) -> Dictionary:
	return {"graves": world.deaths.buried().map(_describe_grave.bind(world))}


static func _describe_grave(one: Dictionary, world: RefCounted) -> Dictionary:
	var grave := {}
	for field: String in ["id", "name", "age", "tick", "cause", "x", "z"]:
		grave[field] = one[field]
	if not one.get("trade", "").is_empty():  # new in #533
		grave["trade"] = one["trade"]
	var partner: String = world.deaths.partner_of(one)
	if not partner.is_empty():
		grave["partner"] = partner
	return grave


## What the village knows, in the order learned, and what it can learn now (#310).
static func techs(world: RefCounted) -> Dictionary:
	var known: Array = world.techs.known.keys()
	known.sort_custom(
		func(a: String, b: String) -> bool:
			return [world.techs.known[a], a] < [world.techs.known[b], b]
	)
	var era: Dictionary = world.eras.all()[world.eras.current]
	var describe_known := func(id: String) -> Dictionary:
		return _tech(id, era).merged({"tick": world.techs.known[id]})
	var describe_learnable := func(id: String) -> Dictionary:
		var progress: float = world.techs.progress.get(id, 0.0)
		return _tech(id, era).merged({"progress": progress, "cost": Techs.tech(id)["cost"]})
	return {
		"known": known.map(describe_known),
		"learnable": world.techs.learnable().map(describe_learnable),
		"key": world.techs.key_count(era),
	}


static func _tech(id: String, era: Dictionary) -> Dictionary:
	var tech := Techs.tech(id)
	var about := {"id": id, "label": tech["label"], "line": tech["line"]}
	if id in era["key_techs"]:
		about["key"] = true
	var unlocks := Techs.unlocks(id)
	if not unlocks.is_empty():
		about["unlocks"] = unlocks
	return about


## Everyone who ever lived here (#292): the living in snapshot order, then the dead oldest first.
static func families(world: RefCounted) -> Dictionary:
	var people := []
	for villager: Villager in world.entities_of("villager"):
		var partner: String = world.relationships.partner_of(villager.id)
		(
			people
			. append(
				{
					"id": villager.id,
					"name": villager.name,
					"family": villager.family,
					"age": floori(villager.age),
					"parents": villager.parents.duplicate(),
					"partner": _partner(partner, world.relationships.stage_of(villager.id)),
				}
			)
		)
	for one: Dictionary in world.deaths.dead:
		var died := {
			"tick": one["tick"],
			"date": world.calendar.date_text(one["tick"]),
			"cause": one["cause"],
		}
		var person := {"id": one["id"], "name": one["name"], "family": one["family"]}
		person.merge({"age": one["age"], "parents": one["parents"].duplicate()})
		person.merge({"partner": _partner(one["partner"], "married"), "died": died})
		people.append(person)
	return {"people": people, "numbers": world.family_numbers}


static func _partner(id: String, stage: String) -> Variant:
	return null if id.is_empty() else {"villager_id": id, "stage": stage}


## What the chronicle keeps for good, from entry `from` up to and without `to`.
static func history(world: RefCounted, from: int, to: int) -> Dictionary:
	return {"entries": world.chronicle.history.slice(from, to).map(_with_date.bind(world))}


## These rows from happenings.gd, with the spot to show each at.
static func happenings(rows: Array, world: RefCounted) -> Dictionary:
	return {"happenings": rows.map(_describe_happening.bind(world))}


static func _describe_happening(one: Dictionary, world: RefCounted) -> Dictionary:
	var described := {}
	for field: String in ["tick", "kind", "text", "villager_ids", "cause"]:
		described[field] = one[field]
	var where: String = one["where"]
	if not where.is_empty():
		described["where"] = where
	if "look" in one:
		for field: String in ["look", "x", "z"]:
			described[field] = one[field]
		return described
	var spots: Array = [where] + one["villager_ids"]
	var at := world.entities.get(where) as Place
	if at != null and not at.wild.is_empty():
		spots.reverse()  # the tree that they were at, and not just any
	for id: String in spots:
		var spot := world.entities.get(id) as Entity
		if spot != null:
			described["x"] = spot.position.x
			described["z"] = spot.position.y
			break
	return described


## What has happened since midnight, until the news of the day is written (#646).
static func today(world: RefCounted) -> Array:
	var midnight: int = world.tick - world.calendar.minute_of_day(world.tick)
	return world.chronicle.rows_between(midnight, world.tick + 1, MOST_TODAY).map(
		func(row: Array) -> Dictionary: return {"tick": row[0], "text": row[1]}
	)


## The news from after a tick.
static func news(world: RefCounted, since: int) -> Dictionary:
	var is_new := func(one: Dictionary) -> bool: return one["tick"] > since
	return {"entries": world.chronicle.news.filter(is_new).map(_with_date.bind(world))}


static func _with_date(entry: Dictionary, world: RefCounted) -> Dictionary:
	return entry.merged({"date": world.calendar.date_text(entry["tick"])})


## The answer to the `inspect` message with id `re`. `mind` is from minds.gd.
static func villager_detail(
	world: RefCounted, re: String, villager_id: String, mind := {}
) -> Dictionary:
	var villager := world.entities.get(villager_id) as Villager
	if villager == null:
		return {"re": re, "found": false}
	var details := _current_state(villager, world)
	details["name"] = villager.name
	details["family"] = villager.family
	details["house"] = villager.house
	details["age"] = floori(villager.age)
	details["kin"] = Families.kin(villager, world)
	details["traits"] = villager.traits
	details["relationships"] = []
	for other: Villager in world.entities_of("villager"):
		if other != villager:
			var score: float = world.relationships.score(villager, other)
			details["relationships"].append({"villager_id": other.id, "score": score})
	details["trust"] = villager.trust
	details["fear"] = villager.fear
	var punished := Punishments.describe(villager, world)
	if not punished.is_empty():
		details["punished"] = punished
	if not villager.trade.is_empty():
		details["trade"] = Jobs.label(villager.trade)
		if world.routine != null:
			details["practice"] = world.routine.work.trades.practice_of(villager)
	var against: Array = world.feuds.texts(villager)
	if not against.is_empty():
		details["feuds"] = against
	var debts: Array = world.debts.texts(villager, world)
	if not debts.is_empty():
		details["debts"] = debts
	var wealth: String = world.wealth.word_for(villager, world)
	if not wealth.is_empty():
		details["wealth"] = wealth
	var belongings: Array = world.belongings.texts(villager)
	if not belongings.is_empty():
		details["belongings"] = belongings
	if not villager.treasures.is_empty():
		details["treasures"] = villager.treasures
	var guild: String = world.guilds.text(villager, world) if world.routine != null else ""
	if not guild.is_empty():
		details["guild"] = guild
	var study: Dictionary = world.studies.describe(villager, world)
	if not study.is_empty():
		details["study"] = study
	var known_for: String = world.reputation.text(villager, world)
	if not known_for.is_empty():
		details["reputation"] = known_for
	if not villager.habits.is_empty():
		details["habits"] = Habits.texts(villager, world)
	if villager.tool_uses > 0.0:
		details["tool"] = ceili(villager.tool_uses)
	for field: String in ["thought", "memories"]:
		if field in mind:
			details[field] = mind[field]
	if "reflection" in mind:
		details["reflection"] = mind["reflection"]["text"]
	return {"re": re, "found": true, "villager": details}


## A short line for a label, such as "sleeping", "walking to the food store",
## "wandering to the well" or "at the well".
static func activity_text(villager: Villager, world: RefCounted) -> String:
	var has_duty: bool = not villager.order.is_empty()
	has_duty = has_duty or villager.activity in [Work.WORK, Meals.FORAGE]
	if has_duty and not villager.is_listening:
		return _duty_text(villager, world)
	if villager.is_listening or villager.is_unwell or villager.activity in SPECIAL:
		return _special_text(villager, world)
	if villager.activity == "wander" and not villager.goals.is_empty():
		return _goal_text(villager, world)
	if villager.activity == "wander" and _company_of(villager, world) != null:
		return _following_text(villager, world)
	if villager.is_walking():
		return _walking_text(villager, world)
	return _standing_text(villager, world)


## For who's in bed, who's at a funeral or a wedding, and whom the god talks with.
static func _special_text(villager: Villager, world: RefCounted) -> String:
	if villager.is_listening:
		return "talking with the god"
	if villager.activity == "farewell":
		return "going out once more" if villager.is_walking() else "watching the evening"
	if villager.activity == WashedAshore.ACTIVITY:
		return "sorting what the sea washed up"
	if villager.activity in ["funeral", "wedding"]:
		var is_sad := villager.activity == "funeral"
		return _funeral_text(villager, world) if is_sad else _wedding_text(villager, world)
	if villager.is_walking() or villager.activity == "eat":
		return _walking_text(villager, world) if villager.is_walking() else "eating"
	return IN_BED[_health(villager)]


## The worst of what keeps them in bed.
static func _health(villager: Villager) -> String:
	if villager.is_starving:
		return "starving"
	if villager.is_ill:
		return "ill"
	return "injured" if villager.injured_until > 0 else "sick"


static func _funeral_text(villager: Villager, world: RefCounted) -> String:
	var names: Array = world.deaths.funeral_of(world, world.deaths.COMES_EARLY).map(
		func(one: Dictionary) -> String: return one["name"]
	)
	var whose := " and ".join(names)
	return "%s the funeral of %s" % ["going to" if villager.is_walking() else "at", whose]


static func _wedding_text(villager: Villager, world: RefCounted) -> String:
	var whose := []
	for pair: Array in world.courting.weddings(world, world.courting.COMES_EARLY):
		if villager in pair:
			var other: Villager = pair[1] if pair[0] == villager else pair[0]
			return "%s marry %s" % ["going to" if villager.is_walking() else "about to", other.name]
		whose.append("%s and %s" % [pair[0].name, pair[1].name])
	var where := "going to" if villager.is_walking() else "at"
	return "%s the wedding of %s" % [where, ", and of ".join(whose)]


static func _standing_text(villager: Villager, world: RefCounted) -> String:
	if world.eras.is_celebrating(villager, world):
		return "celebrating the new age"
	if villager.activity == "wander" and not villager.place.is_empty():
		return (
			"at home"
			if villager.place == villager.house
			else "at %s" % place_text(villager.place, world)
		)
	if villager.talk_partner in world.entities:
		return "talking to %s" % world.entities[villager.talk_partner].name
	return DOING_TEXT.get(villager.activity, villager.activity)


## Who they go along with: a parent, or the one they're courting. Null for nobody.
static func _company_of(villager: Villager, world: RefCounted) -> Villager:
	var guide := Families.guide_of(villager, world)
	return world.courting.date_of(villager, world) if guide == null else guide


## A child with nothing else to do goes where a parent goes, and a couple goes together.
static func _following_text(villager: Villager, world: RefCounted) -> String:
	var guide := _company_of(villager, world)
	if villager.is_walking():
		return "following %s" % guide.name
	if villager.place.is_empty() or villager.place != guide.place:
		return "looking for %s" % guide.name
	var where := "home" if villager.place == villager.house else place_text(villager.place, world)
	return "at %s with %s" % [where, guide.name]


static func _walking_text(villager: Villager, world: RefCounted) -> String:
	var verb := "wandering" if villager.activity == "wander" else "walking"
	if villager.destination == villager.house:
		return "%s home" % verb
	if villager.destination.is_empty():  # a spot and no place: a gift that lies there (powers.gd)
		return "fetching a gift"
	return "%s to %s" % [verb, place_text(villager.destination, world)]


## For example "walking to the well", then "spending time at the well".
static func _goal_text(villager: Villager, world: RefCounted) -> String:
	var goal: Dictionary = villager.goals[0]
	if goal["id"] == Gathering.GATHER:
		return _gathering_text(villager, goal, world)
	var other := world.entities.get(goal["target"]) as Villager
	if goal["is_reached"]:
		var target := place_text(goal["target"], world) if other == null else other.name
		return Goals.kind(goal["id"])["activity"].replace("{target}", target)
	if other != null:
		return "looking for %s" % other.name
	return "walking to %s" % place_text(goal["target"], world)


static func _duty_text(villager: Villager, world: RefCounted) -> String:
	if villager.order.is_empty():
		return _task_text(villager, world)
	var by_whom := "" if villager.order.get("is_own", false) else " (ordered)"
	return _order_text(villager, world) + by_whom


static func _task_text(villager: Villager, world: RefCounted) -> String:
	var task := villager.task
	var text := ""
	match task["id"]:
		Construction.BUILD:
			text = _building_text(villager, task, world)
		Crafting.CRAFT:
			text = _crafting_text(villager, task, world)
		Farming.FARM:
			text = _farming_text(villager, world)
		Animals.HERD:
			text = _herding_text(villager, world)
		Geese.GUARD:
			var guarding := "running to" if villager.is_walking() else "guarding"
			text = "%s %s against the geese" % [guarding, place_text(task["target"], world)]
		Rats.CLEAR:
			var doing := "going to clear" if villager.is_walking() else "clearing"
			text = "%s rats out of %s" % [doing, place_text(task["target"], world)]
		Thinking.THINK:
			text = _thinking_text(villager, world)
		Tools.FETCH:
			text = "fetching a tool from %s" % place_text(task["target"], world)
		_:
			text = _gathering_text(villager, task, world)
	return text


static func _order_text(villager: Villager, world: RefCounted) -> String:
	var target: String = villager.order["target"]
	if villager.order["id"] == "care_for" and not villager.is_walking():
		return "looking after %s" % world.entities[target].name
	if villager.order["id"] == Gathering.GATHER:
		return _gathering_text(villager, villager.order, world)
	if villager.order["id"] == Construction.BUILD:
		return _building_text(villager, villager.order, world)
	if target.is_empty():
		return "going home" if villager.is_walking() else "staying home"
	var other := world.entities.get(target) as Villager
	var where := place_text(target, world) if other == null else other.name
	if villager.is_walking():
		return "going to %s" % where
	return "waiting %s %s" % ["at" if other == null else "with", where]


## "going to the forest", then "gathering wood at the forest", then "carrying 4 logs to
## the food store".
static func _gathering_text(villager: Villager, task: Dictionary, world: RefCounted) -> String:
	var spot: Place = world.entities[task["target"]]
	if not villager.is_walking():
		if spot.wild == FISH:
			return "fishing"
		return "gathering %s at %s" % [spot.resource["item"], place_text(spot.id, world)]
	var where := place_text(villager.destination, world)
	if spot.wild == FISH and villager.destination == spot.id:
		return "going fishing"  # nobody says "going to the shoals of fish"
	if villager.destination == spot.id or villager.carrying.is_empty():
		return "going to %s" % where
	return "carrying %s to %s" % [_goods_text(villager), where]


## "going to the field", then "harvesting at the field", then "carrying 5 baskets of food to
## the food store".
static func _farming_text(villager: Villager, world: RefCounted) -> String:
	if not villager.is_walking():
		var field: Place = world.entities[villager.task["target"]]
		return "%s at %s" % [Farming.doing_text(field), place_text(field.id, world)]
	var where := place_text(villager.destination, world)
	if villager.carrying.is_empty():
		return "going to %s" % where
	return "carrying %s to %s" % [_goods_text(villager), where]


static func _describe_animal(animal: Animal) -> Dictionary:
	var known := {"id": animal.id, "kind": animal.species}
	known.merge({"x": animal.position.x, "z": animal.position.y})
	if animal.species == Animal.DOG:
		known.merge({"name": animal.name, "owner": animal.owner})
	return known


static func _herding_text(villager: Villager, world: RefCounted) -> String:
	if not villager.is_walking():
		return Animals.doing_text(world.entities[villager.task["target"]])
	var where := place_text(villager.destination, world)
	if villager.carrying.is_empty():
		return "going to %s" % where
	return "carrying %s to %s" % [_goods_text(villager), where]


static func _goods_text(villager: Villager) -> String:
	var goods := PackedStringArray()
	for item in villager.carrying:
		goods.append(Items.count_text(item, villager.carrying[item]))
	return " and ".join(goods)


## "fetching wood from the food store", then "carrying 4 logs to the storehouse", then
## "building the storehouse".
static func _building_text(villager: Villager, task: Dictionary, world: RefCounted) -> String:
	if not villager.is_walking():
		return "building %s" % place_text(task["target"], world)
	var where := place_text(villager.destination, world)
	if not villager.carrying.is_empty():
		return "carrying %s to %s" % [_goods_text(villager), where]
	if villager.destination == villager.reserved.get("place"):
		return "fetching %s from %s" % [villager.reserved["item"], where]
	return "going to build %s" % where


## "fetching wood from the food store", then "carrying 2 logs to the workshop", then
## "making tools at the workshop".
static func _crafting_text(villager: Villager, task: Dictionary, world: RefCounted) -> String:
	if not villager.is_walking():
		var item: String = Crafting.recipe(task["recipe"])["outputs"].keys()[0]
		return "making %s at %s" % [Items.plural(item), place_text(task["target"], world)]
	var where := place_text(villager.destination, world)
	if villager.destination == villager.reserved.get("place"):
		return "fetching %s from %s" % [villager.reserved["item"], where]
	if not villager.carrying.is_empty():
		return "carrying %s to %s" % [_goods_text(villager), where]
	return "going to %s" % where


## "going to the well", then "thinking by the well".
static func _thinking_text(villager: Villager, world: RefCounted) -> String:
	if villager.is_walking():
		return "going to %s" % place_text(villager.destination, world)
	var where := place_text(villager.task["target"], world)
	var watched: String = world.studies.spot_for(villager, world)
	if not watched.is_empty() and world.studies.is_at(villager, Studies.LOOK):
		return "watching %s closely" % where
	if world.studies.is_trying(villager):
		return "trying something out by %s" % where
	return "thinking by %s" % where


static func place_text(place_id: String, world: RefCounted) -> String:
	var place: Place = world.entities[place_id]
	return "the %s" % place.name_in_text()


static func _current_state(villager: Villager, world: RefCounted) -> Dictionary:
	var state := {
		"id": villager.id,
		"place": null if villager.place.is_empty() else villager.place,
		"activity": activity_text(villager, world),
		"needs": villager.needs,
	}
	if Jobs.exists(villager.job):
		state["job"] = Jobs.label(villager.job)
	if villager.is_unwell:
		state["health"] = _health(villager)
	var punished := Punishments.describe(villager, world)
	if not punished.is_empty():
		state["punished"] = punished["step"]
	var expecting: Dictionary = world.births.describe(villager)
	if not expecting.is_empty():
		state["expecting"] = expecting
	return state
