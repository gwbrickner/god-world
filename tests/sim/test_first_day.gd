extends GutTest
## The first day after a shipwreck (#646).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Looks := preload("res://looks.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Shelter := preload("res://shelter.gd")
const Villager := preload("res://villager.gd")
const WashedAshore := preload("res://washed_ashore.gd")
const World := preload("res://world.gd")

var _world: World
var _wreck: Place


func before_each() -> void:
	_world = _new_world()
	assert_eq(NewWorld.populate(_world, Content.default_dir(), "shipwreck"), "")
	_wreck = Shelter.of(_world)


func _new_world() -> World:
	return NewWorld.create(Content.load_object("config", "world"))


func test_the_story_begins_with_the_shipwreck() -> void:
	var first: Dictionary = _world.chronicle.history[0]
	assert_eq([first["kind"], first["tick"], first["where"]], ["shipwreck", 0, "wreck"])
	assert_eq(first["text"], "A storm threw their ship onto the beach. All 8 came ashore alive")
	assert_eq(first["villager_ids"].size(), 8)
	var village := _new_world()
	assert_eq(NewWorld.populate(village), "")
	assert_eq(village.chronicle.history, [] as Array[Dictionary], "only after a shipwreck")


func test_they_begin_to_build_on_the_first_day() -> void:
	_world.step()
	var kinds := Construction.sites(_world).map(func(site: Place) -> String: return site.building)
	assert_eq(kinds, ["waterhole", "house"], "right away, and not tomorrow")
	var is_building := false
	for i in 14 * 60:
		_world.step()
		for villager: Villager in _world.entities_of("villager"):
			is_building = is_building or villager.job == "builder"
	assert_true(is_building)
	var village := _new_world()
	assert_eq(NewWorld.populate(village), "")
	village.step()
	assert_eq(Construction.sites(village), [], "a village waits until the morning, as before")


func test_the_eldest_and_a_child_stay_by_the_ship_until_eight() -> void:
	var eldest: Villager = _world.entities["hanne"]
	var child: Villager = _world.entities["elsie"]
	assert_eq(WashedAshore.who(_world), [eldest, child])
	var spots := {}
	for i in WashedAshore.UNTIL - 1:
		_world.step()
		for one: Villager in [eldest, child]:
			assert_eq(one.activity, WashedAshore.ACTIVITY)
			if one.is_walking():
				continue
			var off := one.position.distance_to(_wreck.position)
			assert_between(off, _wreck.radius, _wreck.radius + 4.0, "by the ship")
			spots[one.position.snapped(Vector2.ONE)] = true
			assert_eq(Looks.doing(one, _world), "comb_beach")
			assert_false(Looks.is_inside(one, _world), "one can see them")
	assert_gt(spots.size(), 3, "now here and now there")
	assert_eq(Messages.activity_text(eldest, _world), "sorting what the sea washed up")
	_world.step()
	_world.step()
	assert_ne(eldest.activity, WashedAshore.ACTIVITY)
	assert_ne(child.activity, WashedAshore.ACTIVITY)


## As the invariants of the soak test ask for it, over the first two days.
func test_the_first_days_are_the_same_at_both_detail_levels() -> void:
	var states := []
	for is_light: bool in [false, true]:
		before_each()
		_world.is_light = is_light
		for i in 1440 + 300:
			_world.step()
		var about := []
		for villager: Villager in _world.entities_of("villager"):
			villager.settle(_world)
			about.append([villager.id, villager.activity, villager.place, villager.needs])
		states.append([about, _world.stores.totals(_world), Construction.sites(_world).size()])
	assert_eq_deep(states[0], states[1])
