extends RefCounted
## Has each villager look back on their day when they go to bed. The brain keeps
## what they think. The answer changes nothing here: they're going to bed anyway.

const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

## Fixed, because there's nothing to choose yet. If bedtime ever gets real choices,
## this moves to content/ (#114).
const BEDTIME_MENU := [{"id": "sleep", "hint": "Go to bed and sleep until morning."}]

var _thoughts: Thoughts


func _init(world: World, thoughts: Thoughts) -> void:
	_thoughts = thoughts
	world.day_ended.connect(_on_day_ended)


func _on_day_ended(world: World, villager: Villager) -> void:
	if not world.ageing.thinks_freely(villager):
		return
	var trigger := {"kind": "evening_reflection"}
	_thoughts.ask(world, villager, trigger, BEDTIME_MENU, _on_answer, [])


func _on_answer(_world: World, _body: Dictionary) -> void:
	pass
