extends RefCounted
## How a scholar works on one question over days (#733, decision 0069). First they go to where the
## trouble is and look, then they think about it, then they try something small, which can fail. When
## it worked they tell the others, and only then does it help with a skill or go up on the board.
## The numbers are `scholars` in the config.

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
	"tries": 3,
	"try_works": 0.5,
	"bent_factor": 3.0,
	"costs": {"wood": 2, "fibre": 2},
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

## Practice as a scholar makes a try work more often, up to so much.
const PRACTICE_HELPS := 0.3

var is_on := false
## Villager id -> {kind, line, where, step, day, tried, bent}, and since the thought `idea` and
## `steps`, what they came up with.
var going := {}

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
			TRY:
				_end_the_try(villager, study, today, world)
			TELL:
				going.erase(id)


## Begins with a question: one of these {line, kind, where}, by luck and by their bent.
func begin(villager: Villager, questions: Array, world: RefCounted) -> void:
	if questions.is_empty():
		return
	var bent := bent_of(villager, world)
	var weights := []
	var sum := 0.0
	for question: Dictionary in questions:
		var weight: float = question["share"]
		if question["kind"] in BENTS[bent]:
			weight *= _rules["bent_factor"]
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
		"bent": bent,
	}


func has_one(villager: Villager) -> bool:
	return villager.id in going


func is_at(villager: Villager, step_name: String) -> bool:
	return has_one(villager) and going[villager.id]["step"] == step_name


## They thought of something, and try it from the next morning on. With nothing they give it up.
func thought_of(villager: Villager, idea: Variant, steps: Array, world: RefCounted) -> void:
	if idea == null:
		going.erase(villager.id)
		return
	var study: Dictionary = going[villager.id]
	study["idea"] = idea
	study["steps"] = steps
	_go_on(study, TRY, world.calendar.days_elapsed(world.tick))


## Where they are for it: where the trouble is, or "" for a quiet spot.
func spot_for(villager: Villager, world: RefCounted) -> String:
	if not is_on or not has_one(villager):
		return ""
	var study: Dictionary = going[villager.id]
	var there := world.entities.get(study["where"]) as Place
	if study["step"] == TELL or there == null or not there.is_built():
		return ""
	return there.id


## One of BENTS. It goes by what they did before or their parents do, or else by their traits.
static func bent_of(villager: Villager, world: RefCounted) -> String:
	for id: String in [villager.id] + Array(villager.parents):
		var one := world.entities.get(id) as Villager
		if one != null and BY_TRADE.has(one.trade):
			return BY_TRADE[one.trade]
	if villager.traits.get("kind", 0.5) >= 0.7:
		return "sick"
	var others := BENTS.keys()
	return others[int(Ageing.roll(villager.id, "bent", world) * others.size()) % others.size()]


static func _go_on(study: Dictionary, step_name: String, today: int) -> void:
	study["step"] = step_name
	study["day"] = today


func _end_the_try(villager: Villager, study: Dictionary, today: int, world: RefCounted) -> void:
	var item := _use_up(villager, world)
	study["tried"] += 1
	var works: float = _rules["try_works"]
	works += PRACTICE_HELPS * world.routine.work.trades.practice_of(villager)
	var name := villager.name.get_slice(" ", 0)
	var title: String = study["idea"]["title"]
	var about := {"where": study["where"]}
	if Ageing.roll(villager.id, "try %d" % world.tick, world) < works:
		_go_on(study, TELL, today)
		var line := "%s tried %s, and showed the others that it works" % [name, title]
		world.happenings.tell("study", line, [villager.id], world, about)
		world.study_done.emit(world, villager, study)
		return
	study["day"] = today
	if study["tried"] == 1:
		var with := "" if item.is_empty() else " with %s" % item
		var line := "%s tried %s%s, and it didn't work" % [name, title, with]
		world.happenings.tell("study", line, [villager.id], world, about)
	if study["tried"] >= int(_rules["tries"]):
		going.erase(villager.id)


## A few things from the nearest store that has them all. "" if there's nothing to spare, and then
## they try with what lies around.
func _use_up(villager: Villager, world: RefCounted) -> String:
	for item: String in _rules["costs"]:
		var count := int(_rules["costs"][item])
		for store: Place in world.stores.all(world):
			if store.stock.get(item, 0) >= count * 5:
				world.stores.use(store, item, count)
				return item
	return ""


## For their card and for talks, or {}.
func describe(villager: Villager) -> Dictionary:
	if not has_one(villager):
		return {}
	var study: Dictionary = going[villager.id]
	return {
		"question": study["line"],
		"step": study["step"],
		"tried": study["tried"],
		"bent": study["bent"],
	}


func save_state() -> Dictionary:
	return {"going": going}


func load_state(saved: Dictionary) -> void:
	going = saved.get("going", {}).duplicate(true)
	for study: Dictionary in going.values():
		study["day"] = int(study["day"])
		study["tried"] = int(study["tried"])
