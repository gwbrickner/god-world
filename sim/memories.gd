extends RefCounted
## Tells the brain what villagers will remember (docs/contracts/sim-brain.md,
## memory_event). The lines are written here by rules. Only what a talk was about
## comes from the AI. Without a brain they're lost: nothing waits for one.

const Chronicle := preload("res://chronicle.gd")
const BrainLink := preload("res://brain_link.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Courting := preload("res://courting.gd")
const Deaths := preload("res://deaths.gd")
const Families := preload("res://families.gd")
const Goals := preload("res://goals.gd")
const Place := preload("res://place.gd")
const Pushback := preload("res://pushback.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")
const World := preload("res://world.gd")

const MAX_LINE := 160

## How an order was taken, if it wasn't simply obeyed.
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
var _importance: Dictionary
var _orders: Dictionary[String, Dictionary] = {}  # order id -> its content
var _events_sent := 0

## Keeps ids from being used again after a restart.
var _id_prefix := "ev-%d" % int(Time.get_unix_time_from_system())


## `importance` is memory_importance from content/config/world.json.
func _init(world: World, brain: BrainLink, importance: Dictionary) -> void:
	_brain = brain
	_importance = importance
	for order in Content.load_all("orders"):
		_orders[order["id"]] = order
	world.need_got_urgent.connect(_on_need_got_urgent)
	world.birthday.connect(_on_birthday)
	world.died.connect(_on_died)
	world.recovered.connect(_on_recovered)
	world.was_hurt.connect(_on_hurt)
	world.courtship.connect(_on_courtship)
	world.wedding.connect(_on_wedding)
	world.moved_in.connect(_on_moved_in)
	world.child_expected.connect(_on_child_expected)
	world.child_born.connect(_on_child_born)
	world.order_answered.connect(_on_order_answered)
	world.goal_reached.connect(_on_goal_reached)
	world.request_answered.connect(_on_request_answered)
	world.request_made.connect(_on_request_made)


## A talk that just ended, for remember_talk() to send now or later.
func describe_talk(world: World, a: Villager, b: Villager) -> Dictionary:
	var line := "%s and %s talked" % [Wording.name_of(a, world), Wording.name_of(b, world)]
	# One of them may have just set off.
	var place := b.place if a.place.is_empty() else a.place
	var related := [] if place.is_empty() else [place]
	if not place.is_empty():
		line += " at %s" % Wording.place(place, world)
	return {"who": [a, b], "line": line, "related": related, "tick": world.tick}


## `talk` is from describe_talk(). `summary` is what it was about, if anyone knows.
func remember_talk(world: World, talk: Dictionary, summary: String) -> void:
	var line: String = talk["line"]
	if not summary.is_empty():
		line += ": %s" % summary
		world.chronicle.add(talk["tick"], line)
	_send(world, "talk", talk["who"], line, talk["related"], talk["tick"])


func _on_need_got_urgent(world: World, villager: Villager, need: Dictionary) -> void:
	var name := Wording.name_of(villager, world)
	var fallback: String = "{name}'s %s got urgent" % need["id"]
	var line: String = need.get("urgent_memory", fallback).replace("{name}", name)
	_send(world, "need", [villager], line)


func _on_order_answered(
	world: World, villager: Villager, order: Dictionary, outcome: String
) -> void:
	var name := Wording.name_of(villager, world)
	var task := Wording.task(order, _orders[order["id"]], world)
	var answer: String = ORDER_ANSWERS.get(outcome, "obeyed")
	var target: String = order["target"]
	_send(
		world,
		"order",
		[villager],
		"The god told %s to %s, and %s %s" % [name, task, name, answer],
		[] if target.is_empty() else [target],
		world.tick,
		world.pushback.memory_importance(outcome, _importance["order"])
	)


## Everyone who asked for it or backed it remembers the answer.
func _on_request_answered(world: World, request: Dictionary, reply: String) -> void:
	var title: String = request["title"]
	if "building" in request:
		title = "the %s" % Construction.kind(request["building"])["label"]
	var line: String = REPLIES[reply] % title
	world.chronicle.add(world.tick, line)
	_tell_askers(world, request, line)


func _on_request_made(world: World, request: Dictionary, line: String) -> void:
	var askers: Array = request["askers"].map(
		func(asker: Dictionary) -> String: return asker["villager_id"]
	)
	if "title" in request:
		world.chronicle.keep(world.tick, Chronicle.MADE, line, askers)
	else:  # he had the work on it stopped, see orders.gd
		world.chronicle.add(world.tick, line)
	_tell_askers(world, request, line)


func _tell_askers(world: World, request: Dictionary, line: String) -> void:
	var askers := []
	for asker: Dictionary in request["askers"]:
		if asker["villager_id"] in world.entities:
			askers.append(world.entities[asker["villager_id"]])
	if not askers.is_empty():
		_send(world, "god", askers, line)


func _on_recovered(world: World, villager: Villager, carer: Villager) -> void:
	var names := [Wording.name_of(carer, world), Wording.name_of(villager, world)]
	var line := "%s cared for %s, who was very ill and got better" % names
	world.chronicle.add(world.tick, line)
	_send(world, "did", [carer, villager], line, [], world.tick, _importance["death"])


func _on_died(world: World, one: Dictionary, mourners: Array) -> void:
	var cause: String = Deaths.CAUSE_WORDS[one["cause"]]
	var line := "%s died of %s at %d" % [one["name"], cause, one["age"]]
	world.chronicle.keep(world.tick, Chronicle.DEATH, line, [one["id"]])
	if not mourners.is_empty():
		_send(world, "death", mourners, line)


func _on_courtship(world: World, a: Villager, b: Villager, event: String) -> void:
	var line: String = COURTSHIPS[event] % [Wording.name_of(a, world), Wording.name_of(b, world)]
	var is_from_god := event in [Courting.FORBIDDEN, Courting.ALLOWED]
	_send(world, "god" if is_from_god else "courtship", [a, b], line)
	if event in [Courting.STARTED, Courting.GOT_ENGAGED]:
		world.chronicle.add(world.tick, line)  # so the news can tell (#295)


func _on_wedding(world: World, a: Villager, b: Villager, guests: Array) -> void:
	var line := "%s and %s got married" % [Wording.name_of(a, world), Wording.name_of(b, world)]
	world.chronicle.keep(world.tick, Chronicle.WEDDING, line, [a.id, b.id])
	_send(world, "wedding", [a, b], line)
	if not guests.is_empty():
		_send(
			world, "wedding", guests, line, [a.id, b.id], world.tick, _importance["wedding_guest"]
		)


func _on_moved_in(world: World, a: Villager, b: Villager, house: Place) -> void:
	var names := [Wording.name_of(a, world), Wording.name_of(b, world)]
	var where := Wording.place(house.id, world)
	_send(world, "did", [a, b], "%s and %s moved in together at %s" % (names + [where]), [house.id])


## The whole village sees it.
func _on_child_expected(world: World, a: Villager, b: Villager) -> void:
	var names := [Wording.name_of(a, world), Wording.name_of(b, world)]
	var line := "%s and %s are expecting a child" % names
	world.chronicle.add(world.tick, line)
	_send_birth(world, _who_can_remember(world), line, [a.id, b.id], "birth_others")


func _on_child_born(world: World, child: Villager) -> void:
	var parents := Families.parents_of(child, world)
	var names := parents.map(func(p: Villager) -> String: return Wording.name_of(p, world))
	names.sort()
	var line := "%s was born" % child.name
	if not names.is_empty():
		line += " to %s" % " and ".join(names)
	world.chronicle.keep(world.tick, Chronicle.BIRTH, line, [child.id])
	var kin := Families.kin(child, world).map(
		func(one: Dictionary) -> String: return one["villager_id"]
	)
	var family := []
	var others := []
	for villager: Villager in _who_can_remember(world):
		(family if villager.id in kin else others).append(villager)
	_send_birth(world, family, line, [child.id], "birth")
	_send_birth(world, others, line, [child.id], "birth_others")


func _send_birth(world: World, who: Array, line: String, related: Array, how: String) -> void:
	if not who.is_empty():
		_send(world, "birth", who, line, related, world.tick, _importance[how])


func _who_can_remember(world: World) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return not world.ageing.is_small(villager)
	)


func _on_birthday(world: World, villager: Villager) -> void:
	var line := "%s turned %d" % [Wording.name_of(villager, world), floori(villager.age)]
	_send(world, "did", [villager], line)
	if world.ageing.has_come_of_age(villager):
		world.chronicle.add(world.tick, "%s came of age" % Wording.name_of(villager, world))


## For them and their family.
func _on_hurt(world: World, villager: Villager) -> void:
	var line := "%s got hurt at work" % Wording.name_of(villager, world)
	world.chronicle.add(world.tick, line)
	var kin := Families.kin(villager, world).map(
		func(one: Dictionary) -> String: return one["villager_id"]
	)
	var who := [villager]
	who += _who_can_remember(world).filter(func(v: Villager) -> bool: return v.id in kin)
	_send(world, "did", who, line, [villager.id], world.tick, _importance["injury"])


func _on_goal_reached(world: World, villager: Villager, goal: Dictionary) -> void:
	var target := Wording.target(goal["target"], world)
	var line: String = Goals.kind(goal["id"])["did_memory"]
	line = line.replace("{name}", Wording.name_of(villager, world)).replace("{target}", target)
	_send(world, "did", [villager], line, [goal["target"]])


## `tick` is when it happened, if that wasn't just now, and `importance` how much
## it matters, if that isn't what its kind usually does.
func _send(
	world: World,
	kind: String,
	who: Array,
	line: String,
	related := [],
	tick := -1,
	importance := -1.0
) -> void:
	if not _brain.is_open():
		return
	_events_sent += 1
	var body := {
		"event_id": "%s-%d" % [_id_prefix, _events_sent],
		"villager_ids": who.map(func(villager: Villager) -> String: return villager.id),
		"kind": kind,
		"text": line.left(MAX_LINE),
		"importance": _importance[kind] if importance < 0.0 else importance,
	}
	if not related.is_empty():
		body["related_ids"] = related
	_brain.send("memory_event", body, world.tick if tick < 0 else tick)
