extends GutTest
## The families message (#292): everyone who ever lived, for the panel's family tree.

const Content := preload("res://content.gd")
const Families := preload("res://families.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _world: World


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")


func _person(id: String) -> Dictionary:
	for person: Dictionary in Messages.families(_world)["people"]:
		if person["id"] == id:
			return person
	return {}


func test_the_living_with_their_age_parents_and_partner() -> void:
	var people: Array = Messages.families(_world)["people"]
	var ids := people.map(func(person: Dictionary) -> String: return person["id"])
	var living := _world.entities_of("villager").map(func(v: Villager) -> String: return v.id)
	assert_eq(ids, living, "in snapshot order")
	_world.relationships.set_stage("mira", "tom", _world.relationships.ENGAGED)
	var mira := _person("mira")
	assert_eq(mira["partner"], {"villager_id": "tom", "stage": "engaged"})
	assert_eq(mira["age"], floori(_world.entities["mira"].age))
	assert_typeof(mira["age"], TYPE_INT)
	assert_eq(_person("elsie")["parents"], Array(_world.entities["elsie"].parents))
	assert_eq(_person("hanne")["partner"], null)
	assert_does_not_have(mira, "died")


func test_the_dead_come_last_with_when_and_why() -> void:
	_world.relationships.set_stage("oskar", "lise", _world.relationships.MARRIED)
	for i in 30:
		_world.step()
	_world.deaths.die(_world.entities["oskar"], "old_age", _world)
	var people: Array = Messages.families(_world)["people"]
	var oskar: Dictionary = people[-1]
	assert_eq(oskar["id"], "oskar")
	assert_eq(oskar["partner"], {"villager_id": "lise", "stage": "married"}, "the one they had")
	assert_eq(oskar["died"], {"tick": 30, "date": "spring day 1, year 1", "cause": "old_age"})
	assert_eq(_person("lise")["partner"], null, "a widow")
	assert_eq(people.filter(func(p: Dictionary) -> bool: return p["id"] == "oskar").size(), 1)


func test_the_plural_of_a_surname() -> void:
	var all := ["holt", "finch", "marsh", "moss", "fox", "Reed"].map(Families.plural)
	assert_eq(all, ["Holts", "Finches", "Marshes", "Mosses", "Foxes", "Reeds"])
