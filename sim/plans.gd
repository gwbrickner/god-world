extends RefCounted
## Asks for each villager's morning plan, and gives them its goals (decision
## 0022). Without a brain, or with no usable answer, they have no goals and wander.
## A plan can come with a building they ask their god for, or a request of someone else
## that they back (decisions 0031 and 0036), with what they do about courting, and
## with a name for the child they're expecting (0040).

const Goals := preload("res://goals.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _thoughts: Thoughts


func _init(world: World, thoughts: Thoughts) -> void:
	_thoughts = thoughts
	world.day_started.connect(_on_day_started)


func _on_day_started(world: World, villager: Villager) -> void:
	if not world.ageing.plans_today(villager):
		return
	var on_answer := _on_answer.bind(villager.id, villager.planned_day)
	var menu := Goals.menu(villager, world)
	var others := world.entities_of("villager")
	others.erase(villager)
	var trigger := {"kind": "morning_plan"}
	if world.routine.work.is_worker(villager):
		trigger["detail"] = world.routine.work.hours_text()
	var offer := world.requests.offer(villager, world)
	var extra := {} if offer.is_empty() else {"proposals": offer}
	var courtship := world.courting.offer(villager, world)
	if not courtship.is_empty():
		extra["courtship"] = courtship
	var names := world.births.names_for(villager, world)
	if not names.is_empty():
		extra["name_child"] = {"names": names}
	_thoughts.ask(world, villager, trigger, menu, on_answer, others, extra)


func _on_answer(world: World, body: Dictionary, villager_id: String, day: int) -> void:
	var villager := world.entities.get(villager_id) as Villager
	if villager == null or body["status"] != "ok":
		return
	if villager.planned_day != day or world.is_bedtime() or world.ageing.stays_home(villager):
		return  # too late
	if "propose" in body and not world.requests.ask_for(villager, body["propose"], world):
		print("plan: %s can't ask for %s" % [villager.id, body["propose"]["building"]])
	if "back" in body and not world.requests.back(villager, body["back"]["request_id"]):
		print("plan: %s can't back %s" % [villager.id, body["back"]["request_id"]])
	if "courtship" in body:
		var chosen: Dictionary = body["courtship"]
		if not world.courting.choose(villager, chosen["choice"], chosen["villager_id"], world):
			print("plan: %s can't %s %s" % [villager.id, chosen["choice"], chosen["villager_id"]])
	if "child_name" in body:
		world.births.choose_name(villager, body["child_name"], world)
	var choices: Array = [{"action": body["action"], "target": body["target"]}]
	choices.append_array(body.get("then", []))
	villager.goals = Goals.from_choices(choices, villager, world)
	if villager.goals.size() < choices.size():
		print("plan: %s has %d of %d goals" % [villager.id, villager.goals.size(), choices.size()])
	if villager.activity == "wander" and not villager.goals.is_empty():
		villager.activity = "idle"  # so that they start on the plan at the next tick
