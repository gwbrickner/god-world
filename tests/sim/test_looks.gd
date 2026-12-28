extends GutTest
## What the app gets to draw people with (#382).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Looks := preload("res://looks.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Relationships := preload("res://relationships.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const SNAPSHOT := "schemas/messages/client/snapshot.schema.json"

var _world: World
var _tom: Villager


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]


func _at(place: String, activity: String, task := {}) -> String:
	_tom.place = place
	_tom.activity = activity
	_tom.task = task
	return Looks.doing(_tom, _world)


## The words the contract knows for a field of a villager in a snapshot.
static func _words(field: String) -> Array:
	var root := ProjectSettings.globalize_path("res://").path_join("..")
	var schema: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(root.path_join(SNAPSHOT))
	)
	var villager: Dictionary = schema["properties"]["villagers"]["items"]["properties"]
	return villager[field]["enum"]


func test_every_job_has_its_movement() -> void:
	for wanted: Array in [
		["forest_1", "chop"],
		["quarry_1", "dig"],
		["clay_pit", "dig"],
		["ore_outcrop", "dig"],
		["shoals", "fish"],
		["shell_sands", "fish"],
		["stony_ground", "dig"],
		["berry_bushes", "gather"],
		["reed_bed", "gather"],
	]:
		var task := {"id": "gather", "target": wanted[0]}
		assert_eq(_at(wanted[0], "work", task), wanted[1], wanted[0])
	assert_eq(_at("food_store", "work", {"id": "gather", "target": "forest_1"}), "", "bringing it")
	assert_eq(_at("well", "work", {"id": "think", "target": "well"}), "think")
	assert_eq(_at("berry_bushes", "forage"), "gather")


func test_everything_else_people_do() -> void:
	for wanted: Array in [["eat", "eat"], ["talk", "talk"], ["funeral", "mourn"]]:
		assert_eq(_at("well", wanted[0]), wanted[1])
	assert_eq(_at("well", "wedding"), "celebrate")
	assert_eq(_at("well", "wander"), "", "he just stands there")
	var elsie: Villager = _world.entities["elsie"]
	elsie.place = "well"
	elsie.activity = "wander"
	assert_eq(Looks.doing(elsie, _world), "play")
	_tom.sick_until = _world.tick + 100
	_tom.is_unwell = true
	assert_eq(_at("holt_house", "sleep"), "rest_ill")


func test_walking_and_carrying() -> void:
	_tom.walk_to("forest_1", _world)
	assert_eq(Looks.now(_tom, _world)["doing"], "walk")
	assert_does_not_have(Looks.now(_tom, _world), "carrying")
	_tom.carrying = {"wood": 3}
	assert_eq(Looks.now(_tom, _world)["doing"], "carry")
	assert_eq(Looks.now(_tom, _world)["carrying"], "wood")


func test_ways_to_walk() -> void:
	_tom.walk_to("forest_1", _world)
	_world.weather._spells.assign([{"kind": "storm", "until": 9999, "cause": "nature"}])
	assert_eq(Looks.doing(_tom, _world), "run")
	_world.weather._spells.assign([{"kind": "clear", "until": 99999, "cause": "nature"}])
	_world._tick = 12 * 60  # six in the evening
	assert_eq(Looks.doing(_tom, _world), "walk")
	_tom.tiredness = 0.9
	assert_eq(Looks.doing(_tom, _world), "walk_tired")
	_tom.age = 72.0
	assert_eq(Looks.doing(_tom, _world), "walk_cane")
	_tom.order = {"id": "go_to", "target": "forest_1"}
	_tom.pace = 0.8
	assert_eq(Looks.doing(_tom, _world), "walk_grumpy")
	_tom.injured_until = 99999
	assert_eq(Looks.doing(_tom, _world), "limp")
	_tom.carrying = {"wood": 1}
	assert_eq(Looks.doing(_tom, _world), "carry")


func test_only_a_couple_kisses_or_proposes_and_only_side_by_side() -> void:
	var jory: Villager = _world.entities["jory"]
	var ana: Villager = _world.entities["ana"]
	for villager: Villager in [jory, ana]:
		villager.place = "well"
	jory.position = Vector2(4, 0)
	ana.position = Vector2(5, 0)
	for kind: String in ["wedding", "courtship"]:
		_world.happenings.tell(kind, "Something", ["jory", "ana"], _world)
		assert_does_not_have(["kiss", "propose"], Looks.gesture(jory, _world), kind)
	_world.relationships.set_stage("jory", "ana", Relationships.ENGAGED)
	_world._tick += 5
	_world.happenings.tell("courtship", "Engaged", ["jory", "ana"], _world)
	assert_eq(Looks.gesture(jory, _world), "propose")
	assert_eq(Looks.gesture(ana, _world), "laugh")
	_world._tick += 5
	_world.happenings.tell("wedding", "Jory and Ana", ["jory", "ana"], _world)
	_world.relationships.set_stage("jory", "ana", Relationships.MARRIED)
	assert_eq(Looks.gesture(ana, _world), "kiss")
	ana.position = Vector2(40, 0)
	assert_ne(Looks.gesture(jory, _world), "kiss", "she isn't here")
	ana.position = Vector2(5, 0)
	_world._tick += 5
	assert_ne(Looks.gesture(jory, _world), "kiss", "it was a moment ago")
	_world.happenings.tell("recovered", "Ana cared for Jory", ["ana", "jory"], _world)
	assert_eq(Looks.gesture(jory, _world), "hug")


func test_people_at_home_are_inside() -> void:
	_at("holt_house", "sleep")
	assert_true(Looks.now(_tom, _world)["inside"])
	assert_does_not_have(Looks.now(_tom, _world), "gesture")
	_at("fenn_house", "wander")
	assert_does_not_have(Looks.now(_tom, _world), "inside", "he's only visiting")


func test_gestures_are_short_and_fit_how_two_get_along() -> void:
	_at("well", "talk")
	_tom.talk_partner = "ana"
	for score: float in [0.5, -0.5]:
		_world.relationships.load_rows([["ana", "tom", score]])
		var seen := {}
		var minutes := 0
		for i in 240:
			_world._tick += 1
			var move := Looks.gesture(_tom, _world)
			minutes += int(not move.is_empty())
			if not move.is_empty():
				seen[move] = true
		assert_eq(minutes, 60, "a quarter of the time")
		assert_eq("argue" in seen, score < 0.0)


func test_three_days_have_only_words_of_the_contract() -> void:
	var words := _words("doing")
	var moves := _words("gesture")
	var seen := {}
	for i in 3 * DAY:
		_world.step()
		for villager: Villager in _world.entities_of("villager"):
			var state := Looks.now(villager, _world)
			if "doing" in state:
				seen[state["doing"]] = true
			if "gesture" in state and state["gesture"] not in moves:
				fail_test("%s isn't in the contract" % state["gesture"])
	for word: String in seen:
		assert_has(words, word)
	assert_gt(seen.size(), 7, "it's a busy village: %s" % [seen.keys()])


func test_a_child_takes_after_its_parents() -> void:
	var mira: Villager = _world.entities["mira"]
	_tom.looks = {"skin": 5, "hair": 1}
	mira.looks = {"skin": 5, "hair": 2}
	var hairs := {}
	for i in 12:
		var child: Villager = _world.spawn("villager", "child_%d" % i)
		child.parents.assign(["tom", "mira"])
		Looks.give(child, _world)
		assert_eq(child.looks["skin"], 5)
		hairs[child.looks["hair"]] = true
	assert_eq(hairs.size(), 2, "some from each")


func test_looks_are_saved_and_an_older_save_gets_the_same_ones_every_time() -> void:
	var state: Dictionary = JSON.parse_string(JSON.stringify(_tom.save_state()))
	var copy := Villager.new()
	copy.load_state(state)
	assert_eq(copy.looks, _tom.looks)
	var given := []
	for i in 2:
		for villager: Villager in _world.entities_of("villager"):
			villager.looks = {}
		Looks.give_all(_world)
		given.append(
			_world.entities_of("villager").map(func(v: Villager) -> Dictionary: return v.looks)
		)
	assert_eq(given[0], given[1])


func test_it_is_in_snapshots_and_not_on_the_card() -> void:
	_at("holt_house", "sleep")
	var speed := Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
	for villager: Dictionary in Messages.snapshot(_world, speed)["villagers"]:
		if villager["id"] == "tom":
			assert_true(villager["inside"])
	assert_does_not_have(Messages.villager_detail(_world, "re", "tom", {}), "inside")


func test_a_building_keeps_its_look() -> void:
	var site := Construction.begin("house", Vector2(20, 20), _world)
	var shown := Construction.describe(site, _world)
	assert_eq(shown["look"], site.look)
	assert_eq(shown["cost"].keys(), ["wood", "stone"])
	assert_eq(shown["delivered"], {})
	var before := site.look
	site.finish(Construction.kind("house")["place"])
	var state: Dictionary = JSON.parse_string(JSON.stringify(site.save_state()))
	var copy := Place.new()
	copy.id = site.id
	copy.load_state(state)
	assert_eq(copy.look, before)
	state.erase("look")
	copy.load_state(state)
	for models in range(1, 9):
		assert_eq(copy.look % models, site.id.hash() % models, "the same face as before")


## A new era changes nothing that stands (decision 0060).
func test_what_stands_keeps_the_era_it_was_built_in() -> void:
	var old := Construction.begin("house", Vector2(20, 20), _world)
	assert_does_not_have(Construction.describe(old, _world), "era")
	old.finish(Construction.kind("house")["place"])
	_world.eras.current = "renaissance"
	var new := Construction.begin("house", Vector2(-20, 20), _world)
	assert_eq(Construction.describe(new, _world)["era"], "renaissance")
	new.finish(Construction.kind("house")["place"])
	var shown := {}
	for place: Dictionary in Messages.world_static(_world)["places"]:
		shown[place["id"]] = place.get("era", "medieval")
	assert_eq([shown[old.id], shown[new.id]], ["medieval", "renaissance"])
	assert_eq(shown["well"], "medieval")
	var state: Dictionary = JSON.parse_string(JSON.stringify(new.save_state()))
	var copy := Place.new()
	copy.load_state(state)
	assert_eq(copy.era, "renaissance")
	state.erase("era")
	copy.load_state(state)
	assert_eq(copy.era, "medieval", "an older save")


func test_clients_know_how_much_a_gathering_place_holds() -> void:
	for place: Dictionary in Messages.world_static(_world)["places"]:
		assert_eq("amount" in place, "amount" in _world.entities[place["id"]].resource)
		assert_between(place["look"], 0, 999)


func test_clients_get_the_body_that_goes_with_the_age() -> void:
	var bodies := {}
	for age: float in [2.0, 9.0, 30.0, 71.0]:
		_tom.age = age
		for villager: Dictionary in Messages.world_static(_world)["villagers"]:
			if villager["id"] == "tom":
				bodies[age] = villager["looks"]["body"]
	assert_eq(bodies, {2.0: "small_child", 9.0: "child", 30.0: "adult", 71.0: "elder"})


## Or no hat could ever stay on the bench, and their light would fly to the wrong stars (#533).
func test_the_old_keep_the_look_of_what_they_did() -> void:
	_tom.trade = "fisher"
	_tom.job = ""
	assert_does_not_have(Looks.now(_tom, _world), "trade", "he could work, and has nothing today")
	_tom.age = 70.0
	assert_eq(Looks.now(_tom, _world)["trade"], "fisher")
	assert_eq(_tom.job, "", "he doesn't work for it")
	_tom.is_dying = true
	_world.step()
	assert_eq(_world.deaths.dead[-1]["trade"], "fisher", "the same stars as his grave's")
