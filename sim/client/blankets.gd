extends RefCounted
## Who lies on which blanket in the wreck (#594). It's an open roof on the beach, so whoever is in
## it can be seen. Everybody has a blanket of their own and keeps it as long as they live there.
## Families lie together, with the children next to a parent.

const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

const WRECK := "wreck"
const CHILDREN: Array[String] = ["small_child", "child"]

var _beds: Dictionary[String, int] = {}  # villager id -> number of the blanket


## The place of everybody who's in the wreck right now, at the foot of their blanket: villager id
## -> Workplaces.Stand. Awake they stand there, and lying down their head is away from the beach.
func places(model: ViewModel, shapes: Dictionary) -> Dictionary:
	var wreck := shapes.get(WRECK) as PlacedModel
	if wreck == null:
		_beds.clear()
		return {}
	var spots := wreck.work_spots("sleep")
	var here := model.villagers.keys().filter(
		func(id: String) -> bool:
			return model.villagers[id].is_inside and model.villagers[id].place == WRECK
	)
	_share_out(here, model, spots.size())
	var found := {}
	for id: String in here:
		if id in _beds:
			var spot := spots[_beds[id]]
			var stand := Workplaces.Stand.new()
			stand.at = Vector2(spot.origin.x, spot.origin.z)
			stand.level = spot.origin.y
			stand.facing = atan2(spot.basis.z.x, spot.basis.z.z)
			found[id] = stand
	return found


func _share_out(here: Array, model: ViewModel, count: int) -> void:
	var live_here: Array = model.homes.get(WRECK, {}).get("residents", []).duplicate()
	for id: String in here:
		if id not in live_here:
			live_here.append(id)  # an older sim doesn't say who lives there
	for id: String in _beds.keys():
		if id not in live_here:
			_beds.erase(id)
	var free := range(count).filter(func(bed: int) -> bool: return bed not in _beds.values())
	for id in in_order(live_here, model):
		if id not in _beds and not free.is_empty():
			_beds[id] = free.pop_front()


## Family by family: one parent, the children, and then the other grown-ups.
static func in_order(ids: Array, model: ViewModel) -> Array[String]:
	var families := {}
	for id: String in ids:
		if id in model.villagers:
			families.get_or_add(model.villagers[id].family, []).append(id)
	var names := families.keys()
	names.sort()
	var found: Array[String] = []
	for family: String in names:
		var members: Array = families[family]
		members.sort()
		var is_child := func(id: String) -> bool:
			return model.villagers[id].looks.get("body", "") in CHILDREN
		var children := members.filter(is_child)
		var grown := members.filter(func(id: String) -> bool: return id not in children)
		found.append_array(grown.slice(0, 1) + children + grown.slice(1))
	return found
