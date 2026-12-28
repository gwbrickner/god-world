extends RefCounted
## Between work and bed, people drift to the well and stand about together (decision 0046, #320).
## Not everyone, and not every night: the lonely come more often, and so do those with a friend
## there. Talks happen by the same rules as anywhere, so this costs no thoughts of its own. The
## numbers are `evenings` in the config, and `on` turns it off.

const Deaths := preload("res://deaths.gd")
const Ageing := preload("res://ageing.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const WELL := Deaths.MEETING_PLACE

## Who counts as a friend here, from -1 to 1, and how far from them someone stands, in meters.
const FRIENDS := 0.3
const BESIDE := 1.5
## So much likelier somebody comes when a scholar shows what worked.
const SHOWN := 0.4

var is_on := true

var _rules: Dictionary
var _from := 0
var _until := 0


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["evenings"]
	is_on = _rules["on"]
	_from = _minute(_rules["from"])
	_until = _minute(_rules["until"])


func is_evening(world: RefCounted) -> bool:
	var minute: int = world.calendar.minute_of_day(world.tick)
	return is_on and minute >= _from and minute < _until


## A minute of free time in the evening, for someone who stands still. Returns false if they
## don't spend it at the well.
func spend(villager: Villager, world: RefCounted) -> bool:
	if not is_evening(world) or WELL not in world.entities or not _comes(villager, world):
		return false
	if villager.place == WELL:
		world.habits.note(villager, "go_to", WELL, world)
		return true
	var friend: Villager = world.studies.teller(world)  # everybody wants to see it (#733)
	if friend == null or friend == villager or friend.is_walking() or friend.place != WELL:
		friend = _friend_there(villager, world)
	if friend != null and villager.walk_beside(friend, BESIDE, world):
		return true
	return villager.walk_to(WELL, world)


## Made up once an evening, when they first have time for it.
func _comes(villager: Villager, world: RefCounted) -> bool:
	var today: int = world.calendar.days_elapsed(world.tick)
	if villager.evening_day != today:
		villager.evening_day = today
		var luck := Ageing.roll(villager.id, "evening %d" % today, world)
		villager.is_out = (
			not world.weather.is_storming()
			and (
				world.habits.has(villager, "go_to", WELL, _from, _until)
				or luck < chance(villager, world)
				or world.studies.teller(world) == villager
			)
		)
	return villager.is_out


## How likely they are to come tonight, 0 to 1.
func chance(villager: Villager, world: RefCounted) -> float:
	var lonely: float = 1.0 - villager.needs.get("social", 100.0) / 100.0
	var today: int = world.calendar.days_elapsed(world.tick)
	var has_friend: bool = world.entities_of("villager").any(
		func(other: Villager) -> bool:
			return (
				other != villager
				and other.is_out
				and other.evening_day == today
				and world.relationships.score(villager, other) >= FRIENDS
			)
	)
	return (
		(
			_rules["chance"]
			+ _rules["lonely_chance"] * lonely
			+ (_rules["friend_chance"] if has_friend else 0.0)
			+ (SHOWN if world.studies.teller(world) != null else 0.0)
		)
		* world.weather.evening_factor()
	)


## The one they like most of those standing at the well, or null.
static func _friend_there(villager: Villager, world: RefCounted) -> Villager:
	var best: Villager = null
	var most := FRIENDS
	for other: Villager in world.entities_of("villager"):
		if other == villager or other.is_walking() or other.place != WELL:
			continue
		var score: float = world.relationships.score(villager, other)
		if score >= most:
			best = other
			most = score
	return best


## "19:00" as minutes since midnight.
static func _minute(clock: String) -> int:
	return int(clock.get_slice(":", 0)) * 60 + int(clock.get_slice(":", 1))
