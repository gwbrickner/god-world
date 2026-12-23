extends RefCounted
## A village of 15, or more, for long runs without a model: 11 adults, 2 children and 2 elders, and
## more like them. Without a model nobody courts, so there are no births, and their ages are held
## where they are, because otherwise the village would die out. Only hunger and hazards can
## shrink it. For one that grows, give `births` a `max_villagers` in the changes: boats bring people
## then, and babies are born who never grow up.

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const VILLAGERS := 15
const HOMES := ["holt_house", "fenn_house", "reed_house"]
const NEW_AGES := [30, 24, 35, 28, 40, 10, 63]

var world: World
var config: Dictionary

var _ages: Dictionary[String, float] = {}
var _lives := false


## `changes` go over content/config/world.json, like {"accidents": {"on": false}}. Another `luck`
## is another world: the same one is as lucky with a hazard on as off.
## With `lives` they get older, die of old age and marry, all as in the real config.
func _init(
	changes: Dictionary, luck := "big village", villagers := VILLAGERS, lives := false
) -> void:
	config = Content.load_object("config", "world").duplicate(true)
	for block: String in changes:
		config[block].merge(changes[block], true)
	_lives = lives
	if not lives and "max_villagers" not in changes.get("births", {}):
		config["births"]["max_villagers"] = 0
	if not lives:
		config["ageing"]["death_chance_per_year"] = 0.0
	world = NewWorld.create(config)
	world.world_id = luck
	NewWorld.populate(world)
	for i in villagers - world.entities_of("villager").size():
		var villager: Villager = world.spawn("villager", "extra_%d" % i)
		var state: Dictionary = world.entities["jory"].save_state().duplicate(true)
		state.merge({"name": "Extra %d" % i, "family": "extra_%d" % i, "parents": []}, true)
		state.merge({"house": HOMES[i % HOMES.size()], "age": NEW_AGES[i % NEW_AGES.size()]}, true)
		villager.load_state(state)
	for villager: Villager in world.entities_of("villager"):
		_ages[villager.id] = villager.age
	world.set_light(true)


## At least once a season.
func hold_ages() -> void:
	if _lives:
		return
	for villager: Villager in world.entities_of("villager"):
		villager.age = _ages.get_or_add(villager.id, villager.age)
