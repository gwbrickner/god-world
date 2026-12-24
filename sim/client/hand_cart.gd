extends Node3D
## The village's hand cart (#709). The sim says who has it, and it comes along behind them like a
## trailer. Otherwise it stands in its shelter.

const Hills := preload("res://client/hills.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const CART := "cart"
const GOODS := "goods_"
const SHELTER := "cart_shelter"
const SPOT := "cart"
## From the axle to where the hands are, in metres.
const SHAFTS := 1.14
## Whoever is farther ahead than this has jumped, and the cart stands behind them at once.
const JUMP := 3.0

## Drawn carts, by the shelter that each belongs to.
var carts: Dictionary[String, Node3D] = {}

var _by: Dictionary[String, String] = {}  # shelter -> who has its cart, or ""


## Once a frame, after the crowd.
func go(model: ViewModel, shapes: Dictionary, bodies: Dictionary, library: ModelLibrary) -> void:
	var shelters: Dictionary[String, PlacedModel] = {}
	for place: Dictionary in model.places:
		var shape := shapes.get(place["id"]) as PlacedModel
		if place.get("building", "") == SHELTER and shape != null:
			shelters[place["id"]] = shape
	for id: String in carts.keys():
		if id not in shelters:
			carts[id].queue_free()
			carts.erase(id)
			_by.erase(id)
	_find_who_pulls(shelters, model)
	for id in shelters:
		if id not in carts:
			carts[id] = library.model_set().place(self, CART, Vector3.ZERO)
			carts[id].set_meta(GOODS, -1)
			_park(carts[id], shelters[id])
		var puller := bodies.get(_by[id]) as Node3D
		if puller == null:
			_park(carts[id], shelters[id])
			_load(carts[id], false)
			continue
		_follow(carts[id], puller, model.hills)
		_load(carts[id], not model.villagers[_by[id]].carrying.is_empty())


## The sim doesn't say which cart somebody has. Each keeps theirs, and a new one gets the closest.
func _find_who_pulls(shelters: Dictionary[String, PlacedModel], model: ViewModel) -> void:
	var with_one: Array[String] = []
	for id: String in model.villagers:
		if model.villagers[id].has_cart:
			with_one.append(id)
	for shelter: String in shelters:
		if _by.get(shelter, "") not in with_one:
			_by[shelter] = ""
		with_one.erase(_by[shelter])
	for id in with_one:
		var at := model.drawn_at(id)
		var nearest := ""
		for shelter: String in shelters:
			var off := shelters[shelter].position.distance_to(at)
			var is_free := _by[shelter].is_empty()
			if is_free and (nearest.is_empty() or off < shelters[nearest].position.distance_to(at)):
				nearest = shelter
		if not nearest.is_empty():
			_by[nearest] = id


## The spot is the model's own, and the cart's shafts point along +x, so it's turned to the front.
static func _park(cart: Node3D, shelter: PlacedModel) -> void:
	var spot := shelter.work_spots(SPOT)
	var there := shelter.global_transform if spot.is_empty() else spot[0]
	cart.global_transform = there * Transform3D(Basis(Vector3.UP, -PI / 2.0))


## The hands pull the ends of the shafts, and the axle follows them. That way it cuts the corners
## a little, like a real one, and never goes sideways.
static func _follow(cart: Node3D, puller: Node3D, hills: Hills) -> void:
	var hands := Vector2(puller.position.x, puller.position.z)
	var axle := Vector2(cart.position.x, cart.position.z)
	var way := hands - axle
	if way.length() > JUMP or way.is_zero_approx():
		way = Vector2(sin(puller.rotation.y), cos(puller.rotation.y))
	axle = hands - way.normalized() * SHAFTS
	var low := hills.height_at(axle.x, axle.y)
	var high := hills.height_at(hands.x, hands.y)
	cart.position = Vector3(axle.x, low, axle.y)
	cart.rotation = Vector3(0.0, atan2(-way.y, way.x), atan2(high - low, SHAFTS))


## Full or empty. How much is in it, the sim doesn't say.
static func _load(cart: Node3D, is_full: bool) -> void:
	if cart.get_meta(GOODS) == int(is_full):
		return
	cart.set_meta(GOODS, int(is_full))
	for mesh: MeshInstance3D in ModelSet.meshes(cart):
		if mesh.name.begins_with(GOODS):
			mesh.visible = is_full
