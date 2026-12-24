extends GutTest
## Lantern boats on the evening after a funeral, and what a snapshot says of big days (#470).

const Content := preload("res://content.gd")
const Looks := preload("res://looks.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _world: World


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	config["weather"]["on"] = false
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")


func _until(minute: int) -> void:
	_world.step()
	while _world.calendar.minute_of_day(_world.tick) != minute:
		_world.step()


func _snapshot() -> Dictionary:
	return Messages.snapshot(_world, Speed.new({"idle": 15, "normal": 5, "fast": 0.8}))


func _bury_hanne() -> void:
	_world.deaths.die(_world.entities["hanne"], "old_age", _world)
	while _world.deaths.count_buried() == 0:
		_world.step()
		if _world.deaths.funeral_of(_world).size() > 0:
			assert_eq(_snapshot()["funeral"]["villager_id"], "hanne")


func test_who_was_there_sets_a_boat_on_the_water_in_the_evening() -> void:
	_bury_hanne()
	assert_does_not_have(_snapshot(), "funeral")
	var by: Array = _world.lantern_boats.save_state()["by"]
	assert_gt(by.size(), 3)
	assert_does_not_have(_snapshot(), "lantern_boats", "not before the evening")
	_until(20 * 60 + 16)
	assert_eq(
		_snapshot()["lantern_boats"]["since_tick"], _world.tick + 29, "they know their places"
	)
	_until(20 * 60 + 45)
	var boats: Dictionary = _snapshot()["lantern_boats"]
	assert_eq([boats["villager_id"], boats["since_tick"]], ["hanne", _world.tick])
	assert_almost_eq(Vector2(boats["x"], boats["z"]).length(), 119.0, 0.01)
	var let_go := []
	for i in 30:
		for id: String in by:
			var villager: Villager = _world.entities[id]
			if _world.lantern_boats.lets_go(villager, _world):
				let_go.append(id)
				assert_eq(Looks.gesture(villager, _world), "let_go")
				assert_eq(Looks.doing(villager, _world), "watch_boats")
				assert_eq(villager.place, "shell_beach")
		_world.step()
	assert_eq(let_go, boats["by"], "one after the other")
	_until(21 * 60 + 50)
	for id: String in by:
		assert_ne(_world.entities[id].activity, "boats", "they go home, and the boats drift on")
	assert_has(_snapshot(), "lantern_boats")
	_until(23 * 60)
	assert_does_not_have(_snapshot(), "lantern_boats")


func test_in_a_storm_they_wait_for_the_next_evening() -> void:
	_bury_hanne()
	_world.weather.is_on = true
	_world.weather._spells.assign([{"kind": "storm", "minutes": 9999}])
	if not _world.weather.is_storming():
		pending("no way to make a storm here")
		return
	_world._tick += posmod(20 * 60 + 15 - _world.calendar.minute_of_day(_world.tick), 1440)
	_world.lantern_boats.step(_world)
	assert_eq(_world.lantern_boats.save_state()["since"], -1)
	_world.weather.is_on = false
	_world.weather._spells.clear()
	_world._tick += 1440
	_world.lantern_boats.step(_world)
	assert_eq(_world.lantern_boats.save_state()["since"], _world.tick + 30)


func test_the_evening_goes_on_after_a_save() -> void:
	_bury_hanne()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_world.lantern_boats.save_state()))
	var before := _world.lantern_boats.save_state()
	_world.lantern_boats.load_state(saved)
	assert_eq(_world.lantern_boats.save_state(), before)


func test_a_wedding_shows_from_an_hour_before() -> void:
	_world.entities["elsie"].age = 19.0
	_world.relationships.set_stage("jory", "elsie", "engaged")
	_world.courting._since[_world.courting._key("jory", "elsie")] = _world.tick + 90
	assert_does_not_have(_snapshot(), "wedding")
	_world._tick += 30
	var wedding: Dictionary = _snapshot()["wedding"]
	assert_eq([wedding["place"], wedding["villager_ids"].size()], ["well", 2])
	assert_eq(wedding["until_tick"] - wedding["start_tick"], 60)
	assert_eq(wedding["start_tick"], _world.tick + 60)
