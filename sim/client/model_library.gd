extends RefCounted
## Finds the model for what the sim sends, by its content id: in the era it was built in, then in
## the one before. Without one it gives null, and the island view draws a box. So art can arrive
## one model at a time. models.json is written by art/to_game.py.

const Forest := preload("res://client/forest.gd")
const Materials := preload("res://client/look/materials.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const People := preload("res://client/look/people.gd")
const SiteWorks := preload("res://client/site_works.gd")
const PlacedModel := preload("res://client/placed_model.gd")

const Wardrobe := preload("res://client/wardrobe.gd")

const FOLDER := "res://models"

## Oldest first, as in content/eras/.
const ERAS: Array[String] = ["medieval", "renaissance"]

## What was there from the start has no `building`, but the sim counts these as one too (see
## Construction._is_first): where people sleep is a house, and the food store is a storehouse.
const STANDS_FOR := {"sleep": "house", "eat": "storehouse"}

## Buildings that look like something else that has a model.
const LOOKS_LIKE := {"dug_well": "well"}

const FORESTS := "forest_"
## An older sim sends how much there is.
const ONCE_FULL: Array[String] = ["fishing_spot", "shell_beach"]
const FIRST_FOREST := "forest_1"

const GRAVE := "grave"
const BODIES: Array[String] = ["adult", "elder", "child", "small_child"]

var _folder: String
var _known := {}  # era -> content id -> what models.json says
var _scenes: Dictionary[String, PackedScene] = {}  # null for a file that isn't there
var _materials: Materials
var _model_set: ModelSet
var _people: People
var _wardrobe: Wardrobe


## With another folder, like "", there are no models at all.
func _init(folder := FOLDER) -> void:
	_folder = folder
	var file := folder.path_join("models.json")
	if FileAccess.file_exists(file):
		_known = JSON.parse_string(FileAccess.get_file_as_string(file))


## A place as in `world_static`, or a project as in a snapshot, where it stands. Null without
## a model. A forest is many of them.
func of_place(place: Dictionary) -> Node3D:
	var forest := _forest(place)
	if forest != null:
		return forest
	var model: PlacedModel = null
	for id in _ids_of(place):
		model = make(id, place)
		if model != null:
			break
	# A field has no front, so it stays as the sim laid it out.
	if model != null and (model.has_spot("door") or "w" not in place):
		model.rotation.y = turn_to_well(Vector2(place["x"], place["z"]))
	# The sea lies straight outward.
	if model != null:
		model.set_amount(place.get("amount", 0.0))
		if place["id"] in ONCE_FULL and "amount" not in place:
			model.show_left(0.0)  # the fish swim along the shore, and the shells lie anywhere
	if model != null and not is_nan(model.shore):
		model.rotation.y = atan2(-place["x"], -place["z"])
	return model


func _forest(place: Dictionary) -> Forest:
	# One that the god planted, "forest_2", is like the first.
	var id: String = FIRST_FOREST if place["id"].begins_with(FORESTS) else place["id"]
	var about: Dictionary = _known.get(ERAS[0], {}).get(id, {})
	if "trees" not in about:
		return null
	var load_model := func(file: String) -> PlacedModel: return _placed(_path(ERAS[0], file), {})
	for kind: String in ["trees", "stumps", "bushes"]:
		for file: String in about[kind]:
			if _scene(_path(ERAS[0], file)) == null:
				return null
	var known := about.merged({"amount": place.get("amount", about["amount"])}, true)
	var forest := Forest.new(place["id"], place["radius"], known, load_model)
	forest.position = Vector3(place["x"], 0.0, place["z"])
	return forest


func of_grave(grave: Dictionary) -> PlacedModel:
	return make(GRAVE, grave)


## The kit that villagers are made from, or null without it.
func people() -> People:
	if _people == null and _has_all_bodies():
		_use_materials()
		_people = People.new(_model_set, _materials.palette)
	return _people


## Every part of the kit. Only there when `people` is.
func wardrobe() -> Wardrobe:
	if _wardrobe == null:
		var scenes := {}
		for body in BODIES:
			scenes[body] = _scene(_path(ERAS[0], body))
		_use_materials()
		_wardrobe = Wardrobe.new(scenes, _materials)
	return _wardrobe


## What stands around a building that goes up, for the model that `of_place` gave for it.
func works_for(model: PlacedModel) -> SiteWorks:
	return SiteWorks.new(_model_set, model, model.stages())


## A model of this kind for one `thing` of the world, which has an `id`, `x` and `z`.
func make(id: String, thing: Dictionary) -> PlacedModel:
	# An era that's newer than this app has no models here, so it's the newest that has.
	var newest := ERAS.find(thing.get("era", ERAS[0]))
	for i in range(newest if newest >= 0 else ERAS.size() - 1, -1, -1):
		var about: Dictionary = _known.get(ERAS[i], {}).get(id, {})
		if "files" not in about:
			continue
		var model := _placed(_path(ERAS[i], file_for(thing, about["files"])), about)
		if model == null:
			continue
		model.position = Vector3(thing["x"], 0.0, thing["z"])
		return model
	return null


## Which of a kind's models this thing gets. Always the same one, on every device: the sim saves
## a number with each place and project. With an older sim, and for graves, it comes from the id.
static func file_for(thing: Dictionary, files: Array) -> String:
	var number := int(thing.get("look", String(thing["id"]).hash()))
	return files[number % files.size()]


## Which way the front of a model has to look to face the well in the middle of the island, in
## quarter turns, so that walls stay in line with the footprint.
static func turn_to_well(at: Vector2) -> float:
	return 0.0 if at.is_zero_approx() else snappedf(atan2(-at.x, -at.y), PI / 2.0)


## The content ids to look for, the best first.
static func _ids_of(place: Dictionary) -> Array[String]:
	if "building" in place:
		var building: String = place["building"]
		return [building, LOOKS_LIKE[building]] if building in LOOKS_LIKE else [building]
	var ids: Array[String] = [place["id"]]
	if "looks_like" in place:  # a campfire, where people from a shipwreck have no well
		ids.push_front(place["looks_like"])
	for activity: String in STANDS_FOR:
		if activity in place.get("provides", []):
			ids.append(STANDS_FOR[activity])
	return ids


## Whether it has the model of a home, also one that was there from the start.
static func is_house(place: Dictionary) -> bool:
	return _ids_of(place).has(STANDS_FOR["sleep"])


## The paint and the palette that everything on the island shares.
func materials() -> Materials:
	_use_materials()
	return _materials


## Puts models in the scene that aren't in models.json, like what stands in a yard.
func model_set() -> ModelSet:
	_use_materials()
	return _model_set


func _use_materials() -> void:
	if _materials == null:
		_materials = Materials.new()
		_model_set = ModelSet.new(_materials.paints)


func _has_all_bodies() -> bool:
	return BODIES.all(func(body: String) -> bool: return _is_imported(_path(ERAS[0], body)))


func _path(of_era: String, file: String) -> String:
	return "%s/%s/%s.glb" % [_folder, of_era, file]


## Null when the file isn't there.
func _placed(path: String, about: Dictionary) -> PlacedModel:
	var scene := _scene(path)
	if scene == null:
		return null
	_use_materials()
	return PlacedModel.new(scene, about, _materials)


func _scene(path: String) -> PackedScene:
	if path not in _scenes:
		_scenes[path] = load(path) if _is_imported(path) else null
	return _scenes[path]


## Godot says that a model exists before the project was ever imported, and then can't load it.
static func _is_imported(path: String) -> bool:
	var about := ConfigFile.new()
	return (
		about.load(path + ".import") == OK
		and ResourceLoader.exists(about.get_value("remap", "path", ""))
	)
