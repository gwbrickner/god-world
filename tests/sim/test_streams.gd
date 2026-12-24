extends GutTest
## Streams that the god carves (#331).

const Content := preload("res://content.gd")
const Ground := preload("res://ground.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const SPRING := {"x": 6.0, "z": -30.0}

var _config: Dictionary
var _world: World


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["weather"]["on"] = false
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_world.ground.make(_world)


func _use(power: String, at := SPRING) -> Dictionary:
	return _world.powers.use({"power": power, "at": at}, _world)


func _stream() -> Array:
	return range(Ground.COUNT).filter(
		func(cell: int) -> bool: return _world.ground.is_stream[cell] == 1
	)


func test_it_runs_downhill_to_the_sea_around_everything() -> void:
	assert_string_contains(_use("carve_stream")["text"], "runs down to the sea")
	var cells := _stream()
	assert_gt(cells.size(), 8)
	var ends := cells.filter(
		func(cell: int) -> bool: return Ground.spot_of(cell).length() > _world.island_radius - 3.0
	)
	assert_gt(ends.size(), 0, "it gets there")
	for cell: int in cells:
		assert_eq(_world.ground.is_water[cell], 1)
		for place: Place in _world.entities_of("place"):
			assert_gte(Ground.spot_of(cell).distance_to(place.position), place.radius + 2.0)
	var spring := Ground.cell_of(Vector2(SPRING["x"], SPRING["z"]))
	var highest: int = cells.map(func(cell: int) -> int: return _world.ground.heights[cell]).max()
	assert_eq(_world.ground.heights[spring], highest, "nothing of it is higher than the spring")


func test_why_it_cannot() -> void:
	assert_string_contains(_use("carve_stream", {"x": 0.0, "z": 0.0})["text"], "Something stands")
	_use("carve_stream")
	assert_string_contains(_use("carve_stream")["text"], "a stream already")
	var walls := []
	for i in 40:
		var rock: Place = _world.spawn("place", "rock_%d" % i)
		rock.position = Vector2(-30, -30) + Vector2.from_angle(TAU * i / 40.0) * 10.0
		rock.radius = 1.0
		walls.append(rock)
	assert_string_contains(
		_use("carve_stream", {"x": -30.0, "z": -30.0})["text"], "no way to the sea"
	)


func test_raising_the_land_fills_it_again() -> void:
	_use("carve_stream")
	var before := _stream().size()
	for villager: Villager in _world.entities_of("villager"):
		villager.position = Vector2.ZERO
	assert_true(_use("raise_land")["done"])
	assert_lt(_stream().size(), before)
	var spring := Ground.cell_of(Vector2(SPRING["x"], SPRING["z"]))
	assert_eq([_world.ground.is_stream[spring], _world.ground.is_water[spring]], [0, 0])


func test_people_wade_through_it_at_half_speed() -> void:
	var from := Vector2(-4.0, -40.0)
	var path := PackedVector2Array([Vector2(4.0, -40.0)])
	assert_eq(_world.ground.footing(from, path), 1.0)
	var across: Array[int] = [Ground.cell_of(Vector2(1.0, -39.0))]
	assert_eq(
		_world.ground.footing(Vector2(0.1, -39.0), PackedVector2Array([Vector2(1.9, -39.0)])), 1.0
	)
	_world.terraform.set_stream(across, true, _world)
	var only := PackedVector2Array([Vector2(1.9, -39.0)])
	assert_eq(_world.ground.footing(Vector2(0.1, -39.0), only), 0.5)
	var longer := PackedVector2Array([Vector2(7.9, -39.0)])
	assert_almost_eq(
		_world.ground.footing(Vector2(0.1, -39.0), longer), 0.8, 0.001, "one cell of four"
	)


func test_a_flood_goes_and_the_stream_stays() -> void:
	_use("carve_stream")
	var cells: Array[int] = []
	cells.assign(_stream())
	_world.ground.set_water(cells, true)
	_world.ground.set_water(cells, false)
	assert_eq(_world.ground.is_water[cells[0]], 1)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_world.ground.save_state()))
	var copy := Ground.new(_config)
	copy.load_state(saved)
	assert_eq(copy.is_stream, _world.ground.is_stream)
	saved.erase("stream")
	copy.load_state(saved)
	assert_eq(copy.is_stream.count(1), 0, "a save from before has none")


func test_a_field_beside_it_suffers_half_as_much_in_a_drought() -> void:
	var field: Place = _world.spawn("place", "field_x")
	field.position = Vector2(20, -30)
	field.radius = 3.0
	assert_eq(_world.terraform.drought_left(field, _world), 1.0)
	var cells: Array[int] = [Ground.cell_of(Vector2(25, -30))]
	_world.terraform.set_stream(cells, true, _world)
	assert_eq(_world.terraform.drought_left(field, _world), 0.5)
	_world.weather._was_drought_yesterday = true
	var usual: float = _world.weather.field_effect()
	assert_almost_eq(_world.weather.field_effect(0.5), usual / 2.0, 0.0001)


func test_nobody_builds_in_it() -> void:
	const Construction := preload("res://construction.gd")
	var at := Vector2(20, -30)
	assert_true(Construction._fits(at, 3.0, _world))
	var cells: Array[int] = [Ground.cell_of(at)]
	_world.terraform.set_stream(cells, true, _world)
	assert_false(Construction._fits(at, 3.0, _world))
	_use("plant_forest", {"x": 20.0, "z": -30.0})
	assert_eq(_world.wilds.within(at, 0.9), [] as Array[int], "and no tree stands in it")


func test_the_app_hears_which_water_is_a_stream() -> void:
	assert_does_not_have(_world.ground.describe(), "streams")
	var known := _world.ground.copy()
	assert_true(_use("carve_stream")["done"])
	assert_eq(_world.ground.describe()["streams"], _stream())
	var changed: Array = _world.ground.changes_since(known)
	assert_eq(_world.ground.describe_changes(changed)["streams"], _stream())
	_world.ground.keep_for(known, changed)
	assert_eq(_world.ground.changes_since(known), [])
	var flooded: int = Ground.cell_of(Vector2(20, -30))
	_world.ground.is_water[flooded] = 1
	known.is_water[flooded] = 1
	_world.ground.is_stream[flooded] = 1
	changed = _world.ground.changes_since(known)
	assert_eq(changed.size(), 1, "a flooded cell that becomes a stream is news too")
	assert_eq(_world.ground.describe_changes(changed)["streams"], [flooded])
