extends Node3D
## Dogs and geese (#630), which walk about the island. The sim says where each of them is. A dog
## keeps beside the person it belongs to, as they're drawn, and the geese are wherever they've gone
## to steal something.

const Animals := preload("res://client/look/animals.gd")
const Beast := preload("res://client/beast.gd")
const Names := preload("res://client/names.gd")
const PenLife := preload("res://client/pen_life.gd")
const ViewModel := preload("res://client/view_model.gd")

const DOG := "dog"
const GOOSE := "goose"
const STAND := "stand"
const SLEEP := "sleep"

## A dog follows from the first distance on and is close enough at the second, in metres.
const FOLLOWS_FROM := 1.5
const CLOSE := 0.85
## The slowest and the fastest they go, in metres a second, and how fast a dog catches up.
const SLOWEST := 0.35
const FASTEST := 3.6
const CATCHES_UP := 1.3
## A goose that's so far off is put there: it never ran that far.
const TOO_FAR := 28.0
## Geese don't like it when somebody comes this close.
const HISSES := 2.0
const NIGHT_FROM := 21.0
const NIGHT_TO := 5.0
## Every so many minutes of the game they do something else.
const CHANGES := 6
const DOES := {
	DOG: ["sit", "sit", "sit", "lie", "wag", STAND],
	GOOSE: ["eat", "eat", STAND, STAND, "stretch"],
}
const LABEL_UP := 0.85

var beasts: Dictionary[String, Beast] = {}

var _seen_snapshot := -1
var _visit := -1
var _was_fast := false
var _known := {}  # id -> its entry in the snapshot
var _just_put := {}  # dogs that begin beside their person, if that one is outdoors


func forget() -> void:
	for beast: Beast in beasts.values():
		beast.queue_free()
	beasts.clear()
	_seen_snapshot = -1
	_visit = -1


## Once a frame. `people` is where everybody is who can be seen, by villager id.
func go(
	delta: float, model: ViewModel, camera: Camera3D, animals: Animals, people: Dictionary
) -> void:
	if _seen_snapshot != model.snapshot_version:
		_seen_snapshot = model.snapshot_version
		_meet(model, animals, people)
	for id in beasts:
		var beast := beasts[id]
		if beast.kind == DOG:
			_follow(beast, _known[id], people)
		elif beast.is_there():
			_mind_people(beast, people, model.tick, id)
		beast.go(delta, model.hills.height_at, camera)
		(beast.get_child(-1) as Label3D).position = beast.feet() + Vector3.UP * LABEL_UP


func _meet(model: ViewModel, animals: Animals, people: Dictionary) -> void:
	_known.clear()
	_just_put.clear()
	for entry: Dictionary in model.animals:
		_known[entry["id"]] = entry
	for id: String in beasts.keys():
		if id not in _known:
			beasts[id].queue_free()
			beasts.erase(id)
	# In fast time they stand where they are, and afterwards they're where the sim has them.
	var has_just_come := _visit != model.visit
	var is_put := _was_fast
	_visit = model.visit
	_was_fast = model.is_fast()
	for id: String in _known:
		var entry: Dictionary = _known[id]
		var there := Vector2(entry["x"], entry["z"])
		var is_new := id not in beasts
		if is_new:
			var looks := {"kind": entry["kind"], "coat": absi((id + " coat").hash()) % 12}
			beasts[id] = Beast.new(animals, looks, id)
			add_child(beasts[id])
			beasts[id].add_child(Names.label(name_of(entry, model)))
		var beast := beasts[id]
		(beast.get_child(-1) as Label3D).text = name_of(entry, model)
		if beast.kind == DOG and (is_new or has_just_come or is_put):
			_just_put[id] = true
		if is_new or has_just_come:
			beast.put(there, absi(id.hash()) % 628 / 100.0 if is_new else beast.facing)
		elif model.is_fast():
			beast.route.clear()
		elif is_put or beast.kind != DOG and beast.at.distance_to(there) > TOO_FAR:
			beast.put(there, beast.facing)
		elif entry.get("owner", "") in people:
			pass  # it goes along with them, wherever the sim has it
		elif beast.at.distance_to(there) > 0.05:
			beast.route = [there]
			var pace := beast.at.distance_to(there) / maxf(model.seconds_left(), 0.3)
			beast.speed = clampf(pace, SLOWEST, FASTEST)
		beast.doing = what_it_does(entry["kind"], id, model)


## A word of animal_moves.json for one that's not on its way.
static func what_it_does(kind: String, id: String, model: ViewModel) -> String:
	if model.is_fast():
		return STAND
	if model.hour() >= NIGHT_FROM or model.hour() < NIGHT_TO:
		return SLEEP
	var words: Array = DOES[kind]
	return words[PenLife.luck([id, model.tick / CHANGES]) % words.size()]


## Like "Bello, Tom Holt's dog".
static func name_of(entry: Dictionary, model: ViewModel) -> String:
	if entry["kind"] != DOG:
		return ""
	var found: String = entry.get("name", "A dog")
	var owner_id: String = entry.get("owner", "")
	if owner_id in model.villagers:
		found += ", %s's dog" % model.villagers[owner_id].name
	return found


## The dog goes along with its person as they're drawn, however far that is. The sim only looks
## where they are once an hour, and its place counts while they're indoors.
func _follow(beast: Beast, entry: Dictionary, people: Dictionary) -> void:
	if _was_fast:
		return
	if entry.get("owner", "") not in people:
		beast.looks = NAN
		return
	var feet: Vector3 = people[entry["owner"]]
	var person := Vector2(feet.x, feet.z)
	if _just_put.erase(entry["id"]):
		var way := Vector2(entry["x"], entry["z"]) - person
		way = way.normalized() if way.length() > 0.1 else Vector2.DOWN
		beast.put(person + way * CLOSE, atan2(-way.x, -way.y))
	var far := beast.at.distance_to(person)
	if far > FOLLOWS_FROM or not beast.is_there() and far > CLOSE:
		beast.route = [person + person.direction_to(beast.at) * CLOSE]
		beast.speed = clampf(far * CATCHES_UP, SLOWEST, FASTEST)
	else:
		beast.route.clear()
	if beast.is_there():
		var way := person - beast.at
		beast.looks = atan2(way.x, way.y)


## A goose that somebody comes too close to turns to them and hisses.
static func _mind_people(beast: Beast, people: Dictionary, tick: int, id: String) -> void:
	beast.looks = NAN
	for feet: Vector3 in people.values():
		var way := Vector2(feet.x, feet.z) - beast.at
		if way.length() < HISSES:
			beast.looks = atan2(way.x, way.y)
			# Not all of them at the same time.
			if (tick + absi(id.hash())) % 3 > 0:
				beast.doing = "hiss"
			return


## The name of the dog closest to the mouse, or of none. Returns whether there's one.
func show_names(mouse: Vector2, camera: Camera3D) -> bool:
	var best := ""
	var nearest := get_viewport().get_visible_rect().size.y * Names.NEAR_MOUSE
	for id in beasts:
		if beasts[id].kind == DOG and beasts[id].visible and mouse.is_finite():
			var far := Names.distance(mouse, beasts[id].feet() + Vector3.UP * 0.3, camera)
			if far < nearest:
				nearest = far
				best = id
	for id in beasts:
		(beasts[id].get_child(-1) as Label3D).visible = id == best
	return not best.is_empty()
