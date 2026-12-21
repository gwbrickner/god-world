extends RefCounted
## How villagers took the orders of one command, for the line Graeson gets when
## it's over (#172). orders.gd fills it in.

## Another villager has made up their mind.
signal decided

const Pushback := preload("res://pushback.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

## The longest `detail` a command_status can have.
const MAX_DETAIL := 300

## Villagers still thinking about an order.
var thinking := 0

## What didn't work, a line each.
var problems := PackedStringArray()

## Villagers an order for everyone left out, because only adults work.
var non_workers := PackedStringArray()

var _outcomes: Dictionary[String, String] = {}  # villager id -> how they took it


## `outcome` is from pushback.gd, or "" if it came to nothing.
func decide(villager_id: String, outcome: String) -> void:
	thinking -= 1
	if not outcome.is_empty():
		_outcomes[villager_id] = outcome
	decided.emit()


## Who refused, who went grudgingly, who can't work and what didn't work. "" if all went well.
func detail(world: RefCounted) -> String:
	var refused := _names(Pushback.REFUSE, world)
	var grudging := _names(Pushback.GRUDGING, world)
	var left_out := PackedStringArray()
	for villager: Villager in world.entities_of("villager"):
		if villager.id in non_workers:
			left_out.append(Wording.name_of(villager, world))
	var line := ""
	var longest := maxi(maxi(refused.size(), grudging.size()), left_out.size())
	for most in range(longest, 0, -1):
		var parts := PackedStringArray()
		if not refused.is_empty():
			parts.append("%s refused." % _list(refused, most))
		if not grudging.is_empty():
			parts.append("%s went grudgingly." % _list(grudging, most))
		if not left_out.is_empty():
			var verb := "is" if left_out.size() == 1 else "are"
			parts.append("%s %s too young or too old to work." % [_list(left_out, most), verb])
		line = " ".join(parts)
		if line.length() <= MAX_DETAIL:
			break
	if not problems.is_empty():
		line = ("%s Not everything worked: %s" % [line, problems[0]]).strip_edges()
	return line.left(MAX_DETAIL)


func _names(outcome: String, world: RefCounted) -> PackedStringArray:
	var names := PackedStringArray()
	for villager: Villager in world.entities_of("villager"):
		if _outcomes.get(villager.id) == outcome:
			names.append(Wording.name_of(villager, world))
	return names


## For example "Tom", "Mira and Ana" or "Tom, Mira and 6 others".
func _list(names: PackedStringArray, most: int) -> String:
	var shown := Array(names.slice(0, most))
	var others := names.size() - shown.size()
	if others > 0:
		shown.append("1 other" if others == 1 else "%d others" % others)
	var last: String = shown.pop_back()
	return last if shown.is_empty() else "%s and %s" % [", ".join(shown), last]
