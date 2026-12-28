extends RefCounted
## Asks the brain for villagers' thoughts (docs/contracts/sim-brain.md,
## thought_request), and passes each answer on to whoever asked. Everyone who asked
## gets one answer: if the brain goes away, it's "dropped".

const BrainLink := preload("res://brain_link.gd")
const Families := preload("res://families.gd")
const Habits := preload("res://habits.gd")
const Items := preload("res://items.gd")
const Jobs := preload("res://jobs.gd")
const Messages := preload("res://client_messages.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

## The most others a request can list.
const MAX_OTHERS := 12

var _brain: BrainLink
var _config: Dictionary
var _waiting: Dictionary[String, Callable] = {}  # request id -> who asked, with the world
var _requests_sent := 0

## Keeps ids from being used again after a restart.
var _id_prefix := "tr-%d" % int(Time.get_unix_time_from_system())


## `config` is content/config/world.json.
func _init(brain: BrainLink, config: Dictionary) -> void:
	_brain = brain
	_config = config
	brain.received.connect(_on_brain_message)
	# Not a lambda: that would keep this and the brain alive forever.
	brain.lost.connect(_on_brain_lost)


## `others` are the villagers it's about, or who matter for it. `on_answer` gets
## the world and the action_response, whatever its status. `extra` is anything else
## the request has. It can't be a lambda
## that uses its own object, for the same reason as above. Without a brain
## it does nothing and returns false.
func ask(
	world: World,
	villager: Villager,
	trigger: Dictionary,
	menu: Array,
	on_answer: Callable,
	others: Array,
	extra := {}
) -> bool:
	var body := {"villager": _describe(villager, world), "menu": menu}
	body.merge(extra)
	if not others.is_empty():
		var listed := _most_important(others, villager, world)
		var with_needs: bool = trigger["kind"] == "meeting"
		body["others"] = listed.map(_describe_other.bind(villager, world, with_needs))
	return ask_about_village(world, trigger, on_answer, body)


## Whether anybody would answer.
func can_ask() -> bool:
	return _brain.is_open()


## An answer in a chat with the god, or with `ended` what it was about. As ask(), without a menu.
func ask_in_chat(world: World, villager: Villager, chat: Dictionary, on_answer: Callable) -> bool:
	var body := {"villager": _describe(villager, world), "chat": chat}
	_add_neighbours(body, villager, world)
	return ask_about_village(world, {"kind": "chat"}, on_answer, body)


## A letter to the god. As ask(), without a menu.
func ask_for_letter(
	world: World, villager: Villager, letter: Dictionary, on_answer: Callable
) -> bool:
	var body := {"villager": _describe(villager, world), "letter": letter}
	_add_neighbours(body, villager, world)
	return ask_about_village(world, {"kind": "letter"}, on_answer, body)


## Who lives here, so that they never have to make anybody up (#641): the family first, then those
## they feel most strongly about.
func _add_neighbours(body: Dictionary, villager: Villager, world: World) -> void:
	var kin: Array = Families.kin(villager, world).map(
		func(one: Dictionary) -> String: return one["villager_id"]
	)
	var family := []
	var others := []
	for other: Villager in world.entities_of("villager"):
		if other != villager:
			(family if other.id in kin else others).append(other)
	var ranked := _by_feeling(family, villager, world) + _by_feeling(others, villager, world)
	var found := []
	for other: Villager in ranked.slice(0, MAX_OTHERS):
		var described := _describe_other(other, villager, world, false)
		described["age"] = floori(other.age)
		if Jobs.exists(other.trade):
			described["trade"] = Jobs.label(other.trade)
		found.append(described)
	if not found.is_empty():
		body["others"] = found


## As ask(), for a thought that's nobody's in particular.
func ask_about_village(
	world: World, trigger: Dictionary, on_answer: Callable, extra: Dictionary
) -> bool:
	if not _brain.is_open():
		return false
	_requests_sent += 1
	var id := "%s-%d" % [_id_prefix, _requests_sent]
	_waiting[id] = _answer.bind(world, on_answer)
	var body := {
		"request_id": id,
		"trigger": trigger,
		"situation":
		{
			"time_text": world.time_text(),
			"stores": _stores(world),
			"era": world.eras.current,
		},
	}
	if world.weather.is_on:
		body["situation"]["weather"] = world.weather.text(world)
	if not world.taboos.taboos.is_empty():
		body["situation"]["taboos"] = world.taboos.texts(world)
	body.merge(extra)
	if "time_text" in body:  # it's about another time than now
		body["situation"]["time_text"] = body["time_text"]
		body.erase("time_text")
	_brain.send("thought_request", body, world.tick)
	return true


## What the village has. A plain basket is always in it, so they know when there's none, and bread
## only when there's some.
func _stores(world: World) -> Dictionary:
	var counts := {Items.BASKET: 0}
	counts.merge(world.stores.totals(world), true)
	return counts


func _on_brain_message(_world: World, type: String, body: Dictionary) -> void:
	if type != "action_response" or body["re"] not in _waiting:
		return
	var on_answer := _waiting[body["re"]]
	_waiting.erase(body["re"])
	on_answer.call(body)


func _on_brain_lost() -> void:
	var left := _waiting.values()
	_waiting.clear()
	for on_answer: Callable in left:
		on_answer.call({"status": "dropped"})


func _answer(body: Dictionary, world: World, on_answer: Callable) -> void:
	on_answer.call(world, body)


func _describe(villager: Villager, world: World) -> Dictionary:
	var where := "outdoors"
	if villager.is_walking():
		where = "on the way to a gift"
		if not villager.destination.is_empty():
			where = "on the way to %s" % Messages.place_text(villager.destination, world)
	elif not villager.place.is_empty():
		where = Messages.place_text(villager.place, world)
	var described := {
		"id": villager.id,
		"name": villager.name,
		"age": floori(villager.age),
		"life_stage": villager.life_stage(_config["life_stages"]),
		"traits": villager.traits,
		"needs": villager.needs,
		"skills": {},  # until there are any
		"trust": villager.trust,
		"fear": villager.fear,
		"place": where,
		"activity": Messages.activity_text(villager, world),
		"kin": Families.kin(villager, world),
	}
	if not villager.mourning.is_empty():
		described["mourning"] = villager.mourning.keys()
	if not villager.habits.is_empty():
		described["habits"] = Habits.texts(villager, world)
	if not villager.treasures.is_empty():
		described["treasures"] = villager.treasures
	var guild: String = world.guilds.text(villager, world) if world.routine != null else ""
	if not guild.is_empty():
		described["guild"] = guild
	var study: Dictionary = world.studies.describe(villager, world)
	if not study.is_empty():
		described["study"] = study
	var known_for: String = world.reputation.text(villager, world)
	if not known_for.is_empty():
		described["reputation"] = known_for
	return described


## All of them if they fit, else the ones they feel most strongly about, good or bad.
func _most_important(others: Array, villager: Villager, world: World) -> Array:
	if others.size() <= MAX_OTHERS:
		return others
	return _by_feeling(others, villager, world).slice(0, MAX_OTHERS)


## Those they feel most strongly about first, whether they like them or not.
func _by_feeling(others: Array, villager: Villager, world: World) -> Array:
	var ranked := others.map(
		func(other: Villager) -> Array:
			return [-absf(world.relationships.score(villager, other)), other.id, other]
	)
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a.slice(0, 2) < b.slice(0, 2))
	return ranked.map(func(row: Array) -> Villager: return row[2])


func _describe_other(
	other: Villager, villager: Villager, world: World, with_needs: bool
) -> Dictionary:
	var described := {
		"id": other.id,
		"name": other.name,
		"traits": other.traits,
		"relationship": world.relationships.score(villager, other),
	}
	if with_needs:
		described["needs"] = other.needs
	var known_for: String = world.reputation.text(other, world)
	if not known_for.is_empty():
		described["reputation"] = known_for
	if world.feuds.are_feuding(villager, other):
		described["feud"] = true
	return described
