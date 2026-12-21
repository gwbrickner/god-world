extends RefCounted
## How much a villager thinks beyond what everyone does (decision 0034). The curious and
## the driven think more, the lazy and the set in their ways less. It goes for the thoughts
## that can be left out: talks and scholars' ideas, never morning plans or reflections.

const Villager := preload("res://villager.gd")

var _min: float
var _max: float


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	var trait_scale: Dictionary = config["thinking"]["trait_scale"]
	_min = trait_scale["min"]
	_max = trait_scale["max"]


## THE RULE: halfway between curious and driven, from `min` for neither to `max` for both.
## 1 is an ordinary villager.
func scale(villager: Villager) -> float:
	return lerpf(_min, _max, (villager.traits["curious"] + villager.traits["driven"]) / 2.0)


## Whether they think about something that comes up now. Those with the highest scale always
## do, the others that much less often. It looks random, but it's always the same for the
## same villager and tick.
func is_worth_a_thought(villager: Villager, tick: int) -> bool:
	var luck := ("think %s %d" % [villager.id, tick]).md5_buffer().decode_u32(0) / float(1 << 32)
	return luck * _max < scale(villager)


## How many thoughts a day they get out of something that gives an ordinary villager `count`.
func daily(count: int, villager: Villager) -> int:
	return roundi(count * scale(villager))
