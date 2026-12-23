extends RefCounted
## For the long village runs: a god who helps every day, with nobody asking for it (#327). So many
## double gifts each morning, food and then wood in turn, always beside the same home.
## `{"favor": {"gifts_a_day": 2}}` in the changes of a run.

const Favor := preload("res://favor.gd")

const AT := 7 * 60
const GIFTS := ["gift_food", "gift_wood"]

var days_spoiled := 0
var days_deep := 0
var most := 0.0

var _a_day := 0
var _given := 0


func _init(world: RefCounted, gifts_a_day: int) -> void:
	_a_day = gifts_a_day
	world.minute_passed.connect(_on_minute)


func _on_minute(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world.tick) != AT:
		return
	for i in _a_day:
		_help(world)
	var spoiled: float = world.favor.spoiled()
	days_spoiled += int(spoiled >= Favor.NOTICED)
	days_deep += int(spoiled >= Favor.DEEP)
	most = maxf(most, world.favor.help)


func _help(world: RefCounted) -> void:
	var people: Array = world.entities_of("villager")
	if people.is_empty():
		return
	var home: Vector2 = world.entities[people[0].house].position
	var id: String = GIFTS[_given % GIFTS.size()]
	_given += 1
	for i in 16:  # where there's room
		var at := home + Vector2.from_angle(TAU * i / 16.0) * 8.0
		var count: int = 2 * _usual(id, world)
		var wish := {"power": id, "at": {"x": at.x, "z": at.y}, "count": count}
		if world.powers.use(wish, world)["done"]:
			return


static func _usual(id: String, world: RefCounted) -> int:
	for kind: Dictionary in world.powers.describe():
		if kind["id"] == id:
			return int(kind.get("count", 20))
	return 20


func report() -> Dictionary:
	return {
		"gifts": _given, "days_waiting": days_spoiled, "days_count_on_you": days_deep, "most": most
	}
