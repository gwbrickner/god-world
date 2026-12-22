extends RefCounted
## Tells the brain what villagers will remember (docs/contracts/sim-brain.md,
## memory_event). The lines are written here by rules. Only what a talk was about
## comes from the AI. Without a brain they're lost: nothing waits for one.

const BrainLink := preload("res://brain_link.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Courting := preload("res://courting.gd")
const Goals := preload("res://goals.gd")
const Happenings := preload("res://happenings.gd")
const Place := preload("res://place.gd")
const Pushback := preload("res://pushback.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")
const World := preload("res://world.gd")

const MAX_LINE := 160

## How an order was taken, if it wasn't simply obeyed.
const ORDER_KINDS := {Pushback.GRUDGING: "order_grudging", Pushback.REFUSE: "order_refused"}
const ORDER_ANSWERS := {Pushback.GRUDGING: "obeyed grudgingly", Pushback.REFUSE: "refused"}

## How the askers remember the god's answer to a request.
const REPLIES := {
	"yes": "The god said yes to %s",
	"no": "The god said no to %s",
	"build_it": "The god will make %s",
}

## How a couple remembers what happened between them. The first name is who asked or ended it.
const COURTSHIPS := {
	Courting.STARTED: "%s asked %s to court, and they're a couple now",
	Courting.GOT_ENGAGED: "%s proposed to %s, and they're engaged now",
	Courting.TURNED_DOWN: "%s asked %s to court and was turned down",
	Courting.PROPOSAL_DECLINED: "%s proposed to %s and was turned down",
	Courting.ENDED: "%s broke up with %s",
	Courting.FADED: "%s and %s broke up because they didn't get along anymore",
	Courting.FORBIDDEN: "The god forbade %s and %s to court",
	Courting.ALLOWED: "The god allowed %s and %s to court again",
}

var _brain: BrainLink
var _orders: Dictionary[String, Dictionary] = {}  # order id -> its content
var _events_sent := 0

## Keeps ids from being used again after a restart.
var _id_prefix := "ev-%d" % int(Time.get_unix_time_from_system())


func _init(world: World, brain: BrainLink) -> void:
	_brain = brain
	for order in Content.load_all("orders"):
		_orders[order["id"]] = order
	world.need_got_urgent.connect(_on_need_got_urgent)
	world.birthday.connect(_on_birthday)
	world.happened.connect(_on_happened)
	world.recovered.connect(_on_recovered)
	world.was_hurt.connect(_on_hurt)
	world.courtship.connect(_on_courtship)
	world.moved_in.connect(_on_moved_in)
	world.order_answered.connect(_on_order_answered)
	world.goal_reached.connect(_on_goal_reached)
	world.request_answered.connect(_on_request_answered)
	world.request_made.connect(_on_request_made)


## A talk that just ended, for remember_talk() to send now or later.
func describe_talk(world: World, a: Villager, b: Villager) -> Dictionary:
	var line := "%s and %s talked" % [Wording.name_of(a, world), Wording.name_of(b, world)]
	# One of them may have just set off.
	var place := b.place if a.place.is_empty() else a.place
	if not place.is_empty():
		line += " at %s" % Wording.place(place, world)
	return {"who": [a, b], "line": line, "place": place, "tick": world.tick}


## `talk` is from describe_talk(). `summary` is what it was about, if anyone knows.
func remember_talk(world: World, talk: Dictionary, summary: String) -> void:
	var more := {"where": talk["place"], "tick": talk["tick"], "them": talk["who"]}
	var who: Array = talk["who"].map(func(v: Villager) -> String: return v.id)
	if summary.is_empty():
		world.happenings.tell("small_talk", talk["line"], who, world, more)
	else:
		world.happenings.tell("talk", "%s: %s" % [talk["line"], summary], who, world, more)


## `heard` is from happenings.gd: how strongly -> the villagers who'll remember it like that.
func _on_happened(_world: World, one: Dictionary, memory: String, heard: Dictionary) -> void:
	var about: Array = one["villager_ids"].duplicate()
	for id: String in [one["where"], one.get("about", "")]:
		if not id.is_empty():
			about.append(id)
	for importance: float in heard:
		var ids: Array = heard[importance].map(func(v: Villager) -> String: return v.id)
		var others := about.filter(func(id: String) -> bool: return id not in ids)
		_send(memory, heard[importance], one["text"], others, one["tick"], importance)


func _on_need_got_urgent(world: World, villager: Villager, need: Dictionary) -> void:
	var name := Wording.name_of(villager, world)
	var fallback: String = "{name}'s %s got urgent" % need["id"]
	var line: String = need.get("urgent_memory", fallback).replace("{name}", name)
	world.happenings.tell("need", line, [villager.id], world)


func _on_order_answered(
	world: World, villager: Villager, order: Dictionary, outcome: String
) -> void:
	var name := Wording.name_of(villager, world)
	var task := Wording.task(order, _orders[order["id"]], world)
	var answer: String = ORDER_ANSWERS.get(outcome, "obeyed")
	var line := "The god told %s to %s, and %s %s" % [name, task, name, answer]
	var kind: String = ORDER_KINDS.get(outcome, "order")
	var more := {"cause": Happenings.GOD, "about": order["target"]}
	world.happenings.tell(kind, line, [villager.id], world, more)


## Everyone who asked for it or backed it remembers the answer.
func _on_request_answered(world: World, request: Dictionary, reply: String) -> void:
	var title: String = request["title"]
	if "building" in request:
		title = "the %s" % Construction.kind(request["building"])["label"]
	_tell_askers("answered", REPLIES[reply] % title, request, world)


## Without a `title` he had the work on it stopped, see orders.gd.
func _on_request_made(world: World, request: Dictionary, line: String) -> void:
	_tell_askers("made" if "title" in request else "stopped", line, request, world)


func _tell_askers(kind: String, line: String, request: Dictionary, world: World) -> void:
	var askers: Array = request["askers"].map(
		func(asker: Dictionary) -> String: return asker["villager_id"]
	)
	world.happenings.tell(kind, line, askers, world, {"cause": Happenings.GOD})


func _on_recovered(world: World, villager: Villager, carer: Villager) -> void:
	if carer == null:  # the god eased the illness, and nobody sat with them
		var alone := "%s was very ill and got better" % Wording.name_of(villager, world)
		var from_god := {"cause": Happenings.GOD}
		world.happenings.tell("recovered", alone, [villager.id], world, from_god)
		return
	var names := [Wording.name_of(carer, world), Wording.name_of(villager, world)]
	var line := "%s cared for %s, who was very ill and got better" % names
	var more := {"cause": carer.id}
	world.happenings.tell("recovered", line, [carer.id, villager.id], world, more)


func _on_courtship(world: World, a: Villager, b: Villager, event: String) -> void:
	var line: String = COURTSHIPS[event] % [Wording.name_of(a, world), Wording.name_of(b, world)]
	var kind := "turned_down"
	var more := {}
	if event in [Courting.FORBIDDEN, Courting.ALLOWED]:
		kind = "match_ruled"
		more["cause"] = Happenings.GOD
	elif event in [Courting.STARTED, Courting.GOT_ENGAGED]:
		kind = "courtship"  # so the news can tell (#295)
	world.happenings.tell(kind, line, [a.id, b.id], world, more)


func _on_moved_in(world: World, a: Villager, b: Villager, house: Place) -> void:
	var names := [Wording.name_of(a, world), Wording.name_of(b, world)]
	var line := "%s and %s moved in together at %s" % (names + [Wording.place(house.id, world)])
	world.happenings.tell("moved_in", line, [a.id, b.id], world, {"where": house.id})


func _on_birthday(world: World, villager: Villager) -> void:
	var name := Wording.name_of(villager, world)
	var line := "%s turned %d" % [name, floori(villager.age)]
	world.happenings.tell("birthday", line, [villager.id], world)
	if world.ageing.has_come_of_age(villager):
		world.happenings.tell("came_of_age", "%s came of age" % name, [villager.id], world)


## For them and their family.
func _on_hurt(world: World, villager: Villager) -> void:
	var line := "%s got hurt at work" % Wording.name_of(villager, world)
	world.happenings.tell("hurt", line, [villager.id], world, {"where": villager.place})


func _on_goal_reached(world: World, villager: Villager, goal: Dictionary) -> void:
	var target := Wording.target(goal["target"], world)
	var line: String = Goals.kind(goal["id"])["did_memory"]
	line = line.replace("{name}", Wording.name_of(villager, world)).replace("{target}", target)
	world.happenings.tell("did", line, [villager.id], world, {"about": goal["target"]})


func _send(
	kind: String, who: Array, line: String, related: Array, tick: int, importance: float
) -> void:
	if not _brain.is_open():
		return
	_events_sent += 1
	var body := {
		"event_id": "%s-%d" % [_id_prefix, _events_sent],
		"villager_ids": who.map(func(villager: Villager) -> String: return villager.id),
		"kind": kind,
		"text": line.left(MAX_LINE),
		"importance": importance,
	}
	if not related.is_empty():
		body["related_ids"] = related
	_brain.send("memory_event", body, tick)
