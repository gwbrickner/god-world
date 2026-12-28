extends RefCounted
## The simulated world. `step()` is the only thing that moves time forward,
## and it never reads real time (core rule 4).

## Things villagers remember (see memories.gd). Each happens on the same tick at
## both detail levels.
signal talk_started(world: RefCounted, a: Villager, b: Villager)
signal talk_ended(world: RefCounted, a: Villager, b: Villager)
## A new season made them a year older, or more (see ageing.gd).
signal birthday(world: RefCounted, villager: Villager)
## Someone was ill of old age, and `carer` pulled them through.
signal recovered(world: RefCounted, villager: Villager, carer: Villager)
signal was_hurt(world: RefCounted, villager: Villager)
## Something changed between two villagers who court or did (see courting.gd). `event` is one
## of its events, and `a` is who asked or ended it.
signal courtship(world: RefCounted, a: Villager, b: Villager, event: String)
## Two villagers got married, and `guests` were there.
signal wedding(world: RefCounted, a: Villager, b: Villager, guests: Array)
## A married couple moved in together.
signal moved_in(world: RefCounted, a: Villager, b: Villager, house: Place)
signal child_expected(world: RefCounted, a: Villager, b: Villager)
signal child_born(world: RefCounted, child: Villager)
## Someone died (see deaths.gd). `one` is what's kept of them, and `mourners` who was close.
signal died(world: RefCounted, one: Dictionary, mourners: Array)
signal need_got_urgent(world: RefCounted, villager: Villager, need: Dictionary)

## The god answered a request on the board (see requests.gd): "yes", "no" or "build_it".
signal request_answered(world: RefCounted, request: Dictionary, reply: String)

## The game now has what a request asked for. `line` is what the askers remember.
signal request_made(world: RefCounted, request: Dictionary, line: String)

## `order` is as in Villager.order, and `outcome` is one from pushback.gd.
signal order_answered(world: RefCounted, villager: Villager, order: Dictionary, outcome: String)
signal goal_reached(world: RefCounted, villager: Villager, goal: Dictionary)

## A villager is up and has no plan for the day yet. Once per villager and day.
signal day_started(world: RefCounted, villager: Villager)

## A villager goes to bed. Once per villager and day.
signal day_ended(world: RefCounted, villager: Villager)

## A new day starts, at 0:00.
signal midnight(world: RefCounted)

## Something was told (happenings.gd). `memory` is the kind the brain gets, and `heard` says how
## strongly who remembers it.
signal happened(world: RefCounted, one: Dictionary, memory: String, heard: Dictionary)

## A tick is over, and everything in it has happened.
signal minute_passed(world: RefCounted)
## A scholar gets a thought for a new idea. A few times each working day.
signal idea_due(world: RefCounted, villager: Villager)

## What a scholar tried worked, and the others have seen it (studies.gd).
signal study_worked(world: RefCounted, villager: Villager, study: Dictionary)

const Ageing := preload("res://ageing.gd")
const Animal := preload("res://animal.gd")
const Animals := preload("res://animals.gd")
const BareFields := preload("res://bare_fields.gd")
const Belongings := preload("res://belongings.gd")
const Births := preload("res://births.gd")
const Calendar := preload("res://calendar.gd")
const Carts := preload("res://carts.gd")
const Chronicle := preload("res://chronicle.gd")
const Cold := preload("res://cold.gd")
const Courting := preload("res://courting.gd")
const Entity := preload("res://entity.gd")
const Families := preload("res://families.gd")
const Farewells := preload("res://farewells.gd")
const Farming := preload("res://farming.gd")
const Favor := preload("res://favor.gd")
const FoodYear := preload("res://food_year.gd")
const Households := preload("res://households.gd")
const Levelling := preload("res://levelling.gd")
const PathFinder := preload("res://path_finder.gd")
const Omens := preload("res://omens.gd")
const Punishments := preload("res://punishments.gd")
const LanternBoats := preload("res://lantern_boats.gd")
const Letters := preload("res://letters.gd")
const Planting := preload("res://planting.gd")
const Rebuilding := preload("res://rebuilding.gd")
const Ruins := preload("res://ruins.gd")
const Terraform := preload("res://terraform.gd")
const Powers := preload("res://powers.gd")
const Mistakes := preload("res://mistakes.gd")
const Newcomers := preload("res://newcomers.gd")
const Pets := preload("res://pets.gd")
const Place := preload("res://place.gd")
const Deaths := preload("res://deaths.gd")
const Debts := preload("res://debts.gd")
const Pushback := preload("res://pushback.gd")
const Requests := preload("res://requests.gd")
const Relationships := preload("res://relationships.gd")
const Routine := preload("res://routine.gd")
const Tools := preload("res://tools.gd")
const SelfBuild := preload("res://self_build.gd")
const Evenings := preload("res://evenings.gd")
const Feuds := preload("res://feuds.gd")
const Floods := preload("res://floods.gd")
const Geese := preload("res://geese.gd")
const Ground := preload("res://ground.gd")
const Looks := preload("res://looks.gd")
const Guilds := preload("res://guilds.gd")
const Light := preload("res://light.gd")
const Happenings := preload("res://happenings.gd")
const Habits := preload("res://habits.gd")
const Reputation := preload("res://reputation.gd")
const Rats := preload("res://rats.gd")
const Overuse := preload("res://overuse.gd")
const Taboos := preload("res://taboos.gd")
const Studies := preload("res://studies.gd")
const Talks := preload("res://talks.gd")
const Eras := preload("res://eras.gd")
const Techs := preload("res://techs.gd")
const Sickness := preload("res://sickness.gd")
const Diet := preload("res://diet.gd")
const Tide := preload("res://tide.gd")
const Tiredness := preload("res://tiredness.gd")
const Accidents := preload("res://accidents.gd")
const Shelter := preload("res://shelter.gd")
const Starts := preload("res://starts.gd")
const Stores := preload("res://stores.gd")
const Villager := preload("res://villager.gd")
const Water := preload("res://water.gd")
const Wealth := preload("res://wealth.gd")
const Weather := preload("res://weather.gd")
const WiderIsland := preload("res://wider_island.gd")
const Wilds := preload("res://wilds.gd")

## Two villagers never choose to stand closer together than this, in meters.
const PERSONAL_SPACE := 0.5

## How many spots around a villager to consider when joining them.
const SPOTS_BESIDE := 16

## For tests: the id that every new world gets, instead of one of its own.
static var fixed_id := ""

## Game minutes since the world began. Read-only outside this class.
var tick: int:
	get:
		return _tick

## Names the save file. Never changes for the life of the world.
var world_id := ""
var calendar: Calendar

var relationships: Relationships

## Decides which orders villagers think about first.
var pushback: Pushback

## The goods in the village.
var stores: Stores

var requests: Requests
var chronicle := Chronicle.new()
var ageing: Ageing
var deaths: Deaths
var courting: Courting
var births: Births
var farming: Farming
var rebuilding: Rebuilding
var ruins: Ruins
var self_build: SelfBuild
var carts := Carts.new()
var wilds: Wilds
var techs: Techs
var eras := Eras.new()
var overuse: Overuse
var rats: Rats
var evenings: Evenings
var habits: Habits
var reputation: Reputation
var feuds: Feuds
var guilds: Guilds
var light: Light
var studies: Studies
var talks: Talks
var happenings: Happenings
var weather: Weather
var ground: Ground
var floods: Floods
var cold: Cold
var taboos: Taboos
var mistakes: Mistakes
var tide: Tide
var animals: Animals
var pets: Pets
var geese: Geese
var belongings: Belongings
var debts: Debts
var wealth: Wealth
var newcomers: Newcomers
var water: Water
var powers: Powers
var omens := Omens.new()
var punishments: Punishments
var terraform: Terraform
var planting: Planting
var lantern_boats := LanternBoats.new()
var farewells := Farewells.new()

## Family id -> its number for good, see families.gd.
var family_numbers: Dictionary[String, int] = {}
var letters: Letters
var favor: Favor
var food_year: FoodYear
var tiredness: Tiredness
var accidents: Accidents
var diet: Diet
var sickness: Sickness

var tools: Tools

## Decides what villagers do. Without one they only finish walks they're on.
var routine: Routine
var island_radius := 0.0  # meters
var walk_speed := 0.0  # meters per tick

## The light detail level, for when nobody is watching (decision 0016): walking
## villagers aren't moved until they arrive. Everything still happens on the same
## tick as at full detail. Not saved. Change it with set_light(), between ticks.
var is_light: bool:
	get:
		return _is_light

## How it began: a file in content/starts/. Never changes either.
var start := Starts.VILLAGE

## Entity id -> Entity.
var entities: Dictionary[String, Entity] = {}

var _lists := {}  # kind -> its entities, see entities_of()
var _listed := 0  # how many entities there were for them

var _tick := 0
var _is_light := false

## Kind -> Callable that returns a new, empty Entity of that kind.
var _kinds: Dictionary[String, Callable] = {}

## Built from the places when first needed, and it grows with them.
var _path_finder: PathFinder

## Places that _path_finder doesn't have yet: a place is spawned before it's put
## somewhere.
var _new_places: Array[Place] = []


func _init(config: Dictionary) -> void:
	calendar = Calendar.new(config)
	island_radius = config["island_radius"]
	walk_speed = config["walk_speed"]
	relationships = Relationships.new(config["relationships"])
	stores = Stores.new(config)
	requests = Requests.new(config)
	ageing = Ageing.new(config)
	deaths = Deaths.new(config)
	courting = Courting.new(config)
	births = Births.new(config)
	farming = Farming.new(config)
	rebuilding = Rebuilding.new(config)
	ruins = Ruins.new(config)
	self_build = SelfBuild.new(config)
	techs = Techs.new(config)
	wilds = Wilds.new(config)
	overuse = Overuse.new(config)
	rats = Rats.new(config)
	evenings = Evenings.new(config)
	habits = Habits.new(config)
	reputation = Reputation.new(config)
	feuds = Feuds.new(config)
	guilds = Guilds.new(config)
	light = Light.new(config)
	studies = Studies.new(config)
	talks = Talks.new(config)
	happenings = Happenings.new(config)
	weather = Weather.new(config)
	ground = Ground.new(config)
	floods = Floods.new(config)
	cold = Cold.new(config)
	taboos = Taboos.new(config)
	mistakes = Mistakes.new(config)
	tide = Tide.new(config)
	animals = Animals.new(config)
	pets = Pets.new(config)
	geese = Geese.new(config)
	belongings = Belongings.new(config)
	debts = Debts.new(config)
	wealth = Wealth.new(config)
	newcomers = Newcomers.new(config)
	water = Water.new(config)
	powers = Powers.new(config)
	food_year = FoodYear.new(config)
	day_started.connect(omens.on_day_started)
	punishments = Punishments.new(config)
	terraform = Terraform.new(config)
	planting = Planting.new(config)
	letters = Letters.new(config)
	happened.connect(letters.hear)
	ground.wade = config["terraform"]["wade"]
	order_answered.connect(punishments.on_order_answered)
	favor = Favor.new(config)
	happened.connect(favor.on_happened)
	tiredness = Tiredness.new(config)
	accidents = Accidents.new(config)
	diet = Diet.new(config)
	sickness = Sickness.new(config)
	tools = Tools.new(config["economy"])
	pushback = Pushback.new(config["pushback"])
	# Not `Place.new` itself: that doesn't compile in an exported release (#98).
	register_kind("place", func() -> Entity: return Place.new())
	register_kind("animal", func() -> Entity: return Animal.new())
	register_kind("villager", _new_villager.bind(config["pushback"]))
	world_id = fixed_id
	if world_id.is_empty():
		world_id = Crypto.new().generate_random_bytes(8).hex_encode()


## With what everyone feels about the god at first, also for villagers from a save
## made before that was kept (#115).
static func _new_villager(feelings: Dictionary) -> Entity:
	var villager := Villager.new()
	villager.set_trust(feelings["start_trust"])
	villager.set_fear(feelings["start_fear"])
	return villager


## Runs exactly one tick (one game minute).
func step() -> void:
	_tick += 1
	weather.step(self)
	ground.step(self)
	floods.step(self)
	tide.step(self)
	for id in entities:
		entities[id].step(self)
	ageing.step(self)
	farewells.step(self)
	lantern_boats.step(self)
	deaths.step(self)
	courting.step(self)
	Households.step(self)
	Shelter.step(self)
	births.step(self)
	newcomers.step(self)
	stores.step(self)
	rats.step(self)
	farming.step(self)
	wilds.step(self)
	BareFields.step(self)
	animals.step(self)
	pets.step(self)
	geese.step(self)
	overuse.step(self)
	self_build.step(self)
	rebuilding.step(self)
	ruins.step(self)
	requests.step(self)
	light.step(self)
	water.step(self)
	favor.step(self)
	omens.step(self)
	punishments.step(self)
	terraform.step(self)
	planting.step(self)
	letters.step(self)
	food_year.step(self)
	belongings.step(self)
	debts.step(self)
	wealth.step(self)
	cold.step(self)
	studies.step(self)
	if routine != null:
		routine.step(self)
	carts.step(self)
	techs.step(self)
	eras.step(self)
	reputation.step(self)
	feuds.step(self)
	guilds.step(self)
	taboos.step(self)
	tiredness.step(self)
	accidents.step(self)
	sickness.step(self)
	habits.step(self)
	if calendar.minute_of_day(_tick) == 0:
		midnight.emit(self)
	minute_passed.emit(self)


## Also right after loading a save, which may have been made at either level.
func set_light(light: bool) -> void:
	_is_light = light
	for villager: Villager in entities_of("villager"):
		villager.settle(self)


## Whether it's time to sleep. Never without a routine.
func is_bedtime() -> bool:
	return routine != null and routine.is_bedtime(calendar.minute_of_day(_tick))


func time_text() -> String:
	return calendar.time_text(_tick)


## Every kind must be registered before a save that contains it is loaded.
func register_kind(kind: String, factory: Callable) -> void:
	_kinds[kind] = factory


## Makes an empty entity of a registered kind and adds it to the world.
func spawn(kind: String, id: String) -> Entity:
	assert(kind in _kinds, "unregistered kind: %s" % kind)
	assert(id not in entities, "duplicate entity: %s" % id)
	var entity: Entity = _kinds[kind].call()
	entity.kind = kind
	entity.id = id
	entities[id] = entity
	_lists.clear()
	if entity is Place:
		entity.look = Place.look_from("%s %s" % [world_id, id])
		_new_places.append(entity)  # its content comes later, see _paths()
	return entity


## Only for a site that nobody will finish. Villagers find their ways without it from now on.
func remove_place(place: Place) -> void:
	entities.erase(place.id)
	_lists.clear()
	_path_finder = null
	_new_places.assign(entities_of("place"))


## A list of their own, in the order they came. They're asked for many times a tick, so they're
## kept until somebody comes or goes.
func entities_of(kind: String) -> Array[Entity]:
	if entities.size() != _listed:
		_lists.clear()
		_listed = entities.size()
	if kind not in _lists:
		var found: Array[Entity] = []
		for id in entities:
			if entities[id].kind == kind:
				found.append(entities[id])
		_lists[kind] = found
	return _lists[kind].duplicate()


## Points around a place where a villager can stand.
func spots_at(place_id: String) -> PackedVector2Array:
	var place := entities.get(place_id) as Place
	if place == null or place.wild.is_empty():
		return _paths().spots_at(place_id)
	var spots := PackedVector2Array()  # around the nearest to the well
	for i in SPOTS_BESIDE:
		var spot := (
			place.position + Vector2.from_angle(TAU * i / SPOTS_BESIDE) * Villager.AT_A_THING
		)
		if _paths().can_stand_on(spot):
			spots.append(spot)
	return spots


## After places became names for wild things: nobody walks around them any more.
func forget_paths() -> void:
	_path_finder = null
	_new_places.assign(entities_of("place"))


## The spot at a place closest to `near` that nobody else stands on or is
## walking to. If the place is full, the closest one.
func free_spot_at(place_id: String, near: Vector2, villager: Villager) -> Vector2:
	var spots := spots_at(place_id)
	var free := _free_spots(spots, villager)
	return _closest(spots if free.is_empty() else free, near)


## A free spot `distance` meters from a point, on the side closest to this villager.
## Vector2.INF if there's no room.
func free_spot_beside(at: Vector2, distance: float, villager: Villager) -> Vector2:
	var spots := PackedVector2Array()
	for i in SPOTS_BESIDE:
		var spot := at + Vector2.from_angle(TAU * i / SPOTS_BESIDE) * distance
		if _paths().can_stand_on(spot):
			spots.append(spot)
	return _closest(_free_spots(spots, villager), villager.position)


## The closest spot at any of these places that nobody else has and that `goal` can
## be reached from. Vector2.INF if there's none.
func free_spot_near(place_ids: Array, villager: Villager, goal: Vector2) -> Vector2:
	var spots := PackedVector2Array()
	for id: String in place_ids:
		spots.append_array(spots_at(id))
	var reachable := PackedVector2Array()
	for spot in spots:
		if not find_path(spot, goal).is_empty():
			reachable.append(spot)
	var free := _free_spots(reachable, villager)
	return _closest(reachable if free.is_empty() else free, villager.position)


func can_stand_on(point: Vector2) -> bool:
	return _paths().can_stand_on(point)


## Whether nothing is in the way on a straight line between two points.
func is_clear(from: Vector2, to: Vector2) -> bool:
	return _paths().is_clear(from, to)


## The points to walk through between two points. Empty if there's no way.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	return _paths().find_path(from, to)


## Whether find_path() would find a way, found more quickly.
func has_path(from: Vector2, to: Vector2) -> bool:
	return _paths().has_path(from, to)


## Replaces this world's state with a loaded save (see SaveStore.read()).
## Returns an error message, and changes nothing, if the save can't be used.
func restore(save: Dictionary) -> String:
	var is_wider := WiderIsland.is_for(save)  # new in #728
	var saved := WiderIsland.convert(save, island_radius) if is_wider else save
	var saved_tick: int = saved["tick"]
	if saved_tick < _tick:
		return "the save is at tick %d, behind this world's tick %d" % [saved_tick, _tick]
	for row: Dictionary in saved["entities"]:
		if row["kind"] not in _kinds:
			return "entity %s has unknown kind '%s'" % [row["id"], row["kind"]]
	world_id = saved["world_id"]
	_tick = saved_tick
	entities.clear()
	_lists.clear()
	_path_finder = null
	_new_places.clear()
	for row: Dictionary in saved["entities"]:
		var entity := spawn(row["kind"], row["id"])
		entity.load_state(row["state"])
		if entity is Villager and "birth_tick" not in row["state"]:
			ageing.set_birth_tick(entity, self)
	relationships.load_rows(saved.get("relationships", []))
	relationships.load_stage_rows(saved.get("stages", []))
	deaths.load_rows(saved.get("dead", []))
	courting.load_rows(saved.get("courting", []))
	births.load_rows(saved.get("births", []))
	stores.load_rows(saved.get("goods", []))
	stores.has_starting_stock = saved.get("has_starting_stock", false)
	start = saved.get("start", Starts.VILLAGE)  # new in #385
	var rows: Array = saved.get("requests", [])
	requests.load_rows(rows, saved.get("requests_made", rows.size()))
	chronicle.load_rows(saved.get("chronicle", []))
	chronicle.load_history(saved.get("history", []))
	chronicle.load_news(saved.get("news", []))
	techs.load_rows(saved.get("techs", []))
	techs.idea_seasons.clear()
	for id: String in saved.get("tech_ideas", {}):  # new in #311
		techs.idea_seasons[id] = int(saved["tech_ideas"][id])
	techs.ideas_told.clear()
	for id: String in saved.get("tech_ideas_told", {}):  # new in #439
		techs.ideas_told[id] = int(saved["tech_ideas_told"][id])
	eras.load_state(saved.get("eras", {}))  # new in #312
	farming.load_seed(saved.get("seed", {}))  # new in #318
	reputation.load_state(saved.get("reputation", {}), self)  # new in #338
	feuds.load_state(saved.get("feuds", {}))  # new in #339
	weather.load_state(saved.get("weather", {}))  # new in #344
	ground.load_state(saved.get("ground", {}))  # new in #381
	floods.load_state(saved.get("floods", {}))  # new in #345
	taboos.load_state(saved.get("taboos", {}))  # these two: new in #342
	mistakes.load_rows(saved.get("mistakes", []))
	tide.load_rows(saved.get("finds", []))  # new in #343
	geese.load_state(saved.get("geese", {}))  # these two: new in #347
	pets.last_bark_day = saved.get("last_bark_day", -99)
	belongings.load_rows(saved.get("things", []), self)  # new in #348
	debts.load_state(saved.get("debts", {}))  # new in #349
	newcomers.load_state(saved.get("newcomers", {}))  # new in #356
	water.load_state(saved.get("water", {}))  # new in #350
	powers.load_state(saved.get("powers", {}))  # new in #326
	omens.load_state(saved.get("omens", {}))  # new in #329
	farewells.load_state(saved.get("farewells", []))  # new in #533
	lantern_boats.load_state(saved.get("lantern_boats", {}))  # new in #470
	letters.load_state(saved.get("letters", {}))  # new in #333
	planting.load_state(saved.get("planting", {}))  # new in #351
	terraform.load_state(saved.get("terraform", {}))  # new in #331
	favor.load_state(saved.get("favor", {}))  # new in #327
	food_year.load_state(saved.get("food_year", {}))  # new in #351
	stores.food_today = food_year.today_from(saved.get("food_year", {}))
	if not ground.is_made():
		ground.make(self)
	elif not ground.is_flat:
		Levelling.flatten_buildings(self, ground)
	guilds.masters = saved.get("guilds", {}).duplicate()  # new in #340
	sickness.is_outbreak = saved.get("is_outbreak", false)  # new in #317
	self_build.is_on = saved.get("self_build_on", self_build.is_on)  # new in #302
	self_build.wanted.assign(saved.get("wanted_buildings", []))  # new in #706
	talks.load_state(saved.get("talks", {}))  # new in #770
	studies.load_state(saved.get("studies", {}))  # new in #733
	carts.load_state(saved.get("carts", {}))  # new in #709
	self_build.stopped.clear()
	for building: String in saved.get("self_build_stopped", {}):
		self_build.stopped[building] = int(saved["self_build_stopped"][building])
	if saved["entities"].any(_knows_no_looks):  # new in #382
		Looks.give_all(self)
	family_numbers.clear()
	for family: String in saved.get("family_numbers", {}):  # new in #533
		family_numbers[family] = int(saved["family_numbers"][family])
	Families.number_all(self)
	if is_wider:
		WiderIsland.settle(save, self)
	wilds.load_state(saved.get("wilds", {}))  # new in #727
	if not wilds.is_made():
		wilds.make(self)
	return ""


static func _knows_no_looks(row: Dictionary) -> bool:
	return row["kind"] == "villager" and "looks" not in row["state"]


## The spots with nobody else on them or on their way there.
func _free_spots(spots: PackedVector2Array, villager: Villager) -> PackedVector2Array:
	var free := PackedVector2Array()
	var standing := PackedVector2Array()  # once, not for every spot
	for other: Villager in entities_of("villager"):
		if other != villager:
			standing.append(other.standing_spot())
	for spot in spots:
		var is_free := true
		for there in standing:
			if there.distance_to(spot) < PERSONAL_SPACE:
				is_free = false
				break
		if is_free:
			free.append(spot)
	return free


func _closest(spots: PackedVector2Array, near: Vector2) -> Vector2:
	var best := Vector2.INF
	for spot in spots:
		if near.distance_squared_to(spot) < near.distance_squared_to(best):
			best = spot
	return best


func _paths() -> PathFinder:
	if _path_finder == null:
		_path_finder = PathFinder.new(island_radius, [])
	for place in _new_places:
		if not place.wild.is_empty():
			continue  # only a name for things that grow anywhere (#727)
		_path_finder.add_place(place)
	_new_places.clear()
	return _path_finder
