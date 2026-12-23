extends RefCounted
## How rich a household is (#349, decision 0046): tools, keepsakes, treasures and animals, and
## never food. Skill, luck and what gets inherited pull households apart. In winter, one that has
## far more than the others gives something away. The numbers are `wealth` in the config.

const Ageing := preload("res://ageing.gd")
const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const POOR := "poor"
const MODEST := "modest"
const COMFORTABLE := "comfortable"
const RICH := "rich"

const DAYS_PER_YEAR := 40

## The day of the year when the rich give, in the middle of winter.
const GIVING_DAY := 35

var is_on := true

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["wealth"]
	is_on = _rules["on"]


func step(world: RefCounted) -> void:
	if not is_on or world.routine == null or world.calendar.minute_of_day(world.tick) != 0:
		return
	_masters_make_things(world)
	if world.calendar.days_elapsed(world.tick) % DAYS_PER_YEAR == GIVING_DAY:
		_give_away(world)


## Someone who has mastered their trade makes something good for their own home, now and then.
func _masters_make_things(world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	for villager: Villager in world.entities_of("villager"):
		if villager.trade.is_empty() or world.routine.work.trades.practice_of(villager) < 1.0:
			continue
		if Ageing.roll(villager.id, "master piece %d" % today, world) < _rules["master_chance"]:
			world.belongings.add_keepsake(villager, "their own home", world)


## What a household owns, in points.
func of(house: Place, world: RefCounted) -> float:
	var sum := 0.0
	var ids := []
	for villager: Villager in world.entities_of("villager"):
		if villager.house == house.id:
			ids.append(villager.id)
			sum += villager.treasures.size() * _rules["treasure"]
	for thing: Dictionary in world.belongings.things:
		if thing["owner"] in ids and thing["kind"] != "cloak":  # a memory, and worth nothing
			sum += _rules["heirloom" if thing["is_heirloom"] else thing["kind"]]
	for pen: Place in world.animals.pens(world):
		if pen.herd.get("family", "") == _family_of(house, world):
			sum += pen.herd["sheep"] * _rules["sheep"] + pen.herd["chicken"] * _rules["chicken"]
	return sum


## The family most of them belong to, so that a pen counts for one house only: the first with it.
static func _family_of(house: Place, world: RefCounted) -> String:
	var family := ""
	for villager: Villager in world.entities_of("villager"):
		if villager.house == house.id and family.is_empty():
			family = villager.family
	for other: Place in Light.homes(world):
		if other == house:
			return family
		for villager: Villager in world.entities_of("villager"):
			if villager.house == other.id and villager.family == family:
				return ""
	return family


## Every household's, the poorest first, as [points, place id].
func all(world: RefCounted) -> Array:
	var found: Array = Light.homes(world).map(
		func(house: Place) -> Array: return [of(house, world), house.id]
	)
	found.sort()
	return found


static func middle(found: Array) -> float:
	return found[found.size() / 2][0] if not found.is_empty() else 0.0


## The richest ones with far more than the middle give a keepsake to the poorest.
func _give_away(world: RefCounted) -> void:
	var found := all(world)
	if found.size() < 2:
		return
	var limit: float = maxf(middle(found), 1.0) * _rules["gives_above"]
	for i in range(found.size() - 1, 0, -1):
		if found[i][0] <= limit:
			return
		var giver := _keepsake_owner_in(found[i][1], world)
		var poorest: Array = world.entities_of("villager").filter(
			func(villager: Villager) -> bool:
				return villager.house == found[0][1] and not world.ageing.is_small(villager)
		)
		if giver == null or poorest.is_empty():
			continue
		var what: String = world.belongings.give_keepsake(giver, poorest[0])
		world.reputation.gave(giver, world)
		var names := [giver.name.get_slice(" ", 0), poorest[0].name.get_slice(" ", 0), what]
		var line := "%s gave %s %s for the winter" % names
		world.happenings.tell("gift", line, [giver.id, poorest[0].id], world)


static func _keepsake_owner_in(house_id: String, world: RefCounted) -> Villager:
	for thing: Dictionary in world.belongings.things:
		var owner := world.entities.get(thing["owner"]) as Villager
		if owner != null and owner.house == house_id:
			if thing["kind"] == "keepsake" and not thing["is_heirloom"]:
				return owner
	return null


## Compared with the middle of the village.
func word_for(villager: Villager, world: RefCounted) -> String:
	var house := world.entities.get(villager.house) as Place
	if not is_on or house == null:
		return ""
	var share: float = of(house, world) / maxf(middle(all(world)), 1.0)
	if share < 0.5:
		return POOR
	if share < 1.5:
		return MODEST
	return COMFORTABLE if share < _rules["gives_above"] else RICH
