extends GutTest
## The ground grid (#381).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const Levelling := preload("res://levelling.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const SaveStore := preload("res://save_store.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const SAVES := "user://gut_ground_saves"

var _world: World
var _ground: Ground


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_ground = _world.ground


func test_cells_and_spots_belong_together() -> void:
	var half := Ground.SIZE * Ground.CELL / 2.0
	for cell: int in [0, Ground.SIZE - 1, Ground.SIZE, 1830, Ground.COUNT - 1]:
		assert_eq(Ground.cell_of(Ground.spot_of(cell)), cell)
	assert_eq(Ground.spot_of(0), Vector2(1, 1) - Vector2(half, half))
	assert_eq(Ground.cell_of(Vector2(half + 0.5, 0)), -1)
	assert_gte(half, float(_world.island_radius), "all of the island is on it")


func test_hills_with_sea_around_and_level_ground_where_something_stands() -> void:
	assert_eq(_ground.height_at(Vector2(119, 119)), Ground.SEA)
	assert_eq(_ground.is_water[0], 1)
	var well: Vector2 = _world.entities["well"].position
	var level := _ground.height_at(well)
	for i in 8:
		assert_eq(_ground.height_at(well + Vector2.from_angle(i) * 10.0), level)
	var inland := {}
	for cell in Ground.COUNT:
		if not _ground.is_water[cell]:
			inland[_ground.heights[cell]] = true
			assert_between(_ground.heights[cell], 0, 400)
	assert_gt(inland.size(), 50, "it isn't flat")
	for place: Place in _world.entities_of("place"):
		if not place.wild.is_empty():
			continue  # only a name, and the shoals are in the sea (#727)
		var at := _ground.height_at(place.position)
		assert_almost_eq(_ground.height_at(place.position + Vector2(1.5, 0)), at, 60, place.id)


func test_a_new_building_levels_its_ground() -> void:
	var spot := Construction.find_site("house", null, _world)
	var site: Place = Construction.begin("house", spot, _world)
	var at := _ground.height_at(spot)
	for i in 8:
		var here := spot + Vector2.from_angle(i) * (site.radius - 1.5)
		assert_almost_eq(_ground.height_at(here), at, 1)


## A field in the dip and one on the hill, 13 m apart, as on staging (#658).
func test_no_place_buries_part_of_another() -> void:
	for is_dip_first: bool in [true, false]:
		before_each()
		var spots := _dip_and_hill()
		if not is_dip_first:
			spots.reverse()
		for spot: Vector2 in spots:
			Construction.begin("field", spot, _world)
		_assert_all_are_level("the dip %s" % ("first" if is_dip_first else "last"))


## Two free spots close to each other, one 1.4 m higher than the other.
func _dip_and_hill() -> Array:
	var dip := Construction.find_site("field", null, _world)
	var out := dip.normalized()
	var hill := dip + out * 13.0
	for cell in Ground.COUNT:
		var spot := Ground.spot_of(cell)
		if minf(spot.distance_to(dip), spot.distance_to(hill)) < 14.0:
			_ground.heights[cell] = 326 if (spot - dip).dot(out) > 6.5 else 186
			_ground.is_water[cell] = 0
	return [dip, hill]


func _assert_all_are_level(text: String) -> void:
	for place: Place in _world.entities_of("place"):
		if place.building.is_empty():
			continue
		var middle := _ground.height_at(place.position)
		for cell in Ground.cells_within(place.position, place.radius):
			assert_almost_eq(_ground.heights[cell], middle, 10, "%s, %s" % [place.id, text])


func test_a_new_building_does_not_touch_the_well_or_a_gathering_place() -> void:
	for id: String in ["well", "forest_1", "food_store"]:
		var place: Place = _world.entities[id]
		var own := Ground.cells_within(place.position, place.radius + Levelling.EDGE)
		var before := own.map(func(cell: int) -> int: return _ground.heights[cell])
		var beside: Place = _world.spawn("place", "beside_%s" % id)
		beside.radius = 3.0
		beside.position = place.position + Vector2(place.radius + 5.0, 0.0)
		_ground.heights[Ground.cell_of(beside.position)] = 390
		Levelling.level(beside, _world)
		var after := own.map(func(cell: int) -> int: return _ground.heights[cell])
		assert_eq(after, before, id)
		assert_eq(_ground.height_at(beside.position + Vector2(2.0, 0.0)), 390, "it's level itself")


## Half a field is buried in a save from before #658. Loading makes it level again, and only once:
## what's raised there later stays.
func test_an_older_world_is_repaired_once() -> void:
	for spot: Vector2 in _dip_and_hill():
		Construction.begin("field", spot, _world)
	var field: Place = _world.entities["field_1"]
	var middle := _ground.height_at(field.position)
	var buried := -1
	for cell in Ground.cells_within(field.position, field.radius):
		if Ground.spot_of(cell).distance_to(field.position) > 2.5:
			_ground.heights[cell] = middle + 90
			buried = cell
	_ground.is_flat = false
	var store := SaveStore.new(SAVES)
	assert_true(store.write(_world), store.error)
	var saved := store.read(store.path_for(_world.world_id))
	saved["ground"].erase("is_flat")
	var before := _ground.heights.duplicate()
	assert_eq(_load(saved), "")
	assert_true(_ground.is_flat)
	assert_eq(_ground.heights[buried], middle)
	_assert_all_are_level("repaired")
	for cell in Ground.COUNT:
		if not Levelling.belongs_to_any(_world.entities_of("place"), Ground.spot_of(cell)):
			assert_eq(_ground.heights[cell], before[cell], "nothing else moved")

	_ground.heights[buried] = 390
	assert_true(store.write(_world), store.error)
	assert_eq(_load(store.read(store.path_for(_world.world_id))), "")
	assert_eq(_ground.heights[buried], 390, "never again")
	for file in DirAccess.get_files_at(SAVES):
		DirAccess.remove_absolute(SAVES.path_join(file))
	DirAccess.remove_absolute(SAVES)


## Loads it in place of the world of this test.
func _load(saved: Dictionary) -> String:
	_world = NewWorld.create(Content.load_object("config", "world"))
	_ground = _world.ground
	return _world.restore(saved)


func test_a_field_prefers_higher_ground_close_by() -> void:
	for cell in Ground.COUNT:
		_ground.heights[cell] = 0 if Ground.spot_of(cell).x < 0.0 else 300
	var store: Place = _world.entities["food_store"]
	var spot := Construction.find_site("field", store, _world)
	assert_true(_ground.is_high(spot) or store.position.x < -20.0)
	for cell in Ground.COUNT:
		_ground.heights[cell] = 0
	assert_ne(
		Construction.find_site("field", store, _world), Vector2.INF, "low is better than none"
	)


func test_a_walk_counts_once_the_same_at_both_detail_levels() -> void:
	var tom: Villager = _world.entities["tom"]
	var before := _ground.trodden.duplicate()
	var from := tom.position
	assert_true(tom.walk_to("quarry_1", _world))
	var after := _ground.trodden.duplicate()
	assert_ne(after, before)
	var on_the_way := 0
	var a_walk: int = _ground._rules["per_walk"]
	for cell in Ground.COUNT:
		assert_has([0, a_walk], after[cell] - before[cell])
		on_the_way += int(after[cell] > before[cell])
	var far := from.distance_to(_world.entities["quarry_1"].position)
	assert_between(on_the_way, int(far / 3.0), int(far * 1.2) + 5)


func test_days_at_both_detail_levels_leave_the_same_ground() -> void:
	var grounds := []
	for is_light: bool in [false, true]:
		before_each()
		_world.set_light(is_light)
		for i in 2 * DAY:
			_world.step()
		grounds.append(_ground.save_state())
	assert_eq(grounds[0], grounds[1])


func test_paths_fade() -> void:
	_ground.trodden[1800] = 200
	_ground.trodden[1801] = 2
	while _world.calendar.minute_of_day(_world.tick) != 1439:
		_world._tick += 1
	_world._tick += 1
	_ground.step(_world)
	assert_eq([_ground.trodden[1800], _ground.trodden[1801]], [194, 1])


func test_it_is_saved_and_an_older_world_gets_hills() -> void:
	_ground.trodden[1800] = 77
	var copy := Ground.new(Content.load_object("config", "world"))
	copy.load_state(JSON.parse_string(JSON.stringify(_ground.save_state())))
	assert_eq(copy.heights, _ground.heights)
	assert_eq(copy.trodden, _ground.trodden)
	assert_eq(copy.is_water, _ground.is_water)
	copy.load_state({})
	assert_false(copy.is_made())
	copy.make(_world)
	assert_true(copy.is_made())
	assert_eq(copy.trodden[1800], 0)


func test_every_new_world_has_high_ground_for_its_fields() -> void:
	for i in 12:
		_world.world_id = "seed%d" % i
		_ground.make(_world)
		assert_gte(_ground._count_high_near_middle(), 12 * Ground.CELLS_PER_FIELD, "seed %d" % i)


func test_clients_get_all_of_it_once_and_then_what_changed() -> void:
	var all := _ground.describe()
	assert_eq([all["size"], all["cell"]], [Ground.SIZE, 2.0])
	assert_eq([all["heights"].size(), all["trodden"].size()], [Ground.COUNT, Ground.COUNT])
	assert_has(all["water"], 0)
	assert_lt(JSON.stringify(all).length(), 120000, "once, when somebody connects")
	var known: Ground = _ground.copy()
	var here := Ground.cell_of(Vector2(20, 20))
	assert_eq(_ground.changes_since(known), [])
	_ground.trodden[here] = 7
	assert_eq(_ground.changes_since(known), [], "nobody would see that")
	_ground.trodden[here] = 8
	_ground.is_water[here + 1] = 1
	var changed := _ground.changes_since(known)
	assert_eq(changed.size(), 2)
	assert_eq(changed[0], [here, _ground.heights[here], 8, false])
	assert_true(changed[1][3])
	_ground.keep_for(known, changed)
	assert_eq(_ground.changes_since(known), [])
