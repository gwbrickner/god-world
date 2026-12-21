extends RefCounted
## Has each villager look back on their day when they go to bed. The brain keeps
## what they think. They're going to bed anyway, so the answer only matters once a
## week, when it says how the week changed them (see drift.gd).

const Drift := preload("res://drift.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

## Fixed, because there's nothing to choose yet. If bedtime ever gets real choices,
## this moves to content/ (#114).
const BEDTIME_MENU := [{"id": "sleep", "hint": "Go to bed and sleep until morning."}]

var _thoughts: Thoughts
var _drift: Drift


func _init(world: World, thoughts: Thoughts, drift: Drift) -> void:
	_thoughts = thoughts
	_drift = drift
	world.day_ended.connect(_on_day_ended)


func _on_day_ended(world: World, villager: Villager) -> void:
	var trigger := {"kind": "evening_reflection"}
	var extra := _drift.request_for(villager)
	_thoughts.ask(world, villager, trigger, BEDTIME_MENU, _on_answer, [], extra)


func _on_answer(world: World, body: Dictionary) -> void:
	if "drift" in body and body["villager_id"] in world.entities:
		_drift.apply(world, world.entities[body["villager_id"]], body["drift"])
