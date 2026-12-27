extends GutTest
## Whole days in the real village, made from content/.

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DIR := "user://gut_village_saves"


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


func _run(world: World, ticks: int) -> void:
	for i in ticks:
		world.step()


func _states(world: World) -> Dictionary:
	var states := {}
	for id in world.entities:
		states[id] = world.entities[id].save_state()
	return states


func _is_on_open_ground(villager: Villager, world: World) -> bool:
	for place: Place in world.entities_of("place"):
		var is_solid := place.wild.is_empty()  # and not only a name (#727)
		if is_solid and villager.position.distance_to(place.position) < place.radius:
			return false
	return villager.position.length() <= world.island_radius


func test_villagers_start_with_their_own_needs_or_the_default() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	var defaults := {}
	for need in Content.load_all("needs"):
		defaults[need["id"]] = float(need["start"])
	var overridden := 0
	for data in Content.load_all("villagers"):
		var own: Dictionary = data.get("start_needs", {})
		overridden += own.size()
		for need: String in defaults:
			var expected: float = own.get(need, defaults[need])
			assert_eq(
				world.entities[data["id"]].needs[need], expected, "%s %s" % [data["id"], need]
			)
	assert_gt(overridden, 0)


func test_day_one_meals_are_not_all_at_the_same_minute() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	NewWorld.populate(world)
	var first_meal := {}
	for i in 960:
		world.step()
		for villager: Villager in world.entities_of("villager"):
			if villager.doing() == "eat" and villager.id not in first_meal:
				first_meal[villager.id] = world.tick
	assert_eq(first_meal.size(), 8, "everyone ate")
	var different := {}
	for id: String in first_meal:
		different[first_meal[id]] = true
	assert_gt(different.size(), 4, "first meals: %s" % first_meal)


func test_saving_mid_decay_keeps_needs_exact() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	var store := SaveStore.new(DIR)
	var seen := {}
	# Save at uneven moments, so eating, talking and sleeping are all covered.
	for i in 20:
		_run(world, 97 if i % 2 == 0 else 53)
		assert_true(store.write(world), store.error)
		var loaded := NewWorld.create(Content.load_object("config", "world"))
		assert_eq(loaded.restore(store.read(store.path_for(world.world_id))), "")
		if _states(loaded) != _states(world):
			assert_eq_deep(_states(loaded), _states(world))
			return
		for villager: Villager in world.entities_of("villager"):
			seen[villager.activity] = true
		if i % 3 == 0:
			world = loaded  # and carry on from the loaded one
	assert_true(seen.has("sleep"), "covered a night")
	assert_true(seen.has("wander"), "covered free time")


func test_a_loaded_world_makes_the_same_choices() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	NewWorld.populate(world)
	while not world.entities_of("villager").any(
		func(v: Villager) -> bool: return v.activity == "talk"
	):
		if world.tick > 2000:
			fail_test("nobody ever talked")
			return
		world.step()
	var store := SaveStore.new(DIR)
	store.write(world)
	var loaded := NewWorld.create(Content.load_object("config", "world"))
	loaded.restore(store.read(store.path_for(world.world_id)))
	_run(world, 1440)
	_run(loaded, 1440)
	assert_eq_deep(_states(loaded), _states(world))


func test_three_days_with_the_real_content() -> void:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	var villagers := world.entities_of("villager")
	var ate := {}
	var talked := {}
	var at_zero := {}
	for i in 3 * 1440:
		world.step()
		var minute := world.calendar.minute_of_day(world.tick)
		for villager: Villager in villagers:
			var where := "%s at %s" % [villager.id, world.time_text()]
			if not _is_on_open_ground(villager, world):
				fail_test("%s: standing at %s" % [where, villager.position])
				return
			if villager.doing() == "eat":
				ate["%s %d" % [villager.id, world.calendar.day(world.tick)]] = true
			if villager.doing() == "talk":
				talked[villager.id] = true
			if minute == 3 * 60:
				assert_eq([villager.doing(), villager.place], ["sleep", villager.house], where)
			for need: String in villager.needs:
				var key := "%s %s" % [villager.id, need]
				at_zero[key] = at_zero.get(key, 0) + 1 if villager.needs[need] == 0.0 else 0
				if at_zero[key] > 60:
					fail_test("%s: %s at 0 for over an hour" % [where, need])
					return
	assert_eq(ate.size(), 3 * villagers.size(), "everyone eats every day")
	assert_eq(talked.size(), villagers.size(), "everyone talks")
