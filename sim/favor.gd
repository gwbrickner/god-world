extends RefCounted
## How people react to help from the god (#327, decision 0048). Powers are free, but a lot of help
## in a short time makes people wait for more: they work slower and ask for more. It wears off.
## Help in an emergency never counts. When one family gets far more than the others, the others
## mind. Only rules. The numbers are `favor` in the config.

const Farming := preload("res://farming.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const GOD := "god"
const FOOD := "food"
const MINUTES_PER_DAY := 1440

## Food for fewer days than this is an emergency.
const HUNGRY_DAYS := 3.0

## Happenings that leave a village needing help.
const DISASTERS := ["flood", "storm", "drought"]

## Goes in steps this small, so that a save has it exactly.
const STEP := 1.0 / 1024.0
const FORGOTTEN := 0.05

## Spoiled this much is worth a line, and this much a stronger one.
const NOTICED := 0.3
const DEEP := 0.8

var is_on := true

## How much help the village has had lately, and each family.
var help := 0.0
var families: Dictionary = {}

var _is_told := false
var _favorite := ""  # the family that was told about
var _disaster_tick := -99999
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["favor"]
	is_on = _rules["on"]


## Something happened: after a disaster, help doesn't count for some days.
func on_happened(_w: RefCounted, one: Dictionary, _memory: String, _heard: Dictionary) -> void:
	if one["kind"] in DISASTERS:
		_disaster_tick = one["tick"]


## The god gave or blessed something. `item` is what, or "" for a blessing.
func helped(amount: float, item: String, at: Vector2, world: RefCounted) -> void:
	if not is_on or _is_needed(item, world):
		return
	help = snappedf(help + amount, STEP)
	var family := _family_near(at, world)
	if not family.is_empty():
		families[family] = snappedf(families.get(family, 0.0) + amount, STEP)


func _is_needed(item: String, world: RefCounted) -> bool:
	if item == FOOD and Farming.days_of_food(world) < HUNGRY_DAYS:
		return true
	var since: int = world.tick - _disaster_tick
	if world.sickness.is_outbreak or world.weather.kind() in DISASTERS:
		return true
	return since < int(_rules["disaster_days"]) * MINUTES_PER_DAY


## The family whose home this is right beside, or "".
func _family_near(at: Vector2, world: RefCounted) -> String:
	var family := ""
	var shortest: float = _rules["near_home"]
	for villager: Villager in world.entities_of("villager"):
		var home := world.entities.get(villager.house) as Place
		if home != null and home.position.distance_to(at) < shortest:
			shortest = home.position.distance_to(at)
			family = villager.family
	return family


## Once a day.
func step(world: RefCounted) -> void:
	if not is_on or world.calendar.minute_of_day(world.tick) != 0:
		return
	var stays: float = 1.0 - _rules["fades_per_day"]
	help = _faded(help, stays)
	for family: String in families.keys():
		families[family] = _faded(families[family], stays)
		if families[family] == 0.0:
			families.erase(family)
	_tell(world)
	var most_helped := favorite(world)
	if not most_helped.is_empty():
		_mind(most_helped, world)


static func _faded(amount: float, stays: float) -> float:
	return snappedf(amount * stays, STEP) if amount * stays >= FORGOTTEN else 0.0


## 0 for a village that does its own work, 1 for one that waits for the god.
func spoiled() -> float:
	var from: float = _rules["spoiled_from"]
	return clampf((help - from) / (_rules["spoiled_most"] - from), 0.0, 1.0) if is_on else 0.0


## How fast people work, as a share of the usual.
func work_pace() -> float:
	return lerpf(1.0, _rules["slowest_work"], spoiled())


## How many more people ask for something each morning.
func more_offers() -> int:
	return roundi(_rules["more_offers"] * spoiled())


## The family that gets far more than the others, or "".
func favorite(world: RefCounted) -> String:
	var living := {}
	for villager: Villager in world.entities_of("villager"):
		living[villager.family] = families.get(villager.family, 0.0)
	if living.size() < 2:
		return ""
	for family: String in living:
		var others: float = 0.0
		for other: String in living:
			others += living[other] if other != family else 0.0
		var average := others / (living.size() - 1)
		if living[family] >= maxf(_rules["family_from"], average * _rules["family_factor"]):
			return family
	return ""


## The others trust the god a little less, and one of each family holds it against them.
func _mind(most_helped: String, world: RefCounted) -> void:
	var envied: Villager = null
	var minding := {}
	for villager: Villager in world.entities_of("villager"):
		if world.ageing.is_small(villager):
			continue
		if villager.family == most_helped:
			envied = villager if envied == null else envied
		else:
			villager.set_trust(villager.trust - _rules["trust_per_day"])
			minding.get_or_add(villager.family, villager)
	if envied != null:
		for villager: Villager in minding.values():
			world.feuds.add(villager, envied, _rules["grudge_per_day"], world)


## Once when it begins, and once when it's over.
func _tell(world: RefCounted) -> void:
	var more := {"cause": GOD}
	var is_spoiled := spoiled() >= NOTICED
	if is_spoiled != _is_told and (is_spoiled or spoiled() == 0.0):
		_is_told = is_spoiled
		var line := "People do their own work again and don't wait for gifts"
		if is_spoiled:
			line = "People have started waiting for the god's gifts"
		world.happenings.tell("spoiled", line, [], world, more)
	var now := favorite(world)
	if now != _favorite:
		if not now.is_empty():
			var line := "People talk about how much the %s get from the god" % _name(now)
			world.happenings.tell("favorite", line, [], world, more)
		_favorite = now


static func _name(family: String) -> String:
	return family.capitalize() + "s"


## For the panel and the app, in plain words.
func texts(world: RefCounted) -> Array:
	var lines := []
	if spoiled() >= DEEP:
		lines.append("People count on you for almost everything")
	elif spoiled() >= NOTICED:
		lines.append("People have started waiting for your gifts")
	var now := favorite(world)
	if not now.is_empty():
		lines.append("The %s get more from you than the others, and people notice" % _name(now))
	return lines


func save_state() -> Dictionary:
	return {
		"help": help,
		"families": families.duplicate(),
		"told": _is_told,
		"favorite": _favorite,
		"disaster": _disaster_tick,
	}


func load_state(saved: Dictionary) -> void:
	help = saved.get("help", 0.0)
	families = saved.get("families", {}).duplicate()
	_is_told = saved.get("told", false)
	_favorite = saved.get("favorite", "")
	_disaster_tick = int(saved.get("disaster", -99999))
