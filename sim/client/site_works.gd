extends Node3D
## What stands around a building that's going up: scaffolding once the walls begin, and the
## material that was brought and isn't built in yet.

const ModelSet := preload("res://client/look/model_set.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Scaffolding := preload("res://client/look/scaffolding.gd")
const SiteMarks := preload("res://client/look/site_marks.gd")

const WALLS := "walls"
const ROOF := "roof"
const WOOD := "wood"
## The front stays free for the door.
const SIDES := ["left", "back"]

## Piles lie on the side without scaffolding, this far from the footprint and from each other.
const PILE_OUT := 0.75
const PILE_APART := 1.5
const SMALLEST_PILE := 0.45
const STACK := "stack"

var _models: ModelSet
var _stages: Array
var _box: AABB
var _scaffold: Node3D
var _has_upper := false
var _piles: Dictionary[String, Node3D] = {}  # by item
var _marks: SiteMarks


## `building` is the model that goes up, and `stages` what they're called.
func _init(models: ModelSet, building: PlacedModel, stages: Array) -> void:
	_models = models
	_stages = stages
	_box = building.size()


## `project` is as in a snapshot. An older sim sends no `cost`: then there are no piles.
func show_works(project: Dictionary) -> void:
	_show_scaffold(int(project["stage"]))
	var cost: Dictionary = project.get("cost", {})
	var delivered: Dictionary = project.get("delivered", {})
	_mark_out(project, cost, delivered)
	var number := 0
	for item: String in cost:
		var left: float = float(delivered.get(item, 0)) / cost[item] - float(project["progress"])
		_show_pile(item, left, number, project)
		number += 1


func is_scaffolded() -> bool:
	return _scaffold != null


## The items that lie there.
func piles() -> Array:
	return _piles.keys().filter(func(item: String) -> bool: return _piles[item].visible)


## One sees a site from the first minute (#726): earth, pegs and a string, and the first posts once
## there's wood for them. The string goes when the second stage begins.
func _mark_out(project: Dictionary, cost: Dictionary, delivered: Dictionary) -> void:
	if _marks == null:
		_marks = SiteMarks.new(_models, Vector2(project["w"], project["d"]), project["id"])
		add_child(_marks)
	var wood: float = float(delivered.get(WOOD, 0)) / cost[WOOD] if WOOD in cost else 0.0
	_marks.show_ready(clampf(wood - float(project["progress"]), 0.0, 1.0))
	_marks.show_string(int(project["stage"]) == 0)


func _show_scaffold(stage: int) -> void:
	if WALLS not in _stages or stage < _stages.find(WALLS):
		return
	var has_upper := ROOF in _stages and stage >= _stages.find(ROOF)
	if _scaffold != null and _has_upper == has_upper:
		return
	if _scaffold != null:
		_scaffold.queue_free()
	_has_upper = has_upper
	_scaffold = Scaffolding.put(_models, self, _box, SIDES, has_upper)


## `share` of all it takes lies there. A small pile is a small one of the same.
func _show_pile(item: String, share: float, number: int, project: Dictionary) -> void:
	if share <= 0.01:
		if item in _piles:
			_piles[item].visible = false
		return
	if item not in _piles:
		if not _models.has_model(item):
			return
		var out: float = project["w"] / 2.0 + PILE_OUT
		_piles[item] = _models.place(self, item, Vector3(out, 0.0, (number - 0.5) * PILE_APART))
		for mesh: MeshInstance3D in ModelSet.meshes(_piles[item]):
			mesh.visible = mesh.name.left(-5) == STACK
	_piles[item].visible = true
	_piles[item].scale = Vector3.ONE * lerpf(SMALLEST_PILE, 1.0, minf(share, 1.0))
