extends Node3D
## The village's animals (#630), from what the snapshot says about them. Sheep and hens are in
## their pens, or in the field that they got out to. pen_life.gd says where each one stands, and
## beast.gd moves it there.

const Animals := preload("res://client/look/animals.gd")
const Beast := preload("res://client/beast.gd")
const Cats := preload("res://client/cats.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PathFinder := preload("res://path_finder.gd")
const PenLife := preload("res://client/pen_life.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Roamers := preload("res://client/roamers.gd")
const Person := preload("res://client/person.gd")
const ViewModel := preload("res://client/view_model.gd")
const WayHome := preload("res://client/way_home.gd")

const STORM := "storm"
const STAND := "stand"
const SPEEDS := {"sheep": 0.5, "chicken": 0.4}
## How fast they get out to a field, or home again.
const RUNS := 1.7
## The number of the one that's a rooster, if there are so many.
const ROOSTER := 2
## In a field, how close to its edge, in metres.
const FIELD_ROOM := 0.7
const FLOOR := 0.03
## How far in front of a place its ring of paths is.
const BEFORE := 0.6


## What a path needs to know of a place.
class Round:
	extends RefCounted
	var id := ""  # the path finder tells places apart by it
	var position := Vector2.ZERO
	var radius := 0.0


## Where one animal ought to be, and what it does there.
class Plan:
	extends RefCounted
	var kind := ""
	var at := Vector2.ZERO  # on the island
	var doing := ""
	var pen := ""  # its own
	var field := ""  # the one that it got out to, or ""


## "pen/kind/number" -> Beast. Loose ones are "pen/kind/loose/number".
var beasts: Dictionary[String, Beast] = {}

## Dogs and geese.
var roamers := Roamers.new()
var cats := Cats.new()

## Everybody who's drawn, by villager id.
var bodies: Dictionary[String, Node3D] = {}

var _model: ViewModel
var _animals: Animals
var _library: ModelLibrary
var _pens: Dictionary[String, PlacedModel] = {}
var _homes: Dictionary[String, String] = {}  # beast -> the pen it belongs to
var _ways_home: Dictionary[String, WayHome] = {}  # pen -> its loose ones, with somebody
var _seen_snapshot := -1
var _visit := -1
var _paths: PathFinder
var _paths_for := -1  # the static_version that they were made for


func _init() -> void:
	add_child(roamers)
	add_child(cats)


func use_library(library: ModelLibrary) -> void:
	roamers.forget()
	cats.forget()
	_library = library
	_animals = null
	for pen in _ways_home:
		_ways_home[pen].end()
	_ways_home.clear()
	for beast: Beast in beasts.values():
		beast.queue_free()
	beasts.clear()
	_seen_snapshot = -1
	_visit = -1


## Once a frame. `shapes` is what's drawn for each place, and `people` where everybody is who can
## be seen.
func go(delta: float, model: ViewModel, camera: Camera3D, shapes: Dictionary, people := {}) -> void:
	_model = model
	if _library.people() == null:
		return  # the models aren't there
	if _animals == null:
		_animals = Animals.new(_library.model_set(), _library.materials().palette)
	roamers.go(delta, model, camera, _animals, people)
	cats.go(delta, model, camera, _animals, shapes)
	if _seen_snapshot != model.snapshot_version:
		_seen_snapshot = model.snapshot_version
		_tell_them(shapes)
		_visit = model.visit
	var grounds := {}
	for pen in _pens:
		if is_instance_valid(_pens[pen]):
			grounds[pen] = _ground_around(_pens[pen])
	for pen in _ways_home:
		_lead_home(pen, people)
	for id in beasts:
		beasts[id].go(delta, grounds.get(_homes[id], model.hills.height_at), camera)


## A pen's floor is level, and the land around it isn't. Outside the fence one goes over into the
## other within a metre.
func _ground_around(pen: PlacedModel) -> Callable:
	var back := pen.transform.affine_inverse()
	var level := pen.position.y + FLOOR
	var hills := _model.hills
	return func(x: float, z: float) -> float:
		var at := back * Vector3(x, 0.0, z)
		var out := (Vector2(at.x, at.z) - PenLife.INSIDE.get_center()).abs()
		var off := (out - PenLife.INSIDE.size / 2.0).max(Vector2.ZERO).length()
		return lerpf(level, hills.height_at(x, z), smoothstep(0.2, 1.2, off))


func _tell_them(shapes: Dictionary) -> void:
	var plans: Dictionary[String, Plan] = {}
	_pens.clear()
	for id: String in _model.pens:
		if shapes.get(id) is PlacedModel:
			_pens[id] = shapes[id]
			_plan_a_pen(_model.pens[id], shapes, plans)
	_find_who_leads(plans)
	_keep_who_moves(plans)
	for id: String in beasts.keys():
		if id not in plans:
			beasts[id].queue_free()
			beasts.erase(id)
			_homes.erase(id)
	for id in plans:
		_tell(id, plans[id])


func _plan_a_pen(pen: Dictionary, shapes: Dictionary, plans: Dictionary[String, Plan]) -> void:
	var id: String = pen["place"]
	var is_stormy: bool = _model.weather.get("kind", "") == STORM
	var numbers := {}
	for one: Array in PenLife.arrange(
		id, int(pen["sheep"]), int(pen["chicken"]), _model.tick, is_stormy
	):
		var i: int = numbers.get(one[0], 0)
		numbers[one[0]] = i + 1
		var plan := _plan(one[0], _on_island(one[1], _pens[id]), id, i)
		plans["%s/%s/%d" % [id, plan.kind, i]] = plan
	var loose: Dictionary = pen.get("loose", {})
	var field := shapes.get(loose.get("field", "")) as PlacedModel
	if field == null:
		return
	for kind: String in [PenLife.SHEEP, PenLife.CHICKEN]:
		for i in mini(int(loose[kind]), PenLife.MOST):
			var name := "%s/%s/loose/%d" % [id, kind, i]
			var plan := _plan(kind, _on_island(_spot_in(field, name), field), id, i)
			plan.field = loose["field"]
			plans[name] = plan


func _plan(kind: String, at: Vector2, pen: String, i: int) -> Plan:
	var plan := Plan.new()
	plan.kind = kind
	plan.at = at
	plan.pen = pen
	plan.doing = PenLife.doing(pen, kind, i, _model.tick, _model.hour())
	return plan


static func _on_island(at: Vector2, shape: PlacedModel) -> Vector2:
	var there := shape.transform * Vector3(at.x, 0.0, at.y)
	return Vector2(there.x, there.z)


static func _in_pen(at: Vector2, pen: PlacedModel) -> Vector2:
	var there := pen.transform.affine_inverse() * Vector3(at.x, 0.0, at.y)
	return Vector2(there.x, there.z)


## Always the same one for the same animal, and never at the fence.
static func _spot_in(field: PlacedModel, id: String) -> Vector2:
	var box := field.size()
	var half := Vector2(box.size.x, box.size.z) / 2.0 - Vector2.ONE * FIELD_ROOM
	var luck := PenLife.luck([id])
	var share := Vector2(luck % 101, luck / 101 % 101) / 50.0 - Vector2.ONE
	return Vector2(box.get_center().x, box.get_center().z) + share * half


## Whoever gets out, or comes home, is the same animal and walks there. It only gets another id.
func _keep_who_moves(plans: Dictionary[String, Plan]) -> void:
	for id in plans:
		if id in beasts:
			continue
		for old: String in beasts.keys():
			if (
				old not in plans
				and _homes[old] == plans[id].pen
				and beasts[old].kind == plans[id].kind
			):
				beasts[id] = beasts[old]
				_homes[id] = _homes[old]
				beasts.erase(old)
				_homes.erase(old)
				break


func _tell(id: String, plan: Plan) -> void:
	if id not in beasts:
		beasts[id] = Beast.new(_animals, _looks_of(id, plan), id)
		_homes[id] = plan.pen
		add_child(beasts[id])
		beasts[id].put(plan.at, absi(id.hash()) % 628 / 100.0)
	var beast := beasts[id]
	beast.doing = plan.doing
	if _visit != _model.visit:
		beast.put(plan.at, beast.facing)  # they've been there all the time
	elif not plan.field.is_empty() and plan.pen in _ways_home:
		pass  # it goes along with somebody
	elif _model.is_fast():
		beast.route.clear()  # they stand where they are
		beast.doing = STAND
	elif beast.goal().distance_to(plan.at) > 0.05:
		beast.route = _way_to(plan, beast.at)
		beast.speed = SPEEDS[plan.kind]
		if not plan.field.is_empty() or not _is_inside(beast.at, _pens[plan.pen]):
			beast.speed = RUNS


## Whoever takes animals home: the one closest to where they were. In fast speed they only stand.
func _find_who_leads(plans: Dictionary[String, Plan]) -> void:
	var free := _model.villagers.keys().filter(
		func(id: String) -> bool: return _model.villagers[id].leads and not _model.is_fast()
	)
	var found := {}
	for plan: Plan in plans.values():
		if plan.field.is_empty() or plan.pen in found:
			continue
		var best := ""
		for id: String in free:
			var at := _model.villagers[id].to
			if (
				best.is_empty()
				or at.distance_to(plan.at) < _model.villagers[best].to.distance_to(plan.at)
			):
				best = id
		if plan.pen in _ways_home and _ways_home[plan.pen].person in free:
			best = _ways_home[plan.pen].person
		if not best.is_empty():
			found[plan.pen] = best
			free.erase(best)
	for pen: String in _ways_home.keys():
		if found.get(pen, "") != _ways_home[pen].person:
			_ways_home[pen].end()
			_ways_home.erase(pen)
	for pen: String in found:
		if pen not in _ways_home:
			_ways_home[pen] = WayHome.new(found[pen])
		var before := _on_island(Vector2(0.0, _radius_of(pen) + BEFORE), _pens[pen])
		_ways_home[pen].set_way(_around_everything(_model.villagers[found[pen]].to, before))


func _lead_home(pen: String, people: Dictionary) -> void:
	var way := _ways_home[pen]
	if way.person not in people:
		return
	var sheep: Array[Beast] = []
	var hens: Array[Beast] = []
	for id in beasts:
		if id.begins_with("%s/" % pen) and "/loose/" in id:
			(sheep if beasts[id].kind == PenLife.SHEEP else hens).append(beasts[id])
	var body := bodies.get(way.person) as Person
	way.go(body, people[way.person], sheep, hens, _library.model_set())


func _looks_of(id: String, plan: Plan) -> Dictionary:
	var is_its_number := plan.field.is_empty() and id.ends_with("/%d" % ROOSTER)
	var is_rooster := plan.kind == PenLife.CHICKEN and is_its_number
	return {
		"kind": plan.kind,
		"coat": absi((id + " coat").hash()) % 12,
		"part": "rooster" if is_rooster else "hen",
	}


static func _is_inside(at: Vector2, pen: PlacedModel) -> bool:
	return PenLife.INSIDE.grow(0.3).has_point(_in_pen(at, pen))


## Inside the pen around what stands there, and from one place to another by the gate and around
## every house.
func _way_to(plan: Plan, from: Vector2) -> Array[Vector2]:
	var pen := _pens[plan.pen]
	var found: Array[Vector2] = []
	var is_inside := _is_inside(from, pen)
	if plan.field.is_empty() and is_inside:
		for step in PenLife.way(_in_pen(from, pen), _in_pen(plan.at, pen)):
			found.append(_on_island(step, pen))
		return found
	var gate := _on_island(PenLife.GATE, pen)
	var before := _on_island(Vector2(0.0, _radius_of(plan.pen) + BEFORE), pen)
	if is_inside:
		for step in PenLife.way(_in_pen(from, pen), PenLife.HUB):
			found.append(_on_island(step, pen))
		found.append_array([gate, before])
	if plan.field.is_empty():
		found.append_array(_around_everything(from, before))
		found.append_array([gate, _on_island(PenLife.HUB, pen)])
		for step in PenLife.way(PenLife.HUB, _in_pen(plan.at, pen)):
			found.append(_on_island(step, pen))
	else:
		found.append_array(_around_everything(before if is_inside else from, plan.at))
	return found


func _radius_of(id: String) -> float:
	for place: Dictionary in _model.places:
		if place["id"] == id:
			return place["radius"]
	return 0.0


## A path between two spots that keeps clear of every place. Someone inside a place, like a field,
## goes straight out of it first.
func _around_everything(from: Vector2, to: Vector2) -> Array[Vector2]:
	if _paths == null or _paths_for != _model.static_version:
		_paths_for = _model.static_version
		var all := []
		for place: Dictionary in _model.places:
			var one := Round.new()
			one.id = place["id"]
			one.position = Vector2(place["x"], place["z"])
			one.radius = place["radius"]
			all.append(one)
		_paths = PathFinder.new(_model.island_radius, all)
	var start := _outside(from, to)
	var end := _outside(to, from)
	var found: Array[Vector2] = [start]
	found.append_array(_paths.find_path(start, end))
	if found[-1] != end:
		found.append(end)
	if end != to:
		found.append(to)
	return found


## The spot itself, or the closest one outside the place that it's in, on the side of `other`.
func _outside(at: Vector2, other: Vector2) -> Vector2:
	for place: Dictionary in _model.places:
		var middle := Vector2(place["x"], place["z"])
		var reach: float = place["radius"] + BEFORE
		if at.distance_to(middle) < reach:
			return middle + middle.direction_to(other) * reach
	return at
