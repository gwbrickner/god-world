extends RefCounted
## How a scholar works on one question over days (#733, decision 0069). First they go to where the
## trouble is and watch, then they think about it there, and then they try something small, which
## can fail. After that they think again. What worked they show the others by the well in the
## evening, and only then does it help with a skill or go up on the board. The numbers are
## `scholars` in the config.

const Ageing := preload("res://ageing.gd")
const Jobs := preload("res://jobs.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const LOOK := "look"
const THINK := "think"
const TRY := "try"
const TELL := "tell"

## Without `scholars` in the config they think as before, all in one moment.
const USUAL := {
	"on": false,
	"days_to_look": 1,
	"bent_factor": 3.0,
	"tries": 3,
	"try_works": 0.5,
	"costs": {"wood": 2, "fibre": 2},
}

## Practice as a scholar makes a try work more often, up to so much more.
const PRACTICE_HELPS := 0.3
## The village has plenty of something with so many times what a try takes.
const PLENTY := 5
## Whoever stands this close to them in the evening is shown it, in metres.
const SEES := 8.0
const LOOKS_EVERY := 10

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

const MAX_LINE := 160
const CHILD_UNTIL := 12.0

## A question doesn't come back before so many others.
const REMEMBERS := 3
## Everybody cares about hunger and cold, so many times as much as about the rest.
const PRESSING := ["food", "cold"]
const PRESSING_FACTOR := 3.0

var is_on := false
## Villager id -> {kind, line, where, step, day, tried}. `asked` is there while they think, `fails`
## has what came of the tries, and since they have one, `idea` and `steps` are what they thought of
## and what it can grow out of. `with` is what a try took, `seen` how many were shown it, and
## `waits` whether it still needs room on the board.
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
	if not is_on:
		return
	if world.tick % LOOKS_EVERY == 0:
		_count_who_sees(world)
	if world.calendar.minute_of_day(world.tick) != world.calendar.MORNING_MINUTE:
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
		match study["step"]:
			LOOK:
				if today - study["day"] >= int(_rules["days_to_look"]):
					_go_on(study, THINK, today)
			THINK:
				study.erase("asked")  # no answer came, so they think about it once more
			TRY:
				_try(villager, study, today, world)
			TELL:
				if "waits" not in study:
					_told(villager, study, world)
				_hand_over(villager, study, world)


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


static func _go_on(study: Dictionary, step_name: String, today: int) -> void:
	study["step"] = step_name
	study["day"] = today


## What they came up with, and what it can grow out of. They try it from the next morning on.
func thought_of(villager: Villager, idea: Dictionary, steps: Array, world: RefCounted) -> void:
	var study: Dictionary = going[villager.id]
	study.merge({"idea": idea, "steps": steps}, true)
	_go_on(study, TRY, world.calendar.days_elapsed(world.tick))


## The first morning takes a few things from a store, and the next one shows whether it worked.
## While there's plenty of nothing, they wait.
func _try(villager: Villager, study: Dictionary, today: int, world: RefCounted) -> void:
	if "with" not in study:
		var item := _use_some(world)
		if not item.is_empty():
			study["with"] = item
			study["day"] = today
		return
	var works: float = _rules["try_works"]
	works += PRACTICE_HELPS * world.routine.work.trades.practice_of(villager)
	if Ageing.roll(villager.id, "try %d" % world.tick, world) < works:
		study["seen"] = 0
		_go_on(study, TELL, today)
		return
	study["tried"] += 1
	var title: String = study["idea"]["title"]
	var fails: Array = study.get_or_add("fails", [])
	fails.append(("Tried %s with %s, and it didn't work" % [title, study["with"]]).left(MAX_LINE))
	if study["tried"] == 1:  # the news has it once
		var what := [villager.name.get_slice(" ", 0), title, study["with"]]
		var line := "%s tried %s with %s, and it didn't work" % what
		world.happenings.tell("study", line, [villager.id], world, {"where": study["where"]})
	for key: String in ["with", "idea", "steps", "asked"]:
		study.erase(key)
	_go_on(study, THINK, today)
	if study["tried"] >= int(_rules["tries"]):
		done(villager)


## Takes what a try needs from the first store with plenty of it. "" if there's plenty of nothing.
func _use_some(world: RefCounted) -> String:
	for item: String in _rules["costs"]:
		var count := int(_rules["costs"][item])
		for store: Place in world.entities_of("place"):
			if store.is_store and store.stock.get(item, 0) >= count * PLENTY:
				world.stores.use(store, item, count)
				return item
	return ""


## Whoever shows something that worked by the well this evening, or null.
func teller(world: RefCounted) -> Villager:
	for id: String in going:
		var one := world.entities.get(id) as Villager
		if one == null or going[id]["step"] != TELL or "waits" in going[id]:
			continue
		if not world.ageing.stays_home(one):
			return one
	return null


func _count_who_sees(world: RefCounted) -> void:
	if not world.evenings.is_evening(world):
		return
	var one := teller(world)
	if one == null or one.is_walking():
		return
	var near: Array = world.entities_of("villager").filter(
		func(other: Villager) -> bool:
			return other != one and other.position.distance_to(one.position) <= SEES
	)
	going[one.id]["seen"] = maxi(going[one.id]["seen"], near.size())


## The morning after they showed it. Now it helps with a skill, or it's for the god (ideas.gd).
func _told(villager: Villager, study: Dictionary, world: RefCounted) -> void:
	var count: int = study["seen"]
	var whom := "the others" if count < 2 else "%d people by the well" % count
	var what := [villager.name.get_slice(" ", 0), whom, study["idea"]["title"]]
	var line := "%s showed %s what works: %s" % what
	world.happenings.tell("study", line, [villager.id], world, {"where": study["where"]})


## What worked helps with a skill or a building now, or goes on the board (ideas.gd). Without room
## there, it waits with them, and only then comes a new question.
func _hand_over(villager: Villager, study: Dictionary, world: RefCounted) -> void:
	study["waits"] = false
	world.study_worked.emit(world, villager, study)
	if not study["waits"]:
		done(villager)


## Whether they're at it with their hands right now.
func is_trying(villager: Villager) -> bool:
	return is_at(villager, TRY) and "with" in going[villager.id]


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
	if there == null or not there.is_built() or study["step"] == TELL:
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
		if "seen" in study:
			study["seen"] = int(study["seen"])
