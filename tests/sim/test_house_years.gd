extends GutTest
## Homes show their years (#445): since when each stands, and what the app draws of it.

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const HouseYears := preload("res://client/house_years.gd")
const IslandView := preload("res://client/island_view.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Rebuilding := preload("res://rebuilding.gd")
const Villager := preload("res://villager.gd")
const ViewModel := preload("res://client/view_model.gd")
const World := preload("res://world.gd")

const YEAR := 40 * 1440
const SPEED := {"mode": "normal", "until_tick": null, "until_text": null}

var _view: IslandView
var _model: ViewModel


func before_each() -> void:
	_model = ViewModel.new()
	_view = add_child_autofree(IslandView.new(_model))
	_view.set_process(false)
	_model.apply("welcome", {"world_id": "w", "time_text": "", "speed": SPEED}, 0)


func _village() -> World:
	var world := NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(world), "")
	return world


func _sent(world: World) -> Dictionary:
	var found := {}
	for place: Dictionary in Messages.world_static(world)["places"]:
		found[place["id"]] = place
	return found


func test_the_sim_knows_when_a_place_was_built() -> void:
	var world := _village()
	for i in 90:
		world.step()
	var site := Construction.begin("house", Construction.find_site("house", null, world), world)
	var builder: Villager = world.entities["tom"]
	var cost: Dictionary = Construction.kind("house")["cost"]
	for item: String in cost:
		site.project["delivered"][item] = int(cost[item])
	builder.place = site.id
	site.project["minutes"] = Construction._minutes(site) - 0.01
	Construction._build(builder, site, world)
	assert_true(site.is_built())
	assert_eq(site.since, 90)
	var sent := _sent(world)
	assert_eq(sent[site.id]["since"], 90)
	assert_eq(sent["holt_house"]["since"], 0, "there at the beginning")
	assert_eq(sent["food_store"]["since"], 0)
	for id: String in ["forest_1", "quarry_1", "well"]:
		assert_does_not_have(sent[id], "since", "nobody built it")
	var copy := Place.new()
	copy.id = site.id
	copy.load_state(JSON.parse_string(JSON.stringify(site.save_state())))
	assert_eq(copy.since, 90)
	var older := site.save_state()
	older.erase("since")
	copy.load_state(JSON.parse_string(JSON.stringify(older)))
	assert_eq(copy.since, 0, "an older save doesn't know")


func test_a_rebuilt_home_begins_new() -> void:
	var world := _village()
	for i in 30:
		world.step()
	var house: Place = world.entities["holt_house"]
	house.rebuild = {"era": "renaissance", "building": "house"}
	Rebuilding.finish(house, world)
	assert_eq(house.since, 30)


func _home(more := {}) -> void:
	var home := {"id": "h", "label": "", "x": 0.0, "z": -20.0, "radius": 4.0, "provides": ["sleep"]}
	home.merge({"building": "house", "w": 6, "d": 5, "look": 2, "since": 0})
	home.merge(more, true)
	var body := {"island_radius": 60.0, "places": [home], "villagers": []}
	_model.apply("world_static", body, _model.tick)


func _after(years: float, house := {}) -> PlacedModel:
	var about := {"place": "h", "beds": 4, "residents": ["x"], "hearth": false, "lamp": false}
	var body := {"time_text": "summer day 5, year 9, 12:00", "speed": SPEED, "villagers": []}
	body["houses"] = [about.merged(house, true)]
	_model.apply("snapshot", body, roundi(years * YEAR))
	_view._process(0.05)
	return _view.place_shapes["h"]


func _over(home: PlacedModel) -> PlacedModel:
	for child in home.get_children():
		if child is PlacedModel and not child.is_queued_for_deletion():
			return child
	return null


func test_a_home_is_clean_and_then_the_moss_comes_slowly() -> void:
	_home()
	var home := _after(0.5)
	assert_false(home.is_showing("worn"))
	assert_null(_over(home))
	home = _after(2.9)
	assert_false(home.is_showing("worn"))
	home = _after(4.0)
	assert_true(home.is_showing("worn"), "its first cracks")
	var over := _over(home)
	assert_true(over.is_showing("old"))
	assert_false(over.is_showing("empty"))
	var mesh: MeshInstance3D = over._parts["old"][0]
	var before: float = mesh.get_instance_shader_parameter("built")
	_after(8.0)
	assert_gt(mesh.get_instance_shader_parameter("built"), before, "higher up")
	_after(12.5)
	assert_eq(over._growing, "", "all of it")
	assert_true(over.is_showing("old"))
	assert_eq(over.transform, Transform3D.IDENTITY)


func test_the_years_go_by_the_day_it_was_built() -> void:
	_home({"since": 20 * YEAR})
	assert_null(_over(_after(21.0)))
	assert_not_null(_over(_after(30.0)))
	_home({"since": 30 * YEAR, "era": "renaissance"})
	var home := _after(30.1)
	assert_null(_over(home), "rebuilt, so it's new")
	_after(45.0)
	assert_true(_over(home).is_showing("old"), "and a tiled one grows old too")


func test_an_older_sim_sends_no_years() -> void:
	_home()
	_model.places[0].erase("since")
	var home := _after(30.0)
	assert_true(home.is_showing("worn"), "as before")
	assert_null(_over(home))


func test_an_empty_home_has_boards_and_no_flowers() -> void:
	_home()
	var home := _after(1.0, {"residents": [], "decay": 0.02})
	assert_null(_over(home), "a few days are nothing")
	_after(1.0, {"residents": [], "decay": 0.1})
	assert_true(_over(home).is_showing("empty"))
	assert_false(home.is_showing("flowers"))
	_view._show_flower_boxes()
	assert_false(home.is_showing("flowers"))
	_after(1.1)
	assert_null(_over(home), "somebody has moved in")


func test_one_sees_how_far_a_home_is_rebuilt() -> void:
	_home()
	var home := _after(9.0)
	assert_true(_over(home).is_showing("old"))
	var states := {0.0: "begun", 0.3: "begun", 0.5: "half", 0.9: "nearly", 1.0: "nearly"}
	for done: float in states:
		var about := {"era": "renaissance", "building": "house", "progress": done}
		_after(9.0, {"rebuilding": about})
		for state: String in HouseYears.REBUILDS:
			assert_eq(
				_over(home).is_showing(state), state == states[done], "%s at %s" % [state, done]
			)
		assert_false(home.is_showing("worn"))
	_after(9.1)
	assert_true(_over(home).is_showing("old"), "they gave it up")
