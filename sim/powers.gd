extends RefCounted
## What the god can do himself (#326, decisions 0048 and 0049): free, at once and without the
## AI. A power is a file in content/powers/. It either `gives` things, which lie where they land
## until people bring them to a store, or it `does` one of the words in DOES. Whoever sees it
## remembers it, and trusts the god a little more. The numbers are `powers` in the config.

const Content := preload("res://content.gd")
const Construction := preload("res://construction.gd")
const Farming := preload("res://farming.gd")
const Items := preload("res://items.gd")
const Place := preload("res://place.gd")
const Punishments := preload("res://punishments.gd")
const Villager := preload("res://villager.gd")
const Wording := preload("res://wording.gd")

const SPOT := "spot"
const VILLAGER := "villager"
const PLACE := "place"
const NOTHING := "nothing"

const BRING_RAIN := "bring_rain"
const CLEAR_SKY := "clear_sky"
const CALM_STORM := "calm_storm"

## Words in what someone asked for that mean they wanted it, and what then happened.
const WEATHER := {
	BRING_RAIN: [["rain", "drought", "dry"], "Rain came over the island"],
	CLEAR_SKY: [["sun", "clear", "rain to stop"], "The sky cleared"],
	CALM_STORM: [["storm"], "The storm calmed down"],
}

const PLANT_FOREST := "plant_forest"
const CARVE_STREAM := "carve_stream"

## Raising and lowering land: up or down, what people tell, and why it couldn't be done.
const WAYS := {"raise_land": 1, "lower_land": -1}
const LAND_LINES := {
	"raise_land": "The god raised the land by %s", "lower_land": "The god lowered the land by %s"
}
const NOTHING_TO_CHANGE := {
	"raise_land": "The land there can't go any higher, or something stands on it.",
	"lower_land": "The land there can't go any lower, or something stands on it.",
}

## Below this share of what he asked for, the answer says that hardly anything moved.
const A_LITTLE := 0.33
const ONLY_A_LITTLE := " Only a little of the land could move: the rest is in use or at its limit."

const OMEN := "omen"
const DREAM := "dream"

## What he writes has at most as many characters, so that a line with it is never cut.
const LONGEST_DREAM := 120

const GOD := "god"
const MINUTES_PER_HOUR := 60

## Someone this close to a gift can pick it up, in meters.
const REACH := 2.0
const BESIDE := 1.0

## As many as fit in a snapshot.
const MOST_GIFTS := 200

const DONE := {
	BRING_RAIN: "Rain is on its way",
	CLEAR_SKY: "The sky clears",
	CALM_STORM: "The storm calms down",
}

## What's still lying there: {id, x, z, item, count}.
var gifts: Array[Dictionary] = []

var _bringing: Array = []  # ids of those with something from a gift in their hands
var _count := 0
var _thanked := {}  # today: kind of help -> ids of those who trust the god more for it already
var _thanked_day := -1
var _kinds: Dictionary[String, Dictionary] = {}
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["powers"]
	for kind in Content.load_all("powers"):
		_kinds[kind["id"]] = kind


## For the menus, as `powers` in world_static.
func describe() -> Array:
	return _kinds.values().map(
		func(kind: Dictionary) -> Dictionary:
			var about := {}
			for key: String in ["id", "label", "line", "needs", "dangerous", "step"]:
				if key in kind:
					about[key] = int(kind[key]) if key == "step" else kind[key]
			if "asks" in kind:
				about["asks"] = kind["asks"]
			if "on" in kind:
				about["on"] = kind["on"]
			if "reach" in kind:
				about["reach"] = kind["reach"]
			if "gives" in kind:
				about["count"] = int(kind["gives"].values()[0])
			return about
	)


## What the button says that uses it, with {name} in it, or "" for a harmless one.
func confirm_text(id: String) -> String:
	return _kinds.get(id, {}).get("confirm", "")


## Uses a power. `wish` is the body of a use_power message. Returns {done, text}: what happened,
## or why it couldn't.
func use(wish: Dictionary, world: RefCounted) -> Dictionary:
	var kind: Dictionary = _kinds.get(wish["power"], {})
	if kind.is_empty():
		return _no("There's no such power.")
	if "count" in wish and "gives" not in kind:
		return _no("Only a gift can have a number.")
	for word: String in ["text", "hour"]:
		if word in wish and word not in kind.get("asks", []):
			return _no("This power has no %s." % word)
	return (
		{SPOT: _on_spot, VILLAGER: _on_villager, PLACE: _on_place, NOTHING: _on_nothing}[kind["needs"]]
		. call(kind, wish, world)
	)


func _on_spot(kind: Dictionary, wish: Dictionary, world: RefCounted) -> Dictionary:
	if "at" not in wish:
		return _no("It needs a spot.")
	var at := Vector2(wish["at"]["x"], wish["at"]["z"])
	if "gives" in kind:
		return _give(kind, at, int(wish.get("count", 0)), world)
	if at.length() > world.island_radius:
		return _no("That's the sea.")
	return _change_land(kind["does"], at.snappedf(0.125), world)


func _change_land(does: String, at: Vector2, world: RefCounted) -> Dictionary:
	var near := _place_near(at, world)
	var where := Wording.place(near.id, world)
	if does == PLANT_FOREST:
		var forest: Place = world.terraform.plant_forest(at, world)
		if forest == null:
			return _no("There's no room for a forest. It needs a wide free spot.")
		world.favor.helped(1.0, "", at, world)
		var planted := "The god planted a forest by %s" % where
		_tell("god_land", planted, at, [], [], forest, world)
		return _yes("%s." % planted)
	if does == CARVE_STREAM:
		var why_not: String = world.terraform.carve(at, world)
		if not why_not.is_empty():
			return _no(why_not)
		var carved := "The god made a stream spring up by %s" % where
		_tell("god_land", carved, at, [], [], near, world)
		return _yes("%s. It runs down to the sea." % carved)
	var share: float = world.terraform.shape(at, WAYS[does], world)
	if share == 0.0:
		return _no(NOTHING_TO_CHANGE[does])
	var line: String = LAND_LINES[does] % where
	_tell("god_land", line, at, [], [], near, world)
	return _yes("%s.%s" % [line, ONLY_A_LITTLE if share < A_LITTLE else ""])


func _on_villager(kind: Dictionary, wish: Dictionary, world: RefCounted) -> Dictionary:
	var villager := world.entities.get(wish.get("target", "")) as Villager
	if villager == null:
		return _no("It needs a villager.")
	if "step" in kind:
		return world.punishments.use(kind, villager, _one_line(wish), world)
	if kind["does"] == DREAM:
		return _send_dream(villager, _one_line(wish), world)
	return _heal(villager, world)


## What he wrote, on one line.
static func _one_line(wish: Dictionary) -> String:
	return " ".join(str(wish.get("text", "")).strip_edges().split("\n", false)).left(
		LONGEST_DREAM + 1
	)


## They have it the next time they sleep.
static func _send_dream(villager: Villager, dream: String, world: RefCounted) -> Dictionary:
	var name := villager.name.get_slice(" ", 0)
	if dream.is_empty():
		return _no("What should %s dream of?" % name)
	if dream.length() > LONGEST_DREAM:
		return _no("That's too long. It has at most %d characters." % LONGEST_DREAM)
	if world.ageing.is_small(villager):
		return _no("%s is too small to remember a dream." % name)
	if not villager.dream.is_empty():
		return _no("There's a dream waiting for %s already." % name)
	villager.dream = dream
	return _yes("%s will dream it the next time they sleep." % name)


func _show_omen(hour: int, world: RefCounted) -> Dictionary:
	if world.omens.is_planned():
		return _no("There are lights in the sky already, or soon.")
	world.omens.plan(hour, int(_rules["omen_minutes"]), world)
	if hour < 0:
		return _yes("Lights move across the sky.")
	return _yes("Lights will move across the sky at %02d:00." % hour)


func _on_place(kind: Dictionary, wish: Dictionary, world: RefCounted) -> Dictionary:
	var place := world.entities.get(wish.get("target", "")) as Place
	if place == null:
		return _no("It needs a place.")
	if kind["does"] == "bless_field":
		return _bless_field(place, world)
	return _bless_building(place, world)


func _on_nothing(kind: Dictionary, wish: Dictionary, world: RefCounted) -> Dictionary:
	if kind["does"] == OMEN:
		return _show_omen(int(wish.get("hour", -1)), world)
	return _on_weather(kind, world)


func _on_weather(kind: Dictionary, world: RefCounted) -> Dictionary:
	var weather: RefCounted = world.weather
	if not weather.is_on:
		return _no("There's no weather in this world.")
	var minutes := int(_rules["weather_minutes"])
	var does: String = kind["does"]
	if does == CALM_STORM:
		if not weather.calm(minutes, world):
			return _no("There's no storm to calm.")
	elif does == CLEAR_SKY:
		var hours := int(_rules["clear_hours"])
		if weather.stays(weather.CLEAR, world.tick + minutes + hours * MINUTES_PER_HOUR):
			return _no("The sky stays clear for longer than that already.")
		weather.change(weather.CLEAR, minutes, hours, world)
	elif does == BRING_RAIN:
		var is_winter: bool = world.calendar.season(world.tick) == weather.WINTER
		var falls: String = weather.SNOW if is_winter else weather.RAIN
		weather.change(falls, minutes, int(_rules["rain_hours"]), world)
	else:
		return _no("The world doesn't know how to do that yet.")
	return _tell_of_weather(does, world)


## Who asked for it knows, and who trusts the god believes it. The others call it luck.
func _tell_of_weather(does: String, world: RefCounted) -> Dictionary:
	var words: Array = WEATHER[does][0]
	var line: String = WEATHER[does][1]
	var asked: Array = world.requests.askers_about(words)
	var them: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool:
			return villager.id in asked or villager.trust >= _rules["believe_from"]
	)
	for villager: Villager in them:
		thank(villager, "god_weather", world)
	world.favor.helped(1.0, "", Vector2.INF, world)
	var more := {"cause": GOD, "them": them}
	world.happenings.tell("god_weather", "%s, and some say it was the god" % line, [], world, more)
	return _yes("%s: it takes about an hour." % DONE[does])


static func _no(why: String) -> Dictionary:
	return {"done": false, "text": why}


static func _yes(what: String) -> Dictionary:
	return {"done": true, "text": what}


func _give(kind: Dictionary, at: Vector2, count: int, world: RefCounted) -> Dictionary:
	if count > _rules["most"]:
		return _no("At most %d at once." % _rules["most"])
	if gifts.size() + kind["gives"].size() > MOST_GIFTS:
		return _no("There are too many gifts lying around already.")
	if not world.can_stand_on(at) or world.find_path(at, world.spots_at("well")[0]).is_empty():
		return _no("Nobody could get it there. Pick a free spot on the island.")
	at = at.snappedf(0.125)  # so that a save has it exactly
	var names := PackedStringArray()
	for item: String in kind["gives"]:
		var how_many: int = count if count > 0 else int(kind["gives"][item])
		_count += 1
		var gift := {"id": "gift_%d" % _count, "x": at.x, "z": at.y}
		gifts.append(gift.merged({"item": item, "count": how_many}))
		names.append(Items.count_text(item, how_many))
		world.favor.helped(how_many / float(kind["gives"][item]), item, at, world)
	var near := _place_near(at, world)
	var line := "The god left %s by %s" % [" and ".join(names), Wording.place(near.id, world)]
	_tell("god_gift", line, at, [], [], near, world)
	return _yes("%s." % line)


## Always works, against old age too (decision 0057).
func _heal(villager: Villager, world: RefCounted) -> Dictionary:
	var name := villager.name.get_slice(" ", 0)
	if maxi(maxi(villager.sick_until, villager.injured_until), villager.ill_until) == 0:
		return _no("%s is well already." % name)
	if world.farewells.is_final(villager):
		return _no("%s is at peace, and it's their time." % name)
	if villager.sick_until > 0:
		world.sickness.get_well(villager, world)
	villager.injured_until = 0
	villager.ill_until = 0
	world.requests.close_help(villager.id, world.requests.CARE)
	var line := "The god made %s well again" % name
	_tell("healed", line, villager.position, [villager], _home_of(villager, world), null, world)
	return _yes("%s." % line)


static func _home_of(villager: Villager, world: RefCounted) -> Array:
	return world.entities_of("villager").filter(
		func(other: Villager) -> bool: return other.house == villager.house
	)


func _bless_field(field: Place, world: RefCounted) -> Dictionary:
	if field not in Farming.fields(world):
		return _no("That isn't a field.")
	if field.crop.get("blessed", false):
		return _no("That field is blessed already.")
	if not world.farming.bless(field, _rules["harvest"], world):
		return _no("Nothing grows there before spring.")
	world.favor.helped(1.0, "", field.position, world)
	var line := "The god blessed %s" % Wording.place(field.id, world)
	_tell("blessing", line, field.position, [], [], field, world)
	return _yes("%s. Its harvest will be bigger this year." % line)


func _bless_building(site: Place, world: RefCounted) -> Dictionary:
	if site.is_built():
		return _no("That's finished already.")
	site.project["blessed_until"] = world.tick + int(_rules["build_hours"]) * MINUTES_PER_HOUR
	world.favor.helped(1.0, "", site.position, world)
	var line := "The god blessed the work on %s" % Wording.place(site.id, world)
	_tell("blessing", line, site.position, Construction.builders_of(site, world), [], site, world)
	return _yes("%s. It goes faster for a day." % line)


## How much faster a building goes up than usual.
func build_pace(site: Place, world: RefCounted) -> float:
	return _rules["build_pace"] if world.tick < site.project.get("blessed_until", 0) else 1.0


## `them` it's for. They and whoever stands near trust the god a little more.
func _tell(
	kind: String,
	line: String,
	at: Vector2,
	them: Array,
	home: Array,
	where: Place,
	world: RefCounted
) -> void:
	var seen_by: Array = world.entities_of("villager").filter(
		func(villager: Villager) -> bool:
			return villager in home or villager.position.distance_to(at) <= _rules["see_within"]
	)
	for villager: Villager in world.entities_of("villager"):
		if (villager in them or villager in seen_by) and not world.ageing.is_small(villager):
			thank(villager, kind, world)
	var ids := them.map(func(villager: Villager) -> String: return villager.id)
	var more := {"cause": GOD, "them": them, "near": seen_by}
	if where != null:
		more["where"] = where.id
	world.happenings.tell(kind, line, ids, world, more)


## Once a day for each kind of help, or fifty small gifts would be worth more than a big one.
func thank(villager: Villager, kind: String, world: RefCounted) -> void:
	if Punishments.is_withheld(villager, world):
		return  # it isn't for them
	var today: int = world.calendar.days_elapsed(world.tick)
	if today != _thanked_day:
		_thanked_day = today
		_thanked.clear()
	var ids: Array = _thanked.get_or_add(kind, [])
	if villager.id not in ids:
		ids.append(villager.id)
		villager.set_trust(villager.trust + _rules["trust"])


static func _place_near(at: Vector2, world: RefCounted) -> Place:
	var best: Place = null
	for place: Place in world.entities_of("place"):
		if best == null or place.position.distance_to(at) < best.position.distance_to(at):
			best = place
	return best


## A minute of free time: bringing gifts to a store. Returns false if there's nothing to do for
## them.
func spend(villager: Villager, world: RefCounted) -> bool:
	if villager.id in _bringing:
		if not villager.carrying.is_empty() and world.stores.put_away(villager, world):
			return true
		_bringing.erase(villager.id)
	var gift := _nearest(villager, world) if _is_free(villager, world) else {}
	if gift.is_empty():
		return false
	var at := Vector2(gift["x"], gift["z"])
	if villager.position.distance_to(at) > REACH:
		return villager.is_walking() or villager.walk_beside(at, BESIDE, world)
	if villager.is_walking():
		return true
	var count := mini(gift["count"], Items.carry(gift["item"]))
	world.stores.make(villager, gift["item"], count, world.stores.GIFT)
	gift["count"] -= count
	if gift["count"] == 0:
		gifts.erase(gift)
	_bringing.append(villager.id)
	return world.stores.put_away(villager, world)


func _is_free(villager: Villager, world: RefCounted) -> bool:
	return (
		not gifts.is_empty()
		and villager.carrying.is_empty()
		and not world.ageing.stays_home(villager)
		and not world.weather.is_storming()
	)


## The nearest gift that others aren't already on their way to for all of it.
func _nearest(villager: Villager, world: RefCounted) -> Dictionary:
	var best := {}
	var shortest: float = _rules["fetch_within"]
	for gift in gifts:
		var at := Vector2(gift["x"], gift["z"])
		var distance := villager.position.distance_to(at)
		if distance > shortest:
			continue
		var others := _on_their_way(at, villager, world)
		if others * Items.carry(gift["item"]) < gift["count"]:
			best = gift
			shortest = distance
	return best


static func _on_their_way(at: Vector2, villager: Villager, world: RefCounted) -> int:
	var count := 0
	for other: Villager in world.entities_of("villager"):
		if other != villager and other.is_walking() and other.destination.is_empty():
			count += int(other.standing_spot().distance_to(at) <= REACH)
	return count


func save_state() -> Dictionary:
	return {
		"gifts": gifts.duplicate(true),
		"bringing": _bringing.duplicate(),
		"count": _count,
		"thanked": _thanked.duplicate(true),
		"thanked_day": _thanked_day,
	}


func load_state(saved: Dictionary) -> void:
	gifts.clear()
	for gift: Dictionary in saved.get("gifts", []):
		gifts.append(gift.merged({"count": int(gift["count"])}, true))
	_bringing = saved.get("bringing", []).duplicate()
	_count = int(saved.get("count", 0))
	_thanked = saved.get("thanked", {}).duplicate(true)  # these two: new in #327
	_thanked_day = int(saved.get("thanked_day", -1))
