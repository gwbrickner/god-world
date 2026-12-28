extends RefCounted
## How a scholar works on one question over days (#733, decision 0069). First they go to where the
## trouble is and watch, and then they think about it there. The numbers are `scholars` in the
## config.

const Ageing := preload("res://ageing.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const LOOK := "look"
const THINK := "think"

## Without `scholars` in the config they think as before, all in one moment.
const USUAL := {"on": false, "days_to_look": 1, "bent_factor": 3.0}

## What they ask themselves, for each kind of need and wish. What they see is said with it.
const QUESTIONS := {
	"food": "How could there be more to eat?",
	"spoiling": "Why does the food rot?",
	"houses": "How can everybody have room to sleep?",
	"far_store": "Why does everything have to be carried so far?",
	"tools": "What would make the work easier?",
	"cold": "How do we stay warm with less wood?",
	"animals": "What do the animals need?",
	"beauty": "What would make the village pretty?",
	"children": "What could the children play with?",
	"dark": "How can one see after sunset?",
	"evenings": "What could we do together in the evenings?",
	"remembering": "How do we keep what happened from being forgotten?",
	"sick": "How could the sick get better sooner?",
	"water": "Does water have to be this much work?",
	"weather": "Where can one go when it rains?",
}

## What a scholar likes to think about: bent -> the kinds of needs and wishes (idea_book.gd).
const BENTS := {
	"plants": ["food", "spoiling"],
	"buildings": ["houses", "far_store", "cold", "tools", "weather"],
	"sick": ["sick", "water"],
	"stars": ["dark", "remembering"],
	"nicer": ["evenings", "beauty", "children", "animals"],
}
## By what their family works at, or else by the trait that stands out most.
const BY_TRADE := {
	"farmer": "plants",
	"gatherer": "plants",
	"builder": "buildings",
	"stonecutter": "buildings",
	"woodcutter": "buildings",
	"toolmaker": "buildings",
	"healer": "sick",
}

const CHILD_UNTIL := 12.0

## A question doesn't come back before so many others.
const REMEMBERS := 3
## Everybody cares about hunger and cold, so many times as much as about the rest.
const PRESSING := ["food", "cold"]
const PRESSING_FACTOR := 3.0

var is_on := false
## Villager id -> {kind, line, where, step, day, tried}.
var going := {}
## Villager id -> the kinds of their last questions, the newest last.
var _asked := {}
## Villager id -> their bent, for as long as they're a scholar.
var _bents := {}

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = USUAL.merged(config.get("scholars", {}), true)
	is_on = _rules["on"]


## Every morning each question goes on by a step.
func step(world: RefCounted) -> void:
	if not is_on or world.calendar.minute_of_day(world.tick) != world.calendar.MORNING_MINUTE:
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	for villager: Villager in world.entities_of("villager"):
		if villager.job == Jobs.scholar() and villager.id not in _bents:
			_bents[villager.id] = _find_bent(villager, world)
	for id: String in _bents.keys():
		var one := world.entities.get(id) as Villager
		if one == null or one.job != Jobs.scholar():
			_bents.erase(id)
			_asked.erase(id)
	for id: String in going.keys():
		var villager := world.entities.get(id) as Villager
		if villager == null or villager.job != Jobs.scholar():
			going.erase(id)
			continue
		var study: Dictionary = going[id]
		if today <= study["day"] or world.ageing.stays_home(villager):
			continue
		if study["step"] == LOOK and today - study["day"] >= int(_rules["days_to_look"]):
			study["step"] = THINK
			study["day"] = today
		elif study["step"] == THINK and world.requests.is_full():
			done(villager)  # an idea has no room now, so they go on to the next question


## Begins with a question: one of these {line, kind, where}, by luck and by their bent.
func begin(villager: Villager, questions: Array, world: RefCounted) -> void:
	var asked: Array = _asked.get(villager.id, [])
	var fresh := questions.filter(func(one: Dictionary) -> bool: return one["kind"] not in asked)
	questions = questions if fresh.is_empty() else fresh
	if questions.is_empty():
		return
	var bent := bent_of(villager, world)
	var weights := []
	var sum := 0.0
	for question: Dictionary in questions:
		var weight: float = question["share"]
		if question["kind"] in BENTS[bent]:
			weight *= _rules["bent_factor"]
		if question["kind"] in PRESSING:
			weight *= PRESSING_FACTOR
		weights.append(weight)
		sum += weight
	var luck := Ageing.roll(villager.id, "question %d" % world.tick, world) * sum
	var picked := 0
	while picked < questions.size() - 1 and luck >= weights[picked]:
		luck -= weights[picked]
		picked += 1
	var question: Dictionary = questions[picked]
	going[villager.id] = {
		"kind": question["kind"],
		"line": question["line"],
		"where": question["where"],
		"step": LOOK,
		"day": world.calendar.days_elapsed(world.tick),
		"tried": 0,
	}


func has_one(villager: Villager) -> bool:
	return villager.id in going


func is_at(villager: Villager, step_name: String) -> bool:
	return has_one(villager) and going[villager.id]["step"] == step_name


## They thought about it, whatever came of it. The next question begins with their next thought.
func done(villager: Villager) -> void:
	var asked: Array = _asked.get_or_add(villager.id, [])
	asked.append(going[villager.id]["kind"])
	if asked.size() > REMEMBERS:
		asked.pop_front()
	going.erase(villager.id)


## Where they are for it: where the trouble is, or "" for a quiet spot.
func spot_for(villager: Villager, world: RefCounted) -> String:
	if not is_on or not has_one(villager):
		return ""
	var study: Dictionary = going[villager.id]
	var there := world.entities.get(study["where"]) as Place
	if there == null or not there.is_built():
		return ""
	return there.id


## Where one can see what a question is about, or "" for a quiet spot.
static func where_for(kind: String, villager: Villager, world: RefCounted) -> String:
	var places: Array = world.entities_of("place").filter(
		func(place: Place) -> bool: return place.is_built() and not place.get("wild")
	)
	var is_it := func(_place: Place) -> bool: return false
	match kind:
		"food":
			is_it = func(place: Place) -> bool: return not place.grows.is_empty()
		"spoiling":
			is_it = func(place: Place) -> bool: return place.is_store
		"tools":
			is_it = func(place: Place) -> bool: return place.building == "workshop"
		"animals":
			is_it = func(place: Place) -> bool: return not place.herd.is_empty()
		"houses", "cold", "weather":
			is_it = func(place: Place) -> bool: return "sleep" in place.provides
		"sick", "children":
			var homes := {}
			for one: Villager in world.entities_of("villager"):
				var is_ill: bool = maxi(one.ill_until, one.sick_until) > world.tick
				if is_ill if kind == "sick" else one.age < CHILD_UNTIL:
					homes[one.house] = true
			is_it = func(place: Place) -> bool: return place.id in homes
	var spot := Place.nearest(places.filter(is_it), villager, world)
	return "" if spot == null else spot.id


## One of BENTS. It stays the same, whatever becomes of their parents.
func bent_of(villager: Villager, world: RefCounted) -> String:
	return _bents.get(villager.id, _find_bent(villager, world))


## By what they did before or their parents do, or else by their traits.
static func _find_bent(villager: Villager, world: RefCounted) -> String:
	for id: String in [villager.id] + Array(villager.parents):
		var one := world.entities.get(id) as Villager
		if one != null and BY_TRADE.has(one.trade):
			return BY_TRADE[one.trade]
	if villager.traits.get("kind", 0.5) >= 0.7:
		return "sick"
	var others := BENTS.keys()
	return others[int(Ageing.roll(villager.id, "bent", world) * others.size()) % others.size()]


## For their card and for talks, or {} for everybody else. Between two questions it's only `bent`.
func describe(villager: Villager, world: RefCounted) -> Dictionary:
	if not is_on or villager.job != Jobs.scholar():
		return {}
	var about := {"bent": bent_of(villager, world)}
	if has_one(villager):
		var study: Dictionary = going[villager.id]
		var question: String = QUESTIONS.get(study["kind"], study["line"])
		about.merge({"question": question, "step": study["step"], "tried": study["tried"]})
	return about


func save_state() -> Dictionary:
	if going.is_empty() and _asked.is_empty() and _bents.is_empty():
		return {}
	return {"asked": _asked, "bents": _bents, "going": going}


func load_state(saved: Dictionary) -> void:
	going = saved.get("going", {}).duplicate(true)
	_asked = saved.get("asked", {}).duplicate(true)
	_bents = saved.get("bents", {}).duplicate()
	for study: Dictionary in going.values():
		study["day"] = int(study["day"])
		study["tried"] = int(study["tried"])
