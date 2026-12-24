extends RefCounted
## Hands Graeson's orders to villagers (decision 0020). Every order is checked
## first, since it was chosen by the AI. A villager it costs a lot thinks about it
## first (decision 0024, pushback.gd). The routine then sees each one through (see
## routine.gd).

const Ageing := preload("res://ageing.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Courting := preload("res://courting.gd")
const Families := preload("res://families.gd")
const Gathering := preload("res://gathering.gd")
const Jobs := preload("res://jobs.gd")
const Menu := preload("res://menu.gd")
const OrderReport := preload("res://order_report.gd")
const Messages := preload("res://client_messages.gd")
const Place := preload("res://place.gd")
const Pushback := preload("res://pushback.gd")
const SelfBuild := preload("res://self_build.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

const CARRY_ON := "carry_on"
const GO_HOME := "go_home"
const WORK_AS := "work_as"
const ANY_WORK := "any_work"

## The orders about someone's job. They cost nothing, so everyone just obeys, and
## they don't replace the order someone is carrying out.
const ABOUT_JOBS := [WORK_AS, ANY_WORK]

## The orders about two villagers. They're nobody's to carry out either.
const ABOUT_MATCHES := [Courting.FORBID, Courting.ALLOW]

## The orders about what villagers build by themselves (decision 0043). Nobody carries them out.
const ABOUT_BUILDING := [SelfBuild.CANCEL, SelfBuild.STOP, SelfBuild.ALLOW]

const FOR_ADULTS := [WORK_AS, ANY_WORK, Construction.BUILD]

## How close to stand to someone, in meters.
const BESIDE := 1.5

## The answers to an order that count. Bargaining comes with the request board.
const ANSWERS := [Pushback.COMPLY, Pushback.GRUDGING, Pushback.REFUSE]

## Each part of an order's cost, for the villager's thought.
const COST_WORDS := {
	"interrupts_eating_or_talking": "breaking off what you're doing",
	"interrupts_sleep": "being out of bed at night",
	"ignored_need_weight": "putting off what you need",
	"trip_weight": "a walk",
	"replaces_plan_goal": "dropping your own plan",
	"leaves_work": "leaving your work",
	"breaks_taboo": "going where nobody goes any more",
}

## The longest line a message can have.
const MAX_LINE := 160

## Asks villagers about orders that cost them. Without it everyone just obeys.
var thoughts: Thoughts

## Villager id -> the reports waiting for what they decide.
var _waiting: Dictionary[String, Array] = {}

var _kinds: Dictionary[String, Dictionary] = {}  # order id -> its content


## Takes the parsed content/orders/.
func _init(kinds := Content.load_all("orders")) -> void:
	for kind in kinds:
		_kinds[kind["id"]] = kind


## What villagers can be told to do right now, as a god_command's menu.
func menu(world: RefCounted) -> Array:
	var useless := SelfBuild.ALLOW if world.self_build.is_on else SelfBuild.STOP
	var kinds := _kinds.values().filter(
		func(kind: Dictionary) -> bool: return kind["id"] != useless
	)
	return Menu.entries(kinds, world, "", _is_possible.bind(world))


## Gives one order from a god_orders message to everyone in its scope. Returns
## why it can't be done, with nobody told, or "". `report` hears from those who
## think about it first.
func hand_out(order: Dictionary, world: RefCounted, report: OrderReport = null) -> String:
	var problem := _problem_with(order, world)
	if not problem.is_empty():
		return problem
	if order["action"] == Construction.BUILD:
		return _start_building(order, world, report)
	if order["action"] in ABOUT_MATCHES:
		_rule_on_match(order, world)
		return ""
	if order["action"] in ABOUT_BUILDING:
		_rule_on_building(order, world)
		return ""
	var carried := _as_carried(order)
	var stuck := PackedStringArray()
	for villager: Villager in _who_goes(order, world):
		if carried["id"] in ABOUT_JOBS:
			_change_job(carried.duplicate(), villager, world)
		elif not _tell(carried.duplicate(), villager, world, report):
			stuck.append(villager.name)
	if report != null and carried["id"] in ABOUT_JOBS and "all" in order["scope"]:
		for villager: Villager in world.entities_of("villager"):
			if not _is_worker(villager, world):
				report.non_workers.append(villager.id)
	return "" if stuck.is_empty() else "%s can't get there" % ", ".join(stuck)


## Everyone in the scope, but only one looks after someone who is ill: a healer if there is
## one, else someone of the family, else whoever is nearest, and those without another order first.
func _who_goes(order: Dictionary, world: RefCounted) -> Array:
	var able := _scope(order, world)
	if order["action"] != Ageing.CARE_FOR:
		return able
	var ill: Villager = world.entities[order["target"]]
	if Ageing.carer_of(ill, world) != null and "all" in order["scope"]:
		return []  # someone is there already
	var grown_up := able.filter(world.ageing.thinks_freely)
	var family := Families.adults_of(ill, world)
	var rank := func(villager: Villager) -> Array:
		var distance := villager.position.distance_to(ill.position)
		var is_healer := Jobs.kind_of(villager.trade) == Jobs.HEAL
		var is_busy := not villager.order.is_empty()
		return [is_busy, not is_healer, villager not in family, distance, villager.id]
	grown_up.sort_custom(func(a: Villager, b: Villager) -> bool: return rank.call(a) < rank.call(b))
	return grown_up.slice(0, 1)


## Puts up a site near where the order says, and has as many as can work there start on
## it: those without another order first, then builders by job, then whoever is closest.
func _start_building(order: Dictionary, world: RefCounted, report: OrderReport) -> String:
	var near: Place = null
	if order.get("near") != null:
		near = world.entities[order["near"]]
	var spot := Construction.find_site(order["target"], near, world)
	var building := Construction.kind(order["target"])
	if spot == Vector2.INF:
		var where := "" if near == null else " near %s" % Wording.place(near.id, world)
		return "there's no room for a %s%s" % [building["label"], where]
	var site := Construction.begin(order["target"], spot, world)
	var able := _scope(order, world)
	var rank := func(villager: Villager) -> Array:
		var distance := villager.position.distance_to(site.position)
		var is_busy := not villager.order.is_empty()
		return [is_busy, villager.job != Jobs.builder(), distance, villager.id]
	able.sort_custom(func(a: Villager, b: Villager) -> bool: return rank.call(a) < rank.call(b))
	for villager: Villager in able.slice(0, int(building["workers"])):
		var carried := {"id": Construction.BUILD, "target": site.id, "until_tick": 0}
		_tell(carried, villager, world, report)
	return ""


## Has everyone who was thinking about an order when the world was saved obey it:
## their answer won't come anymore.
func resume(world: RefCounted) -> void:
	for villager: Villager in world.entities_of("villager"):
		var order := villager.considering
		villager.considering = {}
		if not order.is_empty():
			_settle_on(order, villager, world, Pushback.JUST_OBEYED)


## Whether a villager's order is one that could have come from the menu.
func is_valid(villager: Villager, world: RefCounted) -> bool:
	var id: String = villager.order.get("id", "")
	if id not in _kinds or id == CARRY_ON or id in ABOUT_JOBS + ABOUT_MATCHES + ABOUT_BUILDING:
		return false
	var target: String = villager.order["target"]
	if id == Construction.BUILD:
		return target in world.entities and not world.entities[target].building.is_empty()
	if _kinds[id]["target"] == "none":
		return target.is_empty()
	if target not in world.entities or world.entities[target].kind != _kinds[id]["target"]:
		return false
	return id != Gathering.GATHER or Gathering.is_spot(world.entities[target])


## Whether an order of this kind can be about this place or villager right now.
func _is_possible(kind: Dictionary, target: RefCounted, world: RefCounted) -> bool:
	if kind["id"] == Ageing.CARE_FOR:
		return target.ill_until > 0 and not world.farewells.has(target.id)
	if kind["id"] == Courting.ALLOW:
		return world.courting.has_forbidden_match(target)
	return kind["id"] != Gathering.GATHER or Gathering.problem_with(target, world).is_empty()


func _problem_with(order: Dictionary, world: RefCounted) -> String:
	var id: String = order["action"]
	if id not in _kinds:
		return "there's no order called %s" % id
	var problem := ""
	if id == Construction.BUILD:
		problem = Construction.problem_with(order["target"], order.get("near"), world)
	elif id == SelfBuild.CANCEL:
		var sites := Construction.sites(world).map(func(site: Place) -> String: return site.id)
		problem = "" if order["target"] in sites else "nobody is building that"
	else:
		problem = _problem_with_target(id, order["target"], world)
	if problem.is_empty() and "until_tick" in order:
		if not _kinds[id]["can_wait"]:
			problem = "%s can't have an end time" % id
		elif order["until_tick"] <= world.tick:
			problem = "its end time has already passed"
	if problem.is_empty() and id not in ABOUT_BUILDING:
		problem = _problem_with_scope(order, world)
	return problem


func _problem_with_target(id: String, target_id: Variant, world: RefCounted) -> String:
	var kind: String = _kinds[id]["target"]
	if kind == "none":
		if target_id != null:
			return "%s takes no target" % id
		return (
			""
			if id in [CARRY_ON, GO_HOME, ANY_WORK] + ABOUT_BUILDING
			else "villagers can't do %s yet" % id
		)
	if kind == "job":
		return "" if target_id != null and Jobs.exists(target_id) else "%s needs a job" % id
	var target: RefCounted = null if target_id == null else world.entities.get(target_id)
	var is_site: bool = target is Place and not target.is_built()
	if target == null or target.kind != kind or is_site:
		return "%s needs a %s to go to" % [id, kind]
	if id == Ageing.CARE_FOR and not _is_possible({"id": id}, target, world):
		var is_too_late: bool = world.farewells.has(target.id)
		return ("nobody can help %s any more" if is_too_late else "%s isn't ill") % target.name
	return Gathering.problem_with(target as Place, world) if id == Gathering.GATHER else ""


func _problem_with_scope(order: Dictionary, world: RefCounted) -> String:
	if order["action"] in ABOUT_MATCHES:
		return _problem_with_match(order, world)
	for villager_id: String in order["scope"].get("villagers", []):
		if villager_id not in world.entities or world.entities[villager_id].kind != "villager":
			return "nobody here is called %s" % villager_id
		if villager_id == order["target"]:
			return "%s can't go to themselves" % world.entities[villager_id].name
		if world.ageing.stays_home(world.entities[villager_id]):
			return _why_at_home(world.entities[villager_id])
		if order["action"] in FOR_ADULTS and not _is_worker(world.entities[villager_id], world):
			return "only adults work, and %s isn't one" % world.entities[villager_id].name
	return ""


## It takes one villager in the scope, and the other as the target.
func _problem_with_match(order: Dictionary, world: RefCounted) -> String:
	var ids: Array = order["scope"].get("villagers", [])
	if ids.size() != 1:
		return "say which one villager it's about"
	var villager := world.entities.get(ids[0]) as Villager
	if villager == null:
		return "nobody here is called %s" % ids[0]
	if ids[0] == order["target"]:
		return "it takes two different villagers"
	var other: Villager = world.entities[order["target"]]
	return world.courting.problem_with(order["action"], villager, other, world)


func _rule_on_match(order: Dictionary, world: RefCounted) -> void:
	var villager: Villager = world.entities[order["scope"]["villagers"][0]]
	var other: Villager = world.entities[order["target"]]
	if order["action"] == Courting.FORBID:
		world.courting.forbid(villager, other, world)
	else:
		world.courting.allow(villager, other, world)


func _rule_on_building(order: Dictionary, world: RefCounted) -> void:
	if order["action"] != SelfBuild.CANCEL:
		world.self_build.is_on = order["action"] == SelfBuild.ALLOW
		return
	for villager: Villager in world.entities_of("villager"):
		if villager.considering.get("target") == order["target"]:
			_decided(villager.id, "")
			villager.considering = {}
	var site: Place = world.entities[order["target"]]
	world.self_build.stop(site.building, world)
	world.mistakes.stopped(site, Construction.progress(site), world)
	var askers: Array = site.project.get("askers", [])
	if askers.is_empty():
		var line := "Work on the %s was stopped" % site.label
		world.happenings.tell("stopped", line, [], world, {"cause": "god"})
	else:  # he granted it, so whoever asked for it remembers this too
		var line := "The god had the work on the %s stopped" % site.label
		world.request_made.emit(world, {"askers": askers}, line)
	Construction.cancel(site, world)


func _why_at_home(villager: Villager) -> String:
	if villager.injured_until > 0 and not villager.is_ill:
		return "%s is hurt and has to rest" % villager.name
	var is_in_bed := villager.is_ill or villager.sick_until > 0
	return "%s is too %s for that" % [villager.name, "ill" if is_in_bed else "small"]


func _is_worker(villager: Villager, world: RefCounted) -> bool:
	return world.routine != null and world.routine.work.is_worker(villager)


func _scope(order: Dictionary, world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool:
			var is_included: bool = villager.id in order["scope"].get("villagers", [villager.id])
			if world.ageing.stays_home(villager):
				return false
			if order["action"] in FOR_ADULTS and not _is_worker(villager, world):
				return false
			return is_included and villager.id != order["target"]
	)


## The order as a villager carries it, from one in a god_orders message.
func _as_carried(order: Dictionary) -> Dictionary:
	return {
		"id": order["action"],
		"target": "" if order["target"] == null else order["target"],
		"until_tick": int(order.get("until_tick", 0)),
	}


func _change_job(order: Dictionary, villager: Villager, world: RefCounted) -> void:
	world.routine.work.set_job(villager, order["target"])
	villager.set_trust(world.pushback.trust_after(villager, Pushback.JUST_OBEYED))
	world.order_answered.emit(world, villager, order, Pushback.JUST_OBEYED)


## Has them think about it if it costs them enough and there's a brain to ask, and
## has them do it otherwise. Replaces any older order, also one they're still
## thinking about. Returns false, changing nothing, if they can't get there.
func _tell(order: Dictionary, villager: Villager, world: RefCounted, report: OrderReport) -> bool:
	if order == villager.considering:
		_wait_for(villager, report)
		return true  # said again while they think
	if _is_costly(order, villager, world) and _ask(order, villager, world):
		_decided(villager.id, "")
		villager.considering = order
		villager.reserved = {}
		_wait_for(villager, report)
		return true
	var before := villager.considering
	villager.considering = {}
	if _carry_out(order, villager, world, Pushback.JUST_OBEYED):
		_decided(villager.id, "")
		return true
	villager.considering = before
	return false


func _wait_for(villager: Villager, report: OrderReport) -> void:
	if report != null:
		report.thinking += 1
		_waiting.get_or_add(villager.id, []).append(report)


## Tells whoever waits for them. `outcome` is "" if the order came to nothing.
func _decided(villager_id: String, outcome: String, problem := "") -> void:
	var reports: Array = _waiting.get(villager_id, [])
	_waiting.erase(villager_id)
	for report: OrderReport in reports:
		if not problem.is_empty():
			report.problems.append(problem)
		report.decide(villager_id, outcome)


func _is_costly(order: Dictionary, villager: Villager, world: RefCounted) -> bool:
	if thoughts == null or order["id"] == CARRY_ON or not world.ageing.thinks_freely(villager):
		return false
	var costs := _costs(order, villager, world)
	return world.pushback.needs_thought(villager, costs)


## {} if they can't get there, since then there's nothing to think about.
func _costs(order: Dictionary, villager: Villager, world: RefCounted) -> Dictionary:
	villager.settle(world)
	var goes_to := _destination(order, villager, world)
	var meters := 0.0
	if goes_to not in world.entities:
		return {}
	if goes_to != villager.place:
		var spot: Vector2 = world.free_spot_at(goes_to, villager.position, villager)
		var path: PackedVector2Array = world.find_path(villager.position, spot)
		if path.is_empty():
			return {}
		var from := villager.position
		for point in path:
			meters += from.distance_to(point)
			from = point
	var costs: Dictionary = world.pushback.costs(villager, order, goes_to, meters, world)
	var uneasy: float = world.taboos.order_cost(goes_to, world)
	if uneasy > 0.0:
		costs["breaks_taboo"] = uneasy
	return costs


## The place an order leads to. "" if that's nowhere in particular.
func _destination(order: Dictionary, villager: Villager, world: RefCounted) -> String:
	if order["id"] == GO_HOME:
		return villager.house
	var other := world.entities[order["target"]] as Villager
	if other == null:
		return order["target"]
	return other.destination if other.is_walking() else other.place


func _ask(order: Dictionary, villager: Villager, world: RefCounted) -> bool:
	var kind := _kinds[order["id"]]
	var targets := [] if order["target"].is_empty() else [world.entities[order["target"]]]
	var asked := {
		"scope": {"villagers": [villager.id]},
		"action": order["id"],
		"target": null if targets.is_empty() else order["target"],
	}
	if order["id"] == Construction.BUILD:
		asked["target"] = world.entities[order["target"]].building
		asked["near"] = null  # it has its spot already
	if order["until_tick"] > 0:
		asked["until_tick"] = order["until_tick"]
	var trigger := {"kind": "command", "order": asked, "detail": _detail(order, villager, world)}
	var on_answer := _on_answer.bind(villager.id, order)
	return thoughts.ask(world, villager, trigger, [Menu.entry(kind, targets)], on_answer, [])


## What they're told to do and what that costs them, the worst first.
func _detail(order: Dictionary, villager: Villager, world: RefCounted) -> String:
	var costs := _costs(order, villager, world)
	var parts := costs.keys()
	parts.sort_custom(func(a: String, b: String) -> bool: return costs[a] > costs[b])
	var words := parts.map(func(part: String) -> String: return COST_WORDS[part])
	var line := (
		"%s. That means %s" % [Wording.task(order, _kinds[order["id"]], world), " and ".join(words)]
	)
	return line.left(MAX_LINE)


## They comply without a usable answer. An order that something else has replaced
## in the meantime, or that's over by now, is forgotten.
func _on_answer(
	world: RefCounted, body: Dictionary, villager_id: String, order: Dictionary
) -> void:
	var villager := world.entities.get(villager_id) as Villager
	if villager == null:
		_decided(villager_id, "")
		return
	if villager.considering != order:
		return
	villager.considering = {}
	var outcome := Pushback.JUST_OBEYED
	if body["status"] == "ok" and body.get("response") in ANSWERS:
		outcome = body["response"]
	_settle_on(order, villager, world, outcome)


func _settle_on(order: Dictionary, villager: Villager, world: RefCounted, outcome: String) -> void:
	var is_over: bool = order["until_tick"] > 0 and order["until_tick"] <= world.tick
	var is_target_gone: bool = (
		not order["target"].is_empty() and order["target"] not in world.entities
	)
	if is_over or is_target_gone or world.ageing.stays_home(villager):
		_decided(villager.id, "")
		return
	if outcome == Pushback.REFUSE:
		_answered(order, villager, world, outcome)
	elif not _carry_out(order, villager, world, outcome):
		_decided(villager.id, "", "%s can't get there anymore" % villager.name)
		return
	_decided(villager.id, outcome)


func _answered(order: Dictionary, villager: Villager, world: RefCounted, outcome: String) -> void:
	villager.reserved = {}  # whatever they were fetching, somebody else can have it
	villager.set_trust(world.pushback.trust_after(villager, outcome))
	world.order_answered.emit(world, villager, order, outcome)
	var target := str(order["target"])
	if outcome != Pushback.REFUSE and world.taboos.is_taboo(target, world):
		var name := villager.name.get_slice(" ", 0)
		var where: String = Messages.place_text(target, world)
		var line := "%s went to %s for the god, and was uneasy about it" % [name, where]
		world.happenings.tell("uneasy", line, [villager.id], world, {"about": target})


## Replaces any older order. Returns false, changing nothing, if they can't get
## there.
func _carry_out(order: Dictionary, villager: Villager, world: RefCounted, outcome: String) -> bool:
	var id: String = order["id"]
	if id == CARRY_ON:
		if not villager.order.is_empty():
			villager.order = {}
			villager.activity = "idle"
			villager.set_pace(1.0, world)
			_answered(order, villager, world, outcome)
		return true
	# They set off from where they really are, on the way somewhere or not.
	var old_pace := villager.pace
	villager.set_pace(world.pushback.pace(outcome), world)
	var can_go := false
	if id == GO_HOME:
		can_go = villager.house in world.entities and villager.walk_to(villager.house, world)
	elif _kinds[id]["target"] == "villager":
		var other: Villager = world.entities[order["target"]]
		other.settle(world)
		can_go = villager.walk_beside(other, BESIDE, world)
		if can_go:
			world.feuds.made_peace(villager, other)  # the god brought them together (#339)
	else:
		if id == Gathering.GATHER:
			world.carts.take(villager, world.entities[order["target"]], world)
		can_go = villager.walk_to(order["target"], world)
	if not can_go:
		villager.set_pace(old_pace, world)
		return false
	if not villager.is_walking():
		villager.set_pace(1.0, world)  # there already
	villager.leave_talk(world)
	villager.linger_until = 0
	villager.activity = id
	villager.order = order
	if id == Construction.BUILD and not villager.has_fixed_job:
		villager.job = Jobs.builder()  # so that they go on with it at work
		villager.job_day = world.calendar.days_elapsed(world.tick)
	villager.task = {}
	_answered(order, villager, world, outcome)
	return true
