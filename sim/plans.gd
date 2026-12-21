extends RefCounted
## Asks the brain for each villager's morning plan, and gives them its goals
## (decision 0022). Without a brain, or with no usable answer, they have no goals
## and wander.

const BrainLink := preload("res://brain_link.gd")
const Goals := preload("res://goals.gd")
const Messages := preload("res://client_messages.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _brain: BrainLink
var _config: Dictionary
var _waiting: Dictionary[String, String] = {}  # request id -> villager id
var _requests_sent := 0

## Keeps ids from being used again after a restart.
var _id_prefix := "tr-%d" % int(Time.get_unix_time_from_system())


## `config` is content/config/world.json.
func _init(world: World, brain: BrainLink, config: Dictionary) -> void:
	_brain = brain
	_config = config
	world.day_started.connect(_on_day_started)
	brain.received.connect(_on_brain_message)
	# Not a lambda: that would keep this and the brain alive forever.
	brain.lost.connect(_on_brain_lost)


func _on_day_started(world: World, villager: Villager) -> void:
	# An answer from yesterday is too late.
	for id: String in _waiting.keys():
		if _waiting[id] == villager.id:
			_waiting.erase(id)
	if not _brain.is_open():
		return
	_requests_sent += 1
	var id := "%s-%d" % [_id_prefix, _requests_sent]
	_waiting[id] = villager.id
	var body := {
		"request_id": id,
		"trigger": {"kind": "morning_plan"},
		"villager": _describe(villager, world),
		"situation": {"time_text": world.time_text(), "stores": {}},
		"menu": Goals.menu(villager, world),
	}
	_brain.send("thought_request", body, world.tick)


func _on_brain_message(world: World, type: String, body: Dictionary) -> void:
	if type != "action_response" or body["re"] not in _waiting:
		return
	var villager := world.entities.get(_waiting[body["re"]]) as Villager
	_waiting.erase(body["re"])
	if villager == null or body["status"] != "ok" or world.is_bedtime():
		return
	var choices: Array = [{"action": body["action"], "target": body["target"]}]
	choices.append_array(body.get("then", []))
	villager.goals = Goals.from_choices(choices, villager, world)
	var dropped := choices.size() - villager.goals.size()
	if dropped > 0:
		print("plan: %s has %d of %d goals" % [villager.id, villager.goals.size(), choices.size()])
	if villager.activity == "wander" and not villager.goals.is_empty():
		villager.activity = "idle"  # so that they start on the plan at the next tick


func _on_brain_lost() -> void:
	_waiting.clear()


func _describe(villager: Villager, world: World) -> Dictionary:
	var where := "outdoors"
	if villager.is_walking():
		where = "on the way to %s" % Messages.place_text(villager.destination, world)
	elif not villager.place.is_empty():
		where = Messages.place_text(villager.place, world)
	return {
		"id": villager.id,
		"name": villager.name,
		"age": villager.age,
		"life_stage": _life_stage(villager.age),
		"traits": villager.traits,
		"needs": villager.needs,
		"skills": {},  # until there are any
		"trust": _config["pushback"]["start_trust"],  # until they change (#115)
		"fear": _config["pushback"]["start_fear"],
		"place": where,
		"activity": Messages.activity_text(villager, world),
	}


func _life_stage(age: int) -> String:
	if age < _config["life_stages"]["child_below"]:
		return "child"
	return "elder" if age >= _config["life_stages"]["elder_from"] else "adult"
