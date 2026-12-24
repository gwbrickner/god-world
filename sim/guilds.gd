extends RefCounted
## Guilds (decision 0046, #340). When enough adults keep the same trade they form one, with the
## most practised as its master. Members work a little better side by side and teach the younger
## ones, and a guild decides a bit who takes up its trade. The numbers are `guilds` in the
## config, and `on` turns them off.

const Families := preload("res://families.gd")
const Jobs := preload("res://jobs.gd")
const Villager := preload("res://villager.gd")

## In metres: from here on they work side by side.
const NEXT_TO := 12.0

var is_on := true

## Trade -> the id of its guild's master.
var masters: Dictionary = {}

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["guilds"]
	is_on = _rules["on"]


## Once a tick. Guilds only change in the morning.
func step(world: RefCounted) -> void:
	if not is_on or world.routine == null or not world.routine.is_waking_time(world):
		return
	for trade: String in Jobs.all():
		_look_at(trade, world)


func _look_at(trade: String, world: RefCounted) -> void:
	var members := members_of(trade, world)
	var called := "%s'" % Jobs.plural(trade)
	if trade in masters:
		if members.size() < _rules["ends_below"]:
			masters.erase(trade)
			_tell("The %s guild ended" % called, [], world)
			return
		if members.any(func(v: Villager) -> bool: return v.id == masters[trade]):
			return
	elif members.size() < _rules["starts_at"]:
		return
	var master := _most_practised(members)
	var is_new := trade not in masters
	masters[trade] = master.id
	var first := master.name.get_slice(" ", 0)
	if is_new:
		var line := "The %s formed a guild, with %s as its master" % [Jobs.plural(trade), first]
		_tell(line, [master.id], world)
	else:
		_tell("%s is the new master of the %s guild" % [first, called], [master.id], world)


static func _tell(line: String, about: Array, world: RefCounted) -> void:
	world.happenings.tell("guild", line, about, world)


## The adults who keep this trade.
static func members_of(trade: String, world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(villager: Villager) -> bool:
			return villager.trade == trade and world.routine.work.is_worker(villager)
	)


static func _most_practised(members: Array) -> Villager:
	var best: Villager = members[0]
	for villager: Villager in members:
		if villager.practice_days > best.practice_days:
			best = villager
	return best


func is_member(villager: Villager, world: RefCounted) -> bool:
	return villager.trade in masters and world.routine.work.is_worker(villager)


## How much faster someone works next to another member who's at it too, as a share of the usual.
func speed_of(villager: Villager, world: RefCounted) -> float:
	if masters.is_empty() or villager.trade not in masters or villager.job != villager.trade:
		return 1.0
	for other: Villager in members_of(villager.trade, world):
		if other != villager and other.activity == "work" and not other.is_walking():
			# Two in the forest can be far apart (#727).
			var is_near := other.position.distance_to(villager.position) <= NEXT_TO
			if other.place == villager.place and is_near and other.job == other.trade:
				return _rules["near_speed"]
	return 1.0


## Whether today's practice counts for two days: the master knows more than they do.
func is_taught(villager: Villager, today: int, world: RefCounted) -> bool:
	if villager.trade not in masters or today % int(_rules["teach_every_days"]) != 0:
		return false
	var master := world.entities.get(masters[villager.trade]) as Villager
	return master != null and master.practice_days > villager.practice_days


## What a guild adds to how well a trade fits someone who has none yet. `short` is how short the
## village is of it, 0 to 1. It only shifts the choice: nobody is ever turned away.
func welcome(villager: Villager, trade: String, short: float, world: RefCounted) -> float:
	if trade not in masters:
		return 0.0
	var is_member_child := Families.parents_of(villager, world).any(
		func(parent: Villager) -> bool: return parent.trade == trade
	)
	var score: float = _rules["member_child_bonus"] if is_member_child else 0.0
	if short < _rules["plenty_below"]:
		return score if is_member_child else -float(_rules["plenty_penalty"])
	return score + _rules["short_bonus"]


## Like "master of the woodcutters' guild", or "".
func text(villager: Villager, world: RefCounted) -> String:
	if not is_member(villager, world):
		return ""
	var role := "master of" if masters[villager.trade] == villager.id else "in"
	return "%s the %s' guild" % [role, Jobs.plural(villager.trade)]
