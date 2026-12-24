extends GutTest
## Paths around many places, and a path map that grows with them.

const EveryLine := preload("every_line_path_finder.gd")
const PathFinder := preload("res://path_finder.gd")
const Place := preload("res://place.gd")

const ISLAND := 60.0
const LAYOUTS := 12
const TRIPS := 40

## Milliseconds, for 40 places on the dev VM. Placeholders (#182).
const ADD_TARGET := 50.0
const PATH_TARGET := 10.0

## Slower computers, such as CI's, get this much more.
const SLACK := 5.0

var _rng := RandomNumberGenerator.new()


func before_each() -> void:
	_rng.seed = 182


func _place(id: int, at: Vector2, radius: float) -> Place:
	var place := Place.new()
	place.id = "p%d" % id
	place.position = at
	place.radius = radius
	return place


func _random_point(margin: float) -> Vector2:
	return Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * (ISLAND - margin)


## At least `gap` meters between footprints. Less than 1 leaves no way through.
func _layout(count: int, gap: float) -> Array:
	var places := []
	for attempt in 20000:
		if places.size() == count:
			break
		var radius := _rng.randf_range(1.0, 4.0)
		var at := _random_point(radius)
		var has_room := func(other: Place) -> bool:
			return other.position.distance_to(at) >= other.radius + radius + gap
		if places.all(has_room):
			places.append(_place(places.size(), at, radius))
	assert_eq(places.size(), count, "room for all of them")
	return places


func _length(from: Vector2, path: PackedVector2Array) -> float:
	var length := 0.0
	for point in path:
		length += from.distance_to(point)
		from = point
	return length


## Random spots at places, and random open ground.
func _random_trip(finder: PathFinder, places: Array) -> Array:
	var ends := []
	while ends.size() < 2:
		var spots := finder.spots_at(places[_rng.randi() % places.size()].id)
		if _rng.randf() < 0.5 and not spots.is_empty():
			ends.append(spots[_rng.randi() % spots.size()])
		else:
			var at := _random_point(1.0)
			if finder.can_stand_on(at):
				ends.append(at)
	return ends


func _assert_clear(places: Array, from: Vector2, path: PackedVector2Array) -> void:
	for point in path:
		for place: Place in places:
			var nearest := Geometry2D.get_closest_point_to_segment(place.position, from, point)
			assert_gt(
				nearest.distance_to(place.position), place.radius, "goes through %s" % place.id
			)
		from = point


func test_paths_are_as_short_as_with_every_line_there_is() -> void:
	for i in LAYOUTS:
		var gap: float = [0.0, 0.5, 1.05, 3.0][i % 4]
		var places := _layout(8 + i, gap)
		var grown := PathFinder.new(ISLAND, [])
		for place: Place in places:
			grown.add_place(place)
			grown.find_path(Vector2(-50.0, 0.0), Vector2(50.0, 0.0))  # leaves nothing behind
		var rebuilt := PathFinder.new(ISLAND, places)
		var every_line := EveryLine.new(ISLAND, places)
		for place: Place in places:
			assert_eq(grown.spots_at(place.id), every_line.spots_at(place.id))
		for trip in TRIPS:
			var ends := _random_trip(grown, places)
			var path := grown.find_path(ends[0], ends[1])
			var best := _length(ends[0], every_line.find_path(ends[0], ends[1]))
			var what := "layout %d, %s to %s" % [i, ends[0], ends[1]]
			assert_almost_eq(_length(ends[0], path), best, best * 0.01, what)
			assert_eq(path, rebuilt.find_path(ends[0], ends[1]), what)
			_assert_clear(places, ends[0], path)


func test_has_path_says_what_find_path_would_find() -> void:
	var without := 0
	for i in LAYOUTS:
		var gap: float = [0.0, 0.5, 1.05, 3.0][i % 4]
		var places := _layout(8 + i, gap)
		var finder := PathFinder.new(ISLAND, [])
		for place: Place in places:
			finder.add_place(place)
			var middle := Vector2(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0))
			assert_eq(
				finder.has_path(Vector2(-50.0, 0.0), middle),
				not finder.find_path(Vector2(-50.0, 0.0), middle).is_empty(),
				"layout %d with %s" % [i, place.id]
			)
		for trip in TRIPS * 3:
			var from := _random_point(0.0)  # also from where nobody can stand
			var to := _random_point(0.0)
			if trip % 2 == 0:
				to = places[trip % places.size()].position
			var has: bool = finder.has_path(from, to)
			without += 0 if has else 1
			assert_eq(has, not finder.find_path(from, to).is_empty(), "layout %d, %s" % [i, trip])
	assert_gt(without, 0, "some of them have no way")


func test_remembering_where_paths_start_and_end_changes_no_path() -> void:
	for i in 6:
		var places := _layout(10 + i, [0.5, 1.05, 3.0][i % 3])
		var finder := PathFinder.new(ISLAND, [])
		for place: Place in places:
			finder.add_place(place)
			finder.find_path(Vector2(-50.0, 0.0), Vector2(50.0, 0.0))  # fills what it remembers
		var ends := []
		for trip in 6:
			ends.append(_random_trip(finder, places))
		for round in 2:
			for one: Array in ends:
				for other: Array in ends:
					var path := finder.find_path(one[0], other[1])  # the same ends again and again
					var fresh := PathFinder.new(ISLAND, places)
					assert_eq(path, fresh.find_path(one[0], other[1]), "layout %d" % i)


func test_adding_a_place_and_finding_a_path_stay_quick() -> void:
	var places := _layout(41, 3.0)
	var last: Place = places.pop_back()
	var finder := PathFinder.new(ISLAND, places)
	var start := Time.get_ticks_usec()
	finder.add_place(last)
	var adding := (Time.get_ticks_usec() - start) / 1000.0
	places.append(last)
	var trips := range(100).map(func(_i: int) -> Array: return _random_trip(finder, places))
	start = Time.get_ticks_usec()
	for ends: Array in trips:
		finder.find_path(ends[0], ends[1])
	var finding := (Time.get_ticks_usec() - start) / 1000.0 / trips.size()
	print("path map: adding place 41 took %.1f ms, a path %.2f ms" % [adding, finding])
	assert_lt(adding, ADD_TARGET * SLACK)
	assert_lt(finding, PATH_TARGET * SLACK)
