extends RefCounted
## The evening around the campfire (#646). Whoever comes there in the evening sits down on the logs,
## all around it and turned to the fire: friends and couples beside each other, and children between
## their parents. When every seat is taken, the others stand in the gaps. Who came keeps their place
## until they go. The sim only knows that they're there.

const AroundAFire := preload("res://client/around_a_fire.gd")
const Bench := preload("res://client/bench.gd")
const Blankets := preload("res://client/blankets.gd")
const Company := preload("res://client/company.gd")
const Hills := preload("res://client/hills.gd")
const People := preload("res://client/people.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Shipwreck := preload("res://client/shipwreck.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

## Places to stand: in the four gaps between the logs, two in each of the wide ones, as [turn around
## the fire, how far from it]. So nobody is closer than 80 centimetres to the next one.
const STANDS := [
	[0.21, 2.0], [PI + 0.21, 2.0], [PI / 2, 1.95], [-PI / 2, 1.95], [-0.21, 2.0], [PI - 0.21, 2.0]
]
const SEAT := "seat"
const PLAY := "play"  # children come to sit down for it
## How good a place is: next to somebody they like, for each two of theirs on one log, and for each
## metre to the closest stranger.
const BESIDE_KIN := 10.0
const SAME_LOG := 0.6
const PER_METRE := 0.5
const ON_A_LOG := 0.9  # so close are the two seats of one


class Spot:
	extends RefCounted
	var at := Vector2.ZERO
	var facing := 0.0
	var high := 0.0  # of the seat, or 0 to stand


var _who: Dictionary[String, int] = {}  # villager id -> the number of their place
var _here: Array[String] = []
var _fire: PlacedModel
var _spots: Array[Spot] = []


## Once a frame, before the crowd. Returns who has a place there, as villager id ->
## Workplaces.Stand, or null when nothing has changed. `campfire` is null where there's a well.
func go(model: ViewModel, campfire: PlacedModel) -> Variant:
	var here: Array[String] = []
	if campfire != null and is_time(model):
		here = Blankets.in_order(model.villagers.keys().filter(_is_free.bind(model)), model)
	if here == _here and campfire == _fire:
		return null
	_here = here
	if campfire != _fire:
		_fire = campfire
		_who.clear()
		_spots.assign([] if campfire == null else spots_of(campfire))
	for id: String in _who.keys():
		if id not in here:
			_who.erase(id)
	for together: Array in _groups(here, model):
		if not _seat_in_a_row(together, model):
			for id: String in together:
				var best := _best_for(id, model)
				if best >= 0:
					_who[id] = best
	return _stands(model.hills)


static func is_time(model: ViewModel) -> bool:
	var is_evening := model.hour() >= Bench.EVENING and not model.is_festival
	return is_evening and not model.is_fast() and model.weather.get("kind", "") != Bench.STORM


static func _is_free(id: String, model: ViewModel) -> bool:
	var villager := model.villagers[id]
	return (
		villager.place == Bench.WELL
		and not villager.is_inside
		and (villager.doing in Company.FREE or villager.doing == PLAY)
		and villager.carrying.is_empty()
	)


## Every place around it: first the seats, as they follow each other around the fire, and then
## where one can stand.
static func spots_of(campfire: PlacedModel) -> Array[Spot]:
	var found: Array[Spot] = []
	var back := campfire.global_transform.affine_inverse()
	for seat in campfire.work_spots(SEAT):
		var spot := Spot.new()
		spot.at = Vector2(seat.origin.x, seat.origin.z)
		spot.high = (back * seat.origin).y
		spot.facing = atan2(seat.basis.z.x, seat.basis.z.z)
		found.append(spot)
	var middle := Vector2(campfire.global_position.x, campfire.global_position.z)
	for stand: Array in STANDS:
		var turn: float = campfire.global_rotation.y + stand[0]
		var spot := Spot.new()
		spot.at = middle + Vector2(sin(turn), cos(turn)) * stand[1]
		spot.facing = turn + PI
		found.append(spot)
	return found


## Who has just come, the largest groups first: families, with the children between their parents,
## and friends.
func _groups(here: Array[String], model: ViewModel) -> Array:
	var families := {}
	for id in here:
		if id not in _who:
			families.get_or_add(model.villagers[id].family, []).append(id)
	var found := families.values()
	for group: Array in found:
		if group.size() != 1:
			continue
		var beside: Dictionary = model.villagers[group[0]].beside
		for other: Array in found:
			if other == [beside.get("id", "")] and beside.get("how", "") in Bench.LIKES:
				group.append_array(other)
				other.clear()
				break
	found = found.filter(func(group: Array) -> bool: return not group.is_empty())
	found.sort_custom(
		func(one: Array, other: Array) -> bool:
			return [-one.size(), one[0]] < [-other.size(), other[0]]
	)
	return found


## All of them beside each other, as far from the others as they can, or next to somebody of theirs
## who sits there already. Returns false when there's no room for that.
func _seat_in_a_row(together: Array, model: ViewModel) -> bool:
	var seats := _seats()
	var best := []
	var most := -INF
	for start in seats if together.size() <= seats else 0:
		for way: int in [1, -1]:
			var row := range(together.size()).map(
				func(i: int) -> int: return posmod(start + i * way, seats)
			)
			if row.any(func(seat: int) -> bool: return seat in _who.values()):
				continue
			var good := 0.0
			for i in row.size():
				good += _how_good(row[i], together[i], model)
				if i > 0 and _spots[row[i]].at.distance_to(_spots[row[i - 1]].at) < ON_A_LOG:
					good += SAME_LOG
			if good > most + 0.001:
				most = good
				best = row
	for i in best.size():
		_who[together[i]] = best[i]
	return not best.is_empty()


## The number of the best free place, or -1. A seat always comes before a place to stand.
func _best_for(id: String, model: ViewModel) -> int:
	var best := -1
	var most := -INF
	for i in _spots.size():
		if i in _who.values():
			continue
		if best >= 0 and _spots[best].high > 0.0 and _spots[i].high == 0.0:
			break
		var good := _how_good(i, id, model)
		if good > most + 0.001:
			most = good
			best = i
	return best


## For somebody who hasn't one yet, next to those who have.
func _how_good(number: int, id: String, model: ViewModel) -> float:
	var kin := People.closest_kin(id, model)
	var friend: Dictionary = model.villagers[id].beside
	if friend.get("how", "") in Bench.LIKES:
		kin.append(friend["id"])
	var good := 0.0
	var closest := INF
	for other in _who:
		var is_kin := other in kin or model.villagers[other].family == model.villagers[id].family
		if not is_kin:
			closest = minf(closest, _spots[number].at.distance_to(_spots[_who[other]].at))
		elif _is_next(number, _who[other]):
			good += BESIDE_KIN
	return good + (0.0 if closest == INF else closest * PER_METRE)


## Seats are numbered around the fire. Whoever stands is next to nobody.
func _is_next(one: int, other: int) -> bool:
	var seats := _seats()
	if one >= seats or other >= seats:
		return false
	var apart := absi(one - other)
	return apart == 1 or apart == seats - 1


func _seats() -> int:
	return _spots.filter(func(spot: Spot) -> bool: return spot.high > 0.0).size()


func _stands(hills: Hills) -> Dictionary:
	var found := {}
	for id in _who:
		var spot := _spots[_who[id]]
		var middle := Vector2(_fire.global_position.x, _fire.global_position.z)
		var stand := Workplaces.Stand.new()
		stand.at = spot.at
		stand.facing = spot.facing
		stand.gate = AroundAFire.new(middle, spot.at)
		if spot.high > 0.0:
			stand.level = hills.height_at(spot.at.x, spot.at.y) + spot.high
			stand.doing = "sit"
			stand.seat = spot.high
		found[id] = stand
	return found
