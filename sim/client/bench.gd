extends RefCounted
## Two old friends on the bench by the well in the evening (#532). In the evening people come to
## the well by themselves and stand with those they like. Of those pairs the oldest one sits down on
## the first bench, the next one on the second (#646), and they keep it until one of them goes.

const Company := preload("res://client/company.gd")
const Crowd := preload("res://client/crowd.gd")
const Hills := preload("res://client/hills.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

const WELL := "well"
## From this hour on, until they go to bed.
const EVENING := 19.0
const LIKES: Array[String] = ["friend", "couple"]
const STORM := "storm"
const HIGH := 0.42
## How far each turns to the other one, in radians.
const TURNS := 0.3

## Somebody else needs it tonight, and the two make room.
var is_needed := false

var _pairs := []  # for each bench who sits there, or []
var _benches: Array[Node3D] = []


## Once a frame, before the crowd. `square` is what stands around the well, or null.
func go(model: ViewModel, crowd: Crowd, square: Node3D) -> void:
	var benches := all_in(square)
	var pairs := []
	var free := _pairs_there(model) if not is_needed and not benches.is_empty() else []
	for i in benches.size():
		var before: Array = _pairs[i] if i < _pairs.size() else []
		pairs.append(before if before in free else [])
		free.erase(before)
	for i in benches.size():
		if pairs[i].is_empty() and not free.is_empty():
			pairs[i] = free.pop_front()
	if pairs == _pairs and benches == _benches:
		return
	_pairs = pairs
	_benches = benches
	var places := {}
	for i in benches.size():
		if not pairs[i].is_empty():
			places.merge(_seats(pairs[i], benches[i], model.hills))
	crowd.sit_down(places)


## The first bench that isn't put away, or null.
static func find(square: Node3D) -> Node3D:
	var found := all_in(square)
	return null if found.is_empty() else found[0]


static func all_in(square: Node3D) -> Array[Node3D]:
	var found: Array[Node3D] = []
	if square == null or square.is_queued_for_deletion():
		return found
	for group: Node3D in square.get_children():
		if group.visible and group.find_children("seat*", "Node3D", true, false).size() >= 2:
			found.append(group)
	return found


## The oldest first.
static func _pairs_there(model: ViewModel) -> Array:
	var is_evening := model.hour() >= EVENING and not model.is_festival and not model.is_fast()
	if not is_evening or model.weather.get("kind", "") == STORM:
		return []
	var found := []
	for id: String in model.villagers:
		var other: String = model.villagers[id].beside.get("id", "")
		# Each pair once, whoever of them comes first.
		if id < other and _sit_together(id, other, model):
			found.append([-_age_of(id, model) - _age_of(other, model), id, other])
	found.sort()
	return found.map(func(one: Array) -> Array: return one.slice(1))


static func _sit_together(one: String, other: String, model: ViewModel) -> bool:
	return _has_time_for(one, other, model) and _has_time_for(other, one, model)


static func _has_time_for(id: String, other: String, model: ViewModel) -> bool:
	if id not in model.villagers:
		return false
	var villager := model.villagers[id]
	return (
		villager.place == WELL
		and not villager.is_inside
		and villager.doing in Company.FREE
		and villager.carrying.is_empty()
		and villager.beside.get("id", "") == other
		and villager.beside.get("how", "") in LIKES
	)


static func _age_of(id: String, model: ViewModel) -> int:
	return int(model.people.get(id, {}).get("age", 0))


## Side by side, each turned to the other a little: villager id -> Workplaces.Stand.
static func _seats(pair: Array, bench: Node3D, hills: Hills) -> Dictionary:
	var spots := bench.find_children("seat*", "Node3D", true, false)
	var ground := hills.height_at(bench.global_position.x, bench.global_position.z)
	var found := {}
	for i in 2:
		var spot := (spots[i] as Node3D).global_transform
		var to_other := (spots[1 - i] as Node3D).global_position - spot.origin
		var stand := Workplaces.Stand.new()
		stand.at = Vector2(spot.origin.x, spot.origin.z)
		stand.level = ground + HIGH
		stand.doing = "sit"
		stand.seat = HIGH
		var ahead := atan2(spot.basis.z.x, spot.basis.z.z)
		var way := angle_difference(ahead, atan2(to_other.x, to_other.z))
		stand.facing = ahead + signf(way) * TURNS
		found[pair[i]] = stand
	return found
