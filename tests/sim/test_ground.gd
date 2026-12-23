extends GutTest
## The ground grid (#381).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _ground: Ground


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_ground = _world.ground


func test_cells_and_spots_belong_together() -> void:
	for cell: int in [0, 59, 60, 1830, 3599]:
		assert_eq(Ground.cell_of(Ground.spot_of(cell)), cell)
	assert_eq(Ground.spot_of(0), Vector2(-59, -59))
	assert_eq(Ground.cell_of(Vector2(60.5, 0)), -1)


func test_hills_with_sea_around_and_level_ground_where_something_stands() -> void:
	assert_eq(_ground.height_at(Vector2(59, 59)), Ground.SEA)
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
		var at := _ground.height_at(place.position)
		assert_almost_eq(_ground.height_at(place.position + Vector2(1.5, 0)), at, 60, place.id)


func test_a_new_building_levels_its_ground() -> void:
	var spot := Construction.find_site("house", null, _world)
	var site: Place = Construction.begin("house", spot, _world)
	var at := _ground.height_at(spot)
	for i in 8:
		var here := spot + Vector2.from_angle(i) * (site.radius - 1.5)
		assert_almost_eq(_ground.height_at(here), at, 1)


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
	assert_true(tom.walk_to("forest_1", _world))
	var after := _ground.trodden.duplicate()
	assert_ne(after, before)
	var on_the_way := 0
	var a_walk: int = _ground._rules["per_walk"]
	for cell in Ground.COUNT:
		assert_has([0, a_walk], after[cell] - before[cell])
		on_the_way += int(after[cell] > before[cell])
	var far := from.distance_to(_world.entities["forest_1"].position)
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
	assert_eq([all["size"], all["cell"]], [60, 2.0])
	assert_eq([all["heights"].size(), all["trodden"].size()], [3600, 3600])
	assert_has(all["water"], 0)
	assert_lt(JSON.stringify(all).length(), 40000)
	var known: Ground = _ground.copy()
	assert_eq(_ground.changes_since(known), [])
	_ground.trodden[1800] = 7
	assert_eq(_ground.changes_since(known), [], "nobody would see that")
	_ground.trodden[1800] = 8
	_ground.is_water[1801] = 1
	var changed := _ground.changes_since(known)
	assert_eq(changed.size(), 2)
	assert_eq(changed[0], [1800, _ground.heights[1800], 8, false])
	assert_true(changed[1][3])
	_ground.keep_for(known, changed)
	assert_eq(_ground.changes_since(known), [])
