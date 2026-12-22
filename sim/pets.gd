extends RefCounted
## Dogs and cats (#347). A dog comes to a household, gets a name, follows one of them around and
## now and then barks at night. Cats are only a number at a store, and keep the rats down there.
## The numbers are `pets` in the config.

const Ageing := preload("res://ageing.gd")
const Animal := preload("res://animal.gd")
const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const MINUTES_PER_HOUR := 60

## How far beside someone their dog lies down, in metres.
const BESIDE := 1.2

## Barking costs everyone who wakes up this many minutes of sleep.
const LOST_SLEEP := 15

## Between two nights of barking that anyone would tell about.
const DAYS_BETWEEN := 10

## Cats come where the rats are at least this bad.
const RATS_FOR_CATS := 0.2

var is_on := true
var last_bark_day := -99

var _names: Array = []
var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["pets"]
	is_on = _rules["on"]
	_names = _rules["dog_names"]


static func dogs(world: RefCounted) -> Array:
	return world.entities_of("animal").filter(
		func(animal: Animal) -> bool: return animal.species == Animal.DOG
	)


## Once a tick. Everything happens on the hour.
func step(world: RefCounted) -> void:
	if not is_on or world.tick % MINUTES_PER_HOUR != 0:
		return
	for dog: Animal in dogs(world):
		_follow(dog, world)
	var minute: int = world.calendar.minute_of_day(world.tick)
	if minute == 0:
		_may_come(world)
		_cats_may_come(world)
	elif minute == 2 * MINUTES_PER_HOUR:
		_may_bark(world)


## A dog whose person is gone goes with someone else in the house, or else in the village.
func _follow(dog: Animal, world: RefCounted) -> void:
	var person := world.entities.get(dog.owner) as Villager
	if person == null:
		person = _whose(dog, world)
		if person == null:
			return
		dog.owner = person.id
	var spot: Vector2 = person.standing_spot() + Vector2(BESIDE, 0)
	if world.can_stand_on(spot):
		dog.go_to(spot, world)


static func _whose(dog: Animal, world: RefCounted) -> Villager:
	var best: Villager = null
	for villager: Villager in world.entities_of("villager"):
		if (
			best == null
			or (
				villager.position.distance_to(dog.position)
				< best.position.distance_to(dog.position)
			)
		):
			best = villager
	return best


func _may_come(world: RefCounted) -> void:
	var homes: Array = Light.homes(world)
	if dogs(world).size() >= homes.size() / int(_rules["houses_per_dog"]):
		return
	var today: int = world.calendar.days_elapsed(world.tick)
	for house: Place in homes:
		var people: Array = world.entities_of("villager").filter(
			func(villager: Villager) -> bool: return villager.house == house.id
		)
		var has_one := dogs(world).any(
			func(dog: Animal) -> bool:
				return people.any(func(v: Villager) -> bool: return v.id == dog.owner)
		)
		if has_one or Ageing.roll(house.id, "dog %d" % today, world) >= _rules["dog_chance"]:
			continue
		var share := Ageing.roll(house.id, "whose dog %d" % today, world)
		_welcome(people[floori(share * people.size())], today, world)
		return


func _welcome(person: Villager, today: int, world: RefCounted) -> void:
	var number := 1
	while "dog_%d" % number in world.entities:
		number += 1
	var dog: Animal = world.spawn("animal", "dog_%d" % number)
	dog.species = Animal.DOG
	dog.owner = person.id
	dog.position = person.standing_spot()
	var taken := dogs(world).map(func(other: Animal) -> String: return other.name)
	var free := _names.filter(func(one: String) -> bool: return one not in taken)
	var pick := Ageing.roll(dog.id, "name %d" % today, world)
	dog.name = _names[0] if free.is_empty() else free[floori(pick * free.size())]
	var line := (
		"A stray dog stayed with %s, who calls it %s" % [person.name.get_slice(" ", 0), dog.name]
	)
	world.happenings.tell("dog_came", line, [person.id], world, {"where": person.house})


## At something in the dark. Whoever sleeps close by is awake for a while.
func _may_bark(world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	for dog: Animal in dogs(world):
		if Ageing.roll(dog.id, "bark %d" % today, world) >= _rules["bark_chance"]:
			continue
		for villager: Villager in world.entities_of("villager"):
			if villager.position.distance_to(dog.position) <= _rules["bark_wakes"]:
				villager.minutes_slept = maxi(villager.minutes_slept - LOST_SLEEP, 0)
		if today - last_bark_day >= DAYS_BETWEEN:
			last_bark_day = today
			var line := "%s barked at something in the dark and woke the neighbors" % dog.name
			world.happenings.tell("dog_barked", line, [], world)


func _cats_may_come(world: RefCounted) -> void:
	var today: int = world.calendar.days_elapsed(world.tick)
	for store: Place in world.entities_of("place"):
		if not store.is_store or store.rats < RATS_FOR_CATS or store.cats >= _rules["most_cats"]:
			continue
		if Ageing.roll(store.id, "cat %d" % today, world) < _rules["cat_chance"]:
			store.cats += 1


## How fast rats grow at a store with a cat, as a share of the usual.
func rat_factor(store: Place) -> float:
	return _rules["cat_factor"] if is_on and store.cats > 0 else 1.0
