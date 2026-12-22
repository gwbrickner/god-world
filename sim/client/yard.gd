extends RefCounted
## What stands around a house, by rule: it tells who lives there without a word. Nobody places
## anything by hand, and it's the same on every device. See the table in
## docs/plans/art-in-the-world.md; what has no model yet is left out.

const ModelSet := preload("res://client/look/model_set.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const YARD := "Yard"
const MOST := 6
## How far from the wall things stand, in metres. People walk farther out.
const OUT := 0.45
const CHILDREN: Array[String] = ["child", "small_child"]
const CUTS_WOOD: Array[String] = ["woodcutter", "builder"]
const FIRE_WOOD_IN: Array[String] = ["autumn", "winter"]

## Which part of a model to show, for those that have several, and how it's turned next to a
## wall on the right-hand side, so that its long side lies along it.
const THINGS := {
	"woodpile": ["", 0.0],
	"chopping_block": ["", 20.0],
	"stone": ["stack", 90.0],
	"food": ["basket", 0.0],
	"barrel": ["", 0.0],
	"bench": ["", 90.0],
}
## Where they can stand: which side of the house, and how far along it from its middle.
const SPOTS := [
	["right", -1.0], ["left", -1.0], ["back", 1.1], ["back", -1.1], ["right", 1.0], ["left", 1.0]
]
const TURNS := {"right": 0.0, "back": 90.0, "left": 180.0}
## At the door of a house where nobody lives.
const WEEDS := 9


## What this house has around it: names of models, or weeds for an empty one.
static func things_for(id: String, model: ViewModel, season: String) -> Array[String]:
	var found: Array[String] = []
	if id not in model.homes:
		return found
	var residents: Array = model.homes[id].get("residents", [])
	if residents.is_empty():
		for i in WEEDS:
			found.append("tall_grass")
		return found
	var trades := {}
	for resident: String in residents:
		if resident in model.villagers:
			trades[model.villagers[resident].trade] = true
	var cuts_wood := CUTS_WOOD.any(func(trade: String) -> bool: return trade in trades)
	if cuts_wood or season in FIRE_WOOD_IN:
		found.append("woodpile")
	if cuts_wood:
		found.append("chopping_block")
	if "stonecutter" in trades:
		found.append("stone")
	if "gatherer" in trades or "healer" in trades:
		found.append("food")
	for always: String in ["barrel", "bench"]:
		if (id + always).hash() % 10 < 6:
			found.append(always)
	return found.slice(0, MOST)


## Puts it there, and takes away what's there from before if it's something else.
static func set_out(
	house: PlacedModel, id: String, things: Array[String], models: ModelSet
) -> void:
	var old := house.get_node_or_null(YARD)
	if old != null:
		if old.get_meta("things") == things:
			return
		house.remove_child(old)
		old.free()
	var yard := Node3D.new()
	yard.name = YARD
	yard.set_meta("things", things)
	house.add_child(yard)
	var walls := house.walls()
	var first := id.hash() % SPOTS.size()
	for i in things.size():
		if things[i] == "tall_grass":
			_put_weed(yard, walls, i, models)
			continue
		var spot: Array = SPOTS[(first + i) % SPOTS.size()]
		var about: Array = THINGS[things[i]]
		var thing := models.place(yard, things[i], _at(walls, spot), about[1] + TURNS[spot[0]])
		for mesh: MeshInstance3D in ModelSet.meshes(thing):
			mesh.set_instance_shader_parameter("lit", 0.0)
			mesh.visible = about[0] == "" or mesh.name.left(-5) == about[0]


static func _at(walls: AABB, spot: Array) -> Vector3:
	var middle := walls.get_center()
	match spot[0]:
		"right":
			return Vector3(walls.end.x + OUT, 0.0, middle.z + spot[1])
		"left":
			return Vector3(walls.position.x - OUT, 0.0, middle.z + spot[1])
	return Vector3(middle.x + spot[1], 0.0, walls.position.z - OUT)


static func _put_weed(yard: Node3D, walls: AABB, i: int, models: ModelSet) -> void:
	var across := (i % 5 - 2) * 0.36
	var at := Vector3(walls.get_center().x + across, 0.0, walls.end.z + 0.2 + 0.3 * (i / 5))
	models.place(yard, "tall_grass", at, i * 77.0, 1.0 + 0.2 * (i % 3))
