extends RefCounted
## What people own (#348, decision 0046): the tool they work with, keepsakes, and a small store
## of food at home. Fields, stores and workshops stay the village's, and the village store is
## open to everyone, so nobody starves for being poor. When someone dies, their things go to the
## family. What three of a family have had is an heirloom, and a tool like that is mended
## instead of thrown away. The numbers are `belongings` in the config.

const Ageing := preload("res://ageing.gd")
const Cloaks := preload("res://cloaks.gd")
const Families := preload("res://families.gd")
const Farming := preload("res://farming.gd")
const Items := preload("res://items.gd")
const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Tide := preload("res://tide.gd")
const Villager := preload("res://villager.gd")

const TOOL := "tool"
const KEEPSAKE := "keepsake"
const FOOD := "food"

const MINUTES_PER_HOUR := 60
const EVENING := 20 * 60

const MOST_LINES := 8

var is_on := true

## {kind, what, owner, owners, is_heirloom, is_broken}. `owner` is an id, and `owners` are all of
## them so far as [name, family], the newest last.
var things: Array[Dictionary] = []

var _untold: Array[Array] = []  # [kind, line, whose], until the death is told
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["belongings"]
	is_on = _rules["on"]


func step(world: RefCounted) -> void:
	if not is_on or world.routine == null:
		return
	Cloaks.step(world)
	var minute: int = world.calendar.minute_of_day(world.tick)
	if minute == EVENING:
		_share_out(world)
	elif minute == 0:
		_mend(world)


## Food for every home while there's plenty, and back to the village when it's short.
func _share_out(world: RefCounted) -> void:
	var homes: Array = Light.homes(world)
	# Nobody would ever eat what the last one to live somewhere left behind.
	for house: Place in world.entities_of("place"):
		if not house.is_store and house.is_built() and house not in homes:
			_bring_back(house, world)
	var days := Farming.days_of_food(world)
	for house: Place in homes:
		if house.is_store:
			continue
		if days < _rules["home_back_below_days"]:
			_bring_back(house, world)
		elif days >= _rules["home_from_days"]:
			_fill(house, world)


func _fill(house: Place, world: RefCounted) -> void:
	var people: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return villager.house == house.id
	)
	var most := mini(people.size() * int(_rules["home_per_person"]), int(_rules["home_most"]))
	for item: String in Items.foods():
		# Bread and baskets together are no more than that.
		var count := most
		for food: String in Items.foods():
			count -= house.stock.get(food, 0)
		if count <= 0:
			return
		var store := Light.nearest_with(house, item, count, world)
		if store != null:
			world.stores.bring(house, store, item, count, world)


func _bring_back(house: Place, world: RefCounted) -> void:
	for item: String in Items.foods():
		var count: int = house.stock.get(item, 0)
		var stores: Array = world.entities_of("place").filter(
			func(place: Place) -> bool: return place.is_store
		)
		if count > 0 and not stores.is_empty():
			world.stores.bring(stores[0], house, item, count, world)


## Food at home for someone who's hungry: it goes in their hands if they're there. Returns false
## if there's none, or if a store is nearer.
func eats_at_home(villager: Villager, units: int, store: Place, world: RefCounted) -> bool:
	var house := world.entities.get(villager.house) as Place
	if not is_on or house == null or house.is_store:
		return false
	for item: String in Items.foods():
		if house.stock.get(item, 0) == 0:
			continue
		if villager.place == house.id and not villager.is_walking():
			world.stores.bring(villager, house, item, units, world)
			return true
		var to_house := villager.position.distance_to(house.position)
		if store == null or to_house < villager.position.distance_to(store.position):
			return villager.walk_to(house.id, world)
	return false


static func _row(kind: String, what: String, owner: Villager) -> Dictionary:
	return {
		"kind": kind,
		"what": what,
		"owner": owner.id,
		"owners": [[owner.name, owner.family]],
		"is_heirloom": false,
		"is_broken": false,
	}


func tool_of(villager: Villager) -> Dictionary:
	for thing in things:
		if thing["kind"] == TOOL and thing["owner"] == villager.id:
			return thing
	return {}


## They took a tool from a store.
func got_tool(villager: Villager) -> void:
	if is_on and tool_of(villager).is_empty():
		things.append(_row(TOOL, "a tool", villager))


## Their tool is worn out. An heirloom waits to be mended.
func wore_out(villager: Villager) -> void:
	var tool := tool_of(villager)
	if tool.is_empty():
		return
	if tool["is_heirloom"]:
		tool["is_broken"] = true
	else:
		things.erase(tool)


## With a workshop and what it takes, broken heirlooms get mended overnight.
func _mend(world: RefCounted) -> void:
	for thing in things:
		if not thing["is_broken"]:
			continue
		var villager := world.entities.get(thing["owner"]) as Villager
		var shops: Array = world.entities_of("place").filter(
			func(place: Place) -> bool: return place.building == "workshop" and place.is_built()
		)
		if villager == null or shops.is_empty() or villager.tool_uses > 0.0:
			continue
		if _pay_for_mending(shops[0], world):
			thing["is_broken"] = false
			world.tools.mended(villager, world)


func _pay_for_mending(shop: Place, world: RefCounted) -> bool:
	var cost: Dictionary = _rules["mend"]
	var from := {}
	for item: String in cost:
		from[item] = Light.nearest_with(shop, item, int(cost[item]), world)
		if from[item] == null:
			return false
	for item: String in cost:
		world.stores.use(from[item], item, int(cost[item]))
	return true


## For a wedding or a birth, now and then someone makes a keepsake.
func may_make_keepsake(owner: Villager, why: String, world: RefCounted) -> void:
	if is_on and Ageing.roll(owner.id, "keepsake %d" % world.tick, world) < _chance():
		add_keepsake(owner, why, world)


func add_keepsake(owner: Villager, why: String, world: RefCounted) -> void:
	if not is_on:
		return
	var kinds: Array = _rules["keepsakes"]
	var pick := Ageing.roll(owner.id, "which keepsake %d" % world.tick, world)
	var what: String = kinds[floori(pick * kinds.size())]
	things.append(_row(KEEPSAKE, what, owner))
	var line := "%s got %s for %s" % [owner.name.get_slice(" ", 0), what, why]
	world.happenings.tell("keepsake", line, [owner.id], world)


## A keepsake that's no heirloom goes to someone else as a gift. Returns what it is.
func give_keepsake(giver: Villager, to: Villager) -> String:
	for thing in things:
		if thing["owner"] == giver.id and thing["kind"] == KEEPSAKE and not thing["is_heirloom"]:
			_pass_on(thing, to)
			return thing["what"]
	return ""


## Someone's tool is someone else's now, see debts.gd.
func hand_over(from: Villager, to: Villager) -> void:
	var tool := tool_of(from)
	if not tool.is_empty():
		_pass_on(tool, to)


## Whether the village has enough food for homes to get some.
func has_plenty(world: RefCounted) -> bool:
	return Farming.days_of_food(world) >= _rules["home_from_days"]


func _chance() -> float:
	return _rules["keepsake_chance"]


## Someone died: their things go to the family, or to nobody in particular.
func inherit(dead: Villager, world: RefCounted) -> void:
	if not is_on:
		return
	var heir := heir_of(dead, world)
	var children := _children_of(dead, world)
	if heir not in children:
		children = []  # it all goes to their partner
	if heir != null:
		for what: String in dead.treasures:
			Tide.keep(heir, what)
	var passed := PackedStringArray()
	var shared := 0
	for thing: Dictionary in things.duplicate():
		if thing["owner"] != dead.id or thing["kind"] == Cloaks.CLOAK:
			continue
		if heir == null:
			things.erase(thing)
		elif thing["kind"] != TOOL and children.size() > 1:
			var child: Villager = children[shared % children.size()]  # one after the other
			shared += 1
			_pass_on(thing, child)
			_untold.append(["inherited", _line_for(child, thing["what"], dead), child.id])
		elif thing["kind"] != TOOL:
			_pass_on(thing, heir)
			passed.append(thing["what"])
		elif _pass_tool_on(thing, dead, heir, world):
			passed.append("the tool")
	_untold.append_array(Cloaks.inherit(dead, world))
	if not passed.is_empty():
		_untold.append(["inherited", _line_for(heir, " and ".join(passed), dead), heir.id])


static func _line_for(heir: Villager, what: String, dead: Villager) -> String:
	var names := [heir.name.get_slice(" ", 0), what, dead.name.get_slice(" ", 0)]
	return "%s has %s from %s now" % names


## The oldest first.
static func _children_of(dead: Villager, world: RefCounted) -> Array:
	var found: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool: return dead.id in villager.parents
	)
	found.sort_custom(
		func(a: Villager, b: Villager) -> bool: return [-a.age, a.id] < [-b.age, b.id]
	)
	return found


## What was inherited, once everyone knows of the death.
func tell_the_news(world: RefCounted) -> void:
	for one: Array in _untold:
		world.happenings.tell(one[0], one[1], [one[2]], world)
	_untold.clear()


## An heir with a tool keeps the better one, but never gives up an heirloom.
func _pass_tool_on(thing: Dictionary, dead: Villager, heir: Villager, world: RefCounted) -> bool:
	var own := tool_of(heir)
	var keeps_own: bool = heir.tool_uses >= dead.tool_uses and not thing["is_heirloom"]
	if not own.is_empty() and (own["is_heirloom"] or keeps_own):
		things.erase(thing)  # the dead one's tool counts as worn out, see stores.gd
		return false
	if heir.tool_uses > 0.0:
		world.stores.count_worn_out(TOOL)
	things.erase(own)
	heir.tool_uses = dead.tool_uses
	dead.tool_uses = 0.0
	_pass_on(thing, heir)
	return true


func _pass_on(thing: Dictionary, heir: Villager) -> void:
	thing["owner"] = heir.id
	thing["owners"].append([heir.name, heir.family])
	var in_family: int = (
		thing["owners"].filter(func(one: Array) -> bool: return one[1] == heir.family).size()
	)
	if not thing["is_heirloom"] and in_family >= _rules["heirloom_owners"]:
		thing["is_heirloom"] = true
		var what: String = thing["what"].trim_prefix("a ").trim_prefix("an ")
		var line := "The %s has been with the %s so long that it's an heirloom now"
		line = line % [what, Families.plural(heir.family)]
		_untold.append(["heirloom", line, heir.id])


## The partner, or the oldest child, or the nearest kin. Null if there's nobody.
static func heir_of(dead: Villager, world: RefCounted) -> Villager:
	var by_rank := {"partner": [], "child": [], "parent": [], "sibling": []}
	for one: Dictionary in Families.kin(dead, world):
		var villager := world.entities.get(one["villager_id"]) as Villager
		if villager != null and villager != dead and one["relation"] in by_rank:
			by_rank[one["relation"]].append(villager)
	for relation: String in by_rank:
		var found: Array = by_rank[relation]
		found.sort_custom(
			func(a: Villager, b: Villager) -> bool: return [-a.age, a.id] < [-b.age, b.id]
		)
		if not found.is_empty():
			return found[0]
	return null


## For the inspector, like "a carved spoon that was Hanne's and Oskar's".
func texts(villager: Villager) -> Array:
	var found := []
	for thing in things:
		if thing["owner"] != villager.id:
			continue
		var all: Array = thing["owners"]
		var others := all if thing.get("is_kept", false) else all.slice(0, -1)
		var before: Array = others.map(
			func(one: Array) -> String: return "%s's" % one[0].get_slice(" ", 0)
		)
		var line: String = thing["what"]
		if not before.is_empty():
			line += " that was %s" % " and ".join(before.slice(-3))
		if thing["is_heirloom"]:
			line += ", an heirloom"
		found.append(line)
	return found.slice(0, MOST_LINES)


func save_rows() -> Array:
	return things.duplicate(true)


## [] for a world from before #348: whoever holds a tool owns it.
func load_rows(rows: Array, world: RefCounted) -> void:
	things.clear()
	for row: Dictionary in rows:
		things.append(row.duplicate(true))
	if not is_on:
		return
	for villager: Villager in world.entities_of("villager"):
		if villager.tool_uses > 0.0:
			got_tool(villager)
