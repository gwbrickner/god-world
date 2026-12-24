extends RefCounted
## The hand mill (#708). Whoever strolls by and has nothing else to do pushes one of the two arms of
## its upper stone, and walks round with it. The sim only knows that they're there. The stone turns
## just as fast as they walk, and stands still without them.

const Crowd := preload("res://client/crowd.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

const MILL := "hand_mill"
const GRIND := "grind"
const STONE := "stone"
const ARMS := "work"
## Nobody is busy with these.
const FREE: Array[String] = ["", "play"]

var _turned: Dictionary[String, float] = {}  # mill -> how far its stone has, in radians
var _pushes: Dictionary[String, Workplaces.Stand] = {}  # villager id -> where, by now
var _who: Dictionary[String, Array] = {}  # mill -> the villagers at its arms, or ""


## Once a frame, before the crowd. `shapes` is what's drawn for each place.
func go(delta: float, model: ViewModel, crowd: Crowd, shapes: Dictionary) -> void:
	var before := _who.duplicate(true)
	for mill: String in _who.keys():
		if mill not in shapes:
			for id: String in _who[mill]:
				_pushes.erase(id)
			_who.erase(mill)
	for place: Dictionary in model.places:
		var shape := shapes.get(place["id"]) as PlacedModel
		if place.get("building", "") == MILL and shape != null:
			_find_who_pushes(place["id"], model)
			_turn(delta, place["id"], shape, crowd)
	if _who != before:
		crowd.push_mills(_pushes)


## Each keeps their arm until they go.
func _find_who_pushes(mill: String, model: ViewModel) -> void:
	var arms: Array = _who.get_or_add(mill, ["", ""])
	for i in arms.size():
		if not arms[i].is_empty() and not _is_free(arms[i], mill, model):
			_pushes.erase(arms[i])
			arms[i] = ""
	for id: String in model.villagers:
		var arm := arms.find("")
		if arm >= 0 and id not in arms and _is_free(id, mill, model):
			arms[arm] = id
			_pushes[id] = Workplaces.Stand.new()
			_pushes[id].doing = GRIND
			_pushes[id].goes_along = true


static func _is_free(id: String, mill: String, model: ViewModel) -> bool:
	if id not in model.villagers or model.is_fast():
		return false
	var villager := model.villagers[id]
	var has_time := (
		villager.doing in FREE and villager.carrying.is_empty() and not villager.has_cart
	)
	return villager.place == mill and has_time and not villager.is_inside


func _turn(delta: float, mill: String, shape: PlacedModel, crowd: Crowd) -> void:
	var pushers: Array = _who[mill].filter(func(id: String) -> bool: return not id.is_empty())
	# It waits for whoever is still on the way to their arm.
	if not pushers.is_empty() and pushers.all(crowd.is_at_their_stand):
		var middle := Vector2(shape.position.x, shape.position.z)
		var reach := _pushes[pushers[0]].at.distance_to(middle)
		var turn := crowd.pace_of(pushers[0], GRIND) / maxf(reach, 0.1) * delta
		_turned[mill] = fposmod(_turned.get(mill, 0.0) + turn, TAU)
	var round_it := Basis(Vector3.UP, _turned.get(mill, 0.0))
	for stone: Node3D in shape.find_children(STONE + "_lod*", "Node3D", true, false):
		stone.rotation.y = _turned.get(mill, 0.0)
	var arms := shape.work_spots(ARMS)
	var back := shape.global_transform.affine_inverse()
	for i in mini(arms.size(), _who[mill].size()):
		var id: String = _who[mill][i]
		if not id.is_empty():
			var there := shape.global_transform * Transform3D(round_it) * back * arms[i]
			_pushes[id].at = Vector2(there.origin.x, there.origin.z)
			_pushes[id].facing = atan2(there.basis.z.x, there.basis.z.z)
