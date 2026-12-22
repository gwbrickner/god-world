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

## How many can wait for the brain at once. The rest follow as it answers, or the brain's queue
## would drop some of them, and always the same people's.
const MOST_WAITING := 10

var _thoughts: Thoughts
var _drift: Drift
var _due: Array = []  # the ids of who still wants to look back tonight
var _waiting: Dictionary[int, bool] = {}  # the numbers of requests without an answer yet
var _number := 0


func _init(world: World, thoughts: Thoughts, drift: Drift) -> void:
	_thoughts = thoughts
	_drift = drift
	world.day_ended.connect(_on_day_ended)
	world.midnight.connect(_on_midnight)


func _on_day_ended(world: World, villager: Villager) -> void:
	if not world.ageing.thinks_freely(villager):
		return
	_due.append(villager.id)
	_ask_next(world)


## From now on it's the plans' turn (plans.gd), and it's too late to look back.
func _on_midnight(_world: World) -> void:
	_due.clear()
	_waiting.clear()


func _ask_next(world: World) -> void:
	while _waiting.size() < MOST_WAITING and not _due.is_empty():
		var villager := world.entities.get(_due.pop_front()) as Villager
		if villager == null:
			continue
		_number += 1
		var trigger := {"kind": "evening_reflection"}
		var extra := _drift.request_for(villager)
		if _thoughts.ask(
			world, villager, trigger, BEDTIME_MENU, _on_answer.bind(_number), [], extra
		):
			_waiting[_number] = true


func _on_answer(world: World, body: Dictionary, number: int) -> void:
	if _waiting.erase(number):
		_ask_next(world)
	if "drift" in body and body.get("villager_id", "") in world.entities:
		_drift.apply(world, world.entities[body["villager_id"]], body["drift"])
