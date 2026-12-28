extends RefCounted
## Who moves what stands on a big deposit (#727): one of those who dig there walks in the crane's
## wheel, pushes the clay mill round or brings the ore cart out. The others dig at the building's
## own spots. The sim only knows that they gather there. How it all moves is the artist's
## (look/deposit_works.gd).

const Crowd := preload("res://client/crowd.gd")
const DepositWorks := preload("res://client/look/deposit_works.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")

const BUILDINGS: Array[String] = ["quarry_crane", "clay_works", "mine"]
const DIG := "dig"
const SAME_SPOT := 1.0


## One building at work.
class Crew:
	extends RefCounted
	var shape: PlacedModel
	var works: DepositWorks
	var deposit := ""
	var who := ""
	var stand := Workplaces.Stand.new()


var _crews: Dictionary[String, Crew] = {}  # building's place id -> its crew
var _told := {}


## Once a frame, before the crowd. `shapes` is what's drawn for each place.
func go(delta: float, model: ViewModel, crowd: Crowd, shapes: Dictionary) -> void:
	for id: String in _crews.keys():
		if shapes.get(id) != _crews[id].shape:
			_crews.erase(id)
	for place: Dictionary in model.places:
		var shape := shapes.get(place["id"]) as PlacedModel
		if place.get("building", "") in BUILDINGS and shape != null and place["id"] not in _crews:
			_crews[place["id"]] = _crew_for(place, shape, model)
	var movers := {}
	var over := {}
	for id in _crews:
		var crew := _crews[id]
		if not crew.deposit.is_empty():
			over[crew.deposit] = id
		_find_who(crew, id, model)
		_move(delta, crew, crowd)
		if not crew.who.is_empty():
			movers[crew.who] = crew.stand
	crowd.built_over = over
	if movers != _told:
		_told = movers
		crowd.push_mills(movers, "deposits")


static func _crew_for(place: Dictionary, shape: PlacedModel, model: ViewModel) -> Crew:
	var crew := Crew.new()
	crew.shape = shape
	crew.works = DepositWorks.new(shape)
	crew.stand.goes_along = true
	for other: Dictionary in model.places:
		var off := Vector2(other["x"] - place["x"], other["z"] - place["z"])
		if other["id"] != place["id"] and off.length() <= SAME_SPOT:
			crew.deposit = other["id"]
	return crew


## They keep at it until they go.
func _find_who(crew: Crew, id: String, model: ViewModel) -> void:
	if _digs_there(crew.who, crew, id, model):
		return
	crew.who = ""
	for other: String in model.villagers:
		if _digs_there(other, crew, id, model):
			crew.who = other
			return


static func _digs_there(who: String, crew: Crew, id: String, model: ViewModel) -> bool:
	if who not in model.villagers or model.is_fast():
		return false
	var villager := model.villagers[who]
	return villager.doing == DIG and villager.place in [id, crew.deposit]


func _move(delta: float, crew: Crew, crowd: Crowd) -> void:
	if not crew.who.is_empty() and crowd.is_at_their_stand(crew.who):
		crew.works.go(crowd.pace_of(crew.who, crew.works.doing()) * delta)
	var there := crew.shape.global_transform * crew.works.stand()
	crew.stand.at = Vector2(there.origin.x, there.origin.z)
	crew.stand.level = there.origin.y
	crew.stand.facing = atan2(there.basis.z.x, there.basis.z.z)
	crew.stand.doing = crew.works.doing()
