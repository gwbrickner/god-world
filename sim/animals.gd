extends RefCounted
## Chickens and sheep (#346, decisions 0046 and 0050). They're numbers in a pen, not things that
## walk around, so nearly everything happens once a day at midnight. A farmer gathers what they
## give and mends the fence. When it breaks, some get into a field until someone brings them
## back. The numbers are `animals` in the config.

const Ageing := preload("res://ageing.gd")
const Crafting := preload("res://crafting.gd")
const Families := preload("res://families.gd")
const Farming := preload("res://farming.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const PEN := "pen"
const TECH := "animal_husbandry"
const WELL := "well"
const SHEEP := "sheep"
const CHICKEN := "chicken"
const KINDS := [CHICKEN, SHEEP]

## The task of whoever works at a pen.
const HERD := "herd"

const NATURE := "nature"
const FIBRE := "fibre"
const WOOD := "wood"
const FOOD := "food"
const WINTER := 4
const MINUTES_PER_HOUR := 60
const DAYS_PER_YEAR := 40

## Everything adds up in steps this small, so that a save has it exactly.
const STEP := 1.0 / 1024.0

## The fence is mended from here down, with a piece of wood.
const MEND_BELOW := 0.6
const MEND_MINUTES := 40
const BRING_BACK_MINUTES := 30  # to catch them. After that they're led home.
const LEADS := "leads"

## Someone comes to gather once there's this much.
const WORTH_IT := {"eggs": 6.0, "wool": 4.0, "meat": 1.0}

const EMPTY_PEN := {
	SHEEP: 0,
	CHICKEN: 0,
	"eggs": 0.0,
	"wool": 0.0,
	"meat": 0,
	"fence": 1.0,
	"hungry_days": 0,
	"family": "",
	"loose": {},
}

var is_on := true

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["animals"]
	is_on = _rules["on"]


static func pens(world: RefCounted) -> Array:
	return world.entities_of("place").filter(
		func(place: Place) -> bool: return place.building == PEN and place.is_built()
	)


static func count_in(pen: Place) -> int:
	return pen.herd.get(SHEEP, 0) + pen.herd.get(CHICKEN, 0) + loose_from(pen)


static func loose_from(pen: Place) -> int:
	var loose: Dictionary = pen.herd.get("loose", {})
	return loose.get(SHEEP, 0) + loose.get(CHICKEN, 0)


static func count_all(world: RefCounted) -> int:
	return pens(world).reduce(func(sum: int, pen: Place) -> int: return sum + count_in(pen), 0)


## Whether the village should put up a pen: it knows how, isn't hungry, and has no room for more.
func wants_pen(world: RefCounted) -> bool:
	if not is_on or TECH not in world.techs.known or count_all(world) >= _rules["max"]:
		return false
	if Farming.days_of_food(world) < _rules["hungry_days"]:
		return false
	return world.entities_of("place").all(
		func(place: Place) -> bool:
			return (
				place.building != PEN or place.is_built() and count_in(place) >= _rules["per_pen"]
			)
	)


## Once a tick.
func step(world: RefCounted) -> void:
	if not is_on:
		return
	if world.tick % MINUTES_PER_HOUR == 0:
		for pen: Place in pens(world):
			_graze(pen, world)
	if world.calendar.minute_of_day(world.tick) != 0:
		return
	for pen: Place in pens(world):
		if pen.herd.is_empty():
			_open(pen, world)
		_day(pen, world)


func _open(pen: Place, world: RefCounted) -> void:
	pen.herd = EMPTY_PEN.duplicate(true)
	var keeper: Villager = world.self_build.keenest_builder(world)
	pen.herd["family"] = "" if keeper == null else keeper.family


func _day(pen: Place, world: RefCounted) -> void:
	var herd := pen.herd
	_may_arrive(pen, world)
	if herd[SHEEP] + herd[CHICKEN] == 0:
		return
	var is_fed := _feed(pen, world)
	if is_fed:
		herd["eggs"] = snappedf(herd["eggs"] + herd[CHICKEN] * _rules["eggs"], STEP)
		herd["wool"] = snappedf(herd["wool"] + herd[SHEEP] * _rules["wool"], STEP)
		for kind: String in KINDS:
			_may_breed(kind, pen, world)
	_may_slaughter(pen, world)
	var wear: float = _rules["fence_per_day"]
	if world.weather.had_storm_yesterday():
		wear += _rules["storm_wear"]
	herd["fence"] = maxf(snappedf(herd["fence"] - wear, STEP), 0.0)
	if herd["fence"] < _rules["breaks_below"] and loose_from(pen) == 0:
		if _roll(pen, "breaks", world) < _rules["break_chance"]:
			_break_out(pen, world)


## Chickens come to an empty pen first, and sheep to one that has none.
func _may_arrive(pen: Place, world: RefCounted) -> void:
	var herd := pen.herd
	var kind := CHICKEN if herd[CHICKEN] == 0 else SHEEP
	if herd[kind] > 0 or loose_from(pen) > 0 or _room(pen, world) < 3:
		return
	if _roll(pen, "come", world) >= _rules["arrive_chance"]:
		return
	var count := 2 + int(_roll(pen, "how many", world) < 0.5)
	herd[kind] = count
	var words := {CHICKEN: "chickens", SHEEP: "wild sheep"}
	var line := "%d %s were caught for the pen" % [count, words[kind]]
	world.happenings.tell("animals_came", line, [], world, {"where": pen.id})


func _room(pen: Place, world: RefCounted) -> int:
	return mini(int(_rules["per_pen"]) - count_in(pen), int(_rules["max"]) - count_all(world))


## They find their own food until winter. Then they eat fibre from the stores.
func _feed(pen: Place, world: RefCounted) -> bool:
	var herd := pen.herd
	if world.calendar.season(world.tick) != WINTER:
		herd["hungry_days"] = 0
		return true
	var need := 0.0
	for kind: String in KINDS:
		need += herd[kind] * _rules["winter_feed"][kind]
	var bundles := ceili(need)
	var store := _nearest_store(pen, FIBRE, bundles, world)
	if store != null:
		world.stores.use(store, FIBRE, bundles)
		herd["hungry_days"] = 0
		return true
	herd["hungry_days"] += 1
	if herd["hungry_days"] >= _rules["starve_days"]:
		var kind := SHEEP if herd[SHEEP] > 0 else CHICKEN
		herd[kind] -= 1
		var line := "A %s in the pen died of hunger" % kind
		world.happenings.tell("animal_died", line, [], world, {"where": pen.id, "cause": NATURE})
	return false


static func _nearest_store(pen: Place, item: String, count: int, world: RefCounted) -> Place:
	var best: Place = null
	for place: Place in world.entities_of("place"):
		if world.stores.available(place.id, item, world) < maxi(count, 1):
			continue
		var distance := place.position.distance_to(pen.position)
		if best == null or distance < best.position.distance_to(pen.position):
			best = place
	return best


func _may_breed(kind: String, pen: Place, world: RefCounted) -> void:
	if pen.herd[kind] < 2 or _room(pen, world) < 1:
		return
	if _roll(pen, "%s born" % kind, world) < _rules["breed_chance"] * pen.herd[kind]:
		pen.herd[kind] += 1


## Late in autumn, or when food is short, one animal a day. Enough to breed always stay.
func _may_slaughter(pen: Place, world: RefCounted) -> void:
	var day: int = world.calendar.days_elapsed(world.tick) % DAYS_PER_YEAR
	var is_time: bool = day >= _rules["meat_from_day"] and day < _rules["meat_until_day"]
	var is_hungry: bool = Farming.days_of_food(world) < _rules["hungry_days"]
	if not is_time and not is_hungry:
		return
	for kind: String in [SHEEP, CHICKEN]:
		if pen.herd[kind] > _rules["keep"]:
			pen.herd[kind] -= 1
			pen.herd["meat"] += int(_rules["meat"][kind])
			_tell_slaughter(kind, pen, world)
			return


## Once a season is enough.
func _tell_slaughter(kind: String, pen: Place, world: RefCounted) -> void:
	var season: int = world.calendar.seasons_elapsed(world.tick)
	if pen.herd.get("told", -1) == season:
		return
	pen.herd["told"] = season
	var family: String = pen.herd["family"]
	var who := "The village" if family.is_empty() else "The %s" % Families.plural(family)
	var why := (
		" for the winter" if world.calendar.season(world.tick) > 2 else ", because food is short"
	)
	world.happenings.tell(
		"slaughter", "%s slaughtered a %s%s" % [who, kind, why], [], world, {"where": pen.id}
	)


## Some get out, into the nearest field that has something on it.
func _break_out(pen: Place, world: RefCounted) -> void:
	var fields: Array = Farming.fields(world).filter(
		func(field: Place) -> bool: return field.crop["state"] in ["growing", "ripe"]
	)
	if fields.is_empty():
		return
	fields.sort_custom(
		func(a: Place, b: Place) -> bool:
			return a.position.distance_to(pen.position) < b.position.distance_to(pen.position)
	)
	var field: Place = fields[0]
	var loose := {"field": field.id, SHEEP: 0, CHICKEN: 0}
	for i in int(_rules["loose_most"]):
		var kind := SHEEP if pen.herd[SHEEP] > 0 and i % 2 == 0 else CHICKEN
		if pen.herd[kind] > 0:
			pen.herd[kind] -= 1
			loose[kind] += 1
	pen.herd["loose"] = loose
	var line := "The fence of the pen broke, and the animals got into the %s" % field.label
	world.happenings.tell("animals_loose", line, [], world, {"where": field.id})
	_make_someone_angry(field, pen, world)


## Whoever tended it this year minds, if the pen isn't their own family's.
func _make_someone_angry(field: Place, pen: Place, world: RefCounted) -> void:
	var tender := world.entities.get(field.crop.get("by", "")) as Villager
	if tender == null or tender.family == pen.herd["family"]:
		return
	for villager: Villager in world.entities_of("villager"):
		if villager.family == pen.herd["family"] and world.routine.work.is_worker(villager):
			world.feuds.add(tender, villager, _rules["grudge"], world)
			return


## Loose animals eat a bit of the field every hour, until it's bare.
func _graze(pen: Place, world: RefCounted) -> void:
	if loose_from(pen) == 0:
		return
	var field := world.entities.get(pen.herd["loose"]["field"]) as Place
	if field == null or field.crop["state"] not in ["growing", "ripe"]:
		_bring_back(pen)
		return
	var eaten: float = _rules["eats_per_hour"]
	if field.crop["state"] == "ripe":
		field.crop["left"] = maxi(field.crop["left"] - int(eaten), 0)
	else:
		var share := snappedf(eaten / world.farming.usual_harvest(), STEP)
		field.crop["weather"] = field.crop.get("weather", 0.0) - share


static func _bring_back(pen: Place) -> void:
	for kind: String in KINDS:
		pen.herd[kind] += pen.herd["loose"][kind]
	pen.herd["loose"] = {}


static func _roll(pen: Place, about: String, world: RefCounted) -> float:
	return Ageing.roll(pen.id, "%s %d" % [about, world.calendar.days_elapsed(world.tick)], world)


static func has_work(pen: Place, world: RefCounted) -> bool:
	if pen.herd.is_empty():
		return false
	if loose_from(pen) > 0 or _can_mend(pen, world):
		return true
	return WORTH_IT.keys().any(func(what: String) -> bool: return pen.herd[what] >= WORTH_IT[what])


## Without any wood the fence has to wait, and whoever would mend it can fetch some instead.
static func _can_mend(pen: Place, world: RefCounted) -> bool:
	return (
		pen.herd["fence"] < MEND_BELOW
		and world.entities_of("place").any(
			func(place: Place) -> bool: return world.stores.available(place.id, WOOD, world) > 0
		)
	)


## For a farmer with nothing to do in the fields. {} if there's nothing at the pens either.
func task_for(villager: Villager, world: RefCounted) -> Dictionary:
	if not is_on:
		return {}
	var free := pens(world).filter(
		func(pen: Place) -> bool:
			return has_work(pen, world) and not _is_taken(pen, villager, world)
	)
	var pen: Place = Place.nearest(free, villager, world)
	return {} if pen == null else {"id": HERD, "target": pen.id, "until_tick": 0}


static func _is_taken(pen: Place, villager: Villager, world: RefCounted) -> bool:
	return world.entities_of("villager").any(
		func(other: Villager) -> bool:
			return (
				other != villager
				and other.task.get("id") == HERD
				and other.task["target"] == pen.id
			)
	)


## One tick of work at a pen, for someone who isn't on the way to do it. Returns false once
## there's nothing left for them to do.
func step_work(villager: Villager, task: Dictionary, is_time_up: bool, world: RefCounted) -> bool:
	var pen: Place = world.entities[task["target"]]
	if task.get(LEADS, false):
		return _lead_home(villager, task, pen, world)  # also when their day is over
	var is_mending: bool = (
		pen.herd["fence"] < MEND_BELOW
		and (villager.carrying.get(WOOD, 0) > 0 or villager.reserved.get("item") == WOOD)
	)
	var is_done := not is_mending and not has_work(pen, world)
	if task.get("has_goods", false) or is_time_up or is_done:
		return not villager.carrying.is_empty() and world.stores.put_away(villager, world)
	if loose_from(pen) > 0:
		return _drive_back(villager, task, pen, world)
	if is_mending or _can_mend(pen, world):
		return _mend(villager, task, pen, world)
	if villager.place != pen.id:
		return villager.walk_to(pen.id, world)
	_gather(villager, pen, world)
	task["has_goods"] = true
	return true


func _drive_back(villager: Villager, task: Dictionary, pen: Place, world: RefCounted) -> bool:
	var field_id: String = pen.herd["loose"]["field"]
	if villager.place != field_id:
		return villager.walk_to(field_id, world)
	task["minutes"] = task.get("minutes", 0) + 1
	if task["minutes"] >= BRING_BACK_MINUTES:
		task.erase("minutes")
		task[LEADS] = true
	return true


## All of them go along to the pen: a sheep on a rope, and the others with it (#630).
func _lead_home(villager: Villager, task: Dictionary, pen: Place, world: RefCounted) -> bool:
	if loose_from(pen) > 0:
		if villager.place != pen.id and villager.walk_to(pen.id, world):
			return true
		_bring_back(pen)
	task.erase(LEADS)
	return true


static func is_leading(villager: Villager) -> bool:
	return villager.task.get("id") == HERD and villager.task.get(LEADS, false)


func _mend(villager: Villager, task: Dictionary, pen: Place, world: RefCounted) -> bool:
	if villager.carrying.keys().any(func(item: String) -> bool: return item != WOOD):
		return world.stores.put_away(villager, world)
	if villager.carrying.get(WOOD, 0) == 0:
		return Crafting.fetch(villager, WOOD, 1, world)
	if villager.place != pen.id:
		return villager.walk_to(pen.id, world)
	task["minutes"] = task.get("minutes", 0) + 1
	if task["minutes"] >= MEND_MINUTES:
		task.erase("minutes")
		world.stores.use(villager, WOOD, 1)
		pen.herd["fence"] = 1.0
	return true


## All that's there now goes in their hands.
static func _gather(villager: Villager, pen: Place, world: RefCounted) -> void:
	var herd := pen.herd
	var eggs := floori(herd["eggs"])
	var wool := floori(herd["wool"])
	if eggs > 0:
		world.stores.make(villager, FOOD, eggs, "eggs")
	if herd["meat"] > 0:
		world.stores.make(villager, FOOD, herd["meat"], "meat")
	if wool > 0:
		world.stores.make(villager, FIBRE, wool)
	herd["eggs"] -= eggs
	herd["wool"] -= wool
	herd["meat"] = 0


## For example "bringing back the animals", for someone at work for a pen.
static func doing_text(pen: Place) -> String:
	if loose_from(pen) > 0:
		return "bringing back the animals"
	return (
		"mending the fence"
		if pen.herd.get("fence", 1.0) < MEND_BELOW
		else "looking after the animals"
	)


## As `pens` in a snapshot.
static func describe(world: RefCounted) -> Array:
	var described := []
	for pen: Place in pens(world):
		if pen.herd.is_empty():
			continue
		var known := {"place": pen.id, SHEEP: pen.herd[SHEEP], CHICKEN: pen.herd[CHICKEN]}
		known["fence"] = pen.herd["fence"]
		if loose_from(pen) > 0:
			known["loose"] = pen.herd["loose"]
		described.append(known)
	return described
