extends Node
## Checks the whole client against a real server, with no window or person
## needed: it connects, inspects a villager and their mind, gives a command and
## cancels its plan, and compares the island and the village panel with what the server
## sent, first with models and then with boxes. CI runs the exported client this way.

## Emitted once, with what went wrong, or "" if everything worked.
signal finished(problem: String)

const Client := preload("res://client/client.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Person := preload("res://client/person.gd")
const Names := preload("res://client/names.gd")
const SiteWords := preload("res://client/site_words.gd")
const ViewModel := preload("res://client/view_model.gd")

const GIVE_UP_SECONDS := 30.0
const SNAPSHOTS_NEEDED := 2

## Meters a shape may be off, for rounding.
const TOLERANCE := 0.01

## How far from the sim's way people go for their work, at the most: around a field to its gate.
const STRAYS_MOST := 12.0

## The smallest window the inspector has to fit, and how many frames it gets to
## lay out its text.
const SMALL_WINDOW := Vector2i(1280, 720)
const LAYOUT_FRAMES := 5

## Of its own, and new each time: the app's real ones are somebody's.
const SETTINGS := "user://self_test.cfg"

var client: Client

var _seconds := 0.0
var _is_command_given := false
var _is_command_over := false
var _received := {}  # message type -> how many
var _places: Array = []
var _spots: Array[Dictionary] = []  # villager id -> position, per snapshot
var _village := {}  # the newest snapshot
var _graves: Array = []
var _entries: Array = []  # of the history and the news


func _init(address: String) -> void:
	DirAccess.remove_absolute(SETTINGS)
	client = Client.new(address, SETTINGS)
	client.connection.received.connect(_on_received)
	add_child(client)


func _process(delta: float) -> void:
	_seconds += delta
	if client.connection.address.is_empty():
		_finish("that isn't a server address")
	elif not client.connection.close_reason.is_empty():
		_finish("the server closed the connection: %s" % client.connection.close_reason)
	elif _has_everything():
		_try_a_command()
		if _is_command_over:
			set_process(false)
			var problems := [
				scene_problem(),
				village_problem(),
				mind_problem(),
				lives_problem(),
				models_problem(),
				await boxes_problem(),
				await fit_problem()
			]
			_finish("; ".join(problems.filter(func(p: String) -> bool: return not p.is_empty())))
	elif _seconds > GIVE_UP_SECONDS:
		_finish("gave up after %d s; got %s" % [GIVE_UP_SECONDS, _received])


## Compares what's drawn with the messages. Returns the first difference, or "".
func scene_problem() -> String:
	var shapes := client.view.place_shapes
	if _places.is_empty() or shapes.size() != _places.size():
		return "%d places drawn, %d sent" % [shapes.size(), _places.size()]
	for place: Dictionary in _places:
		var at := Vector2(place["x"], place["z"])
		if place["id"] not in shapes or _ground(shapes[place["id"]]).distance_to(at) > TOLERANCE:
			return "place %s isn't drawn at %s" % [place["id"], at]
	var bodies := client.view.bodies
	var newest := _spots[-1]
	if newest.is_empty() or bodies.size() != newest.size():
		return "%d villagers drawn, %d sent" % [bodies.size(), newest.size()]
	return people_problem()


## Whether everybody is drawn on the way that the snapshots gave them. They may be behind on it,
## and whoever works at something takes steps of their own to it, but not far.
func people_problem() -> String:
	for id: String in _spots[-1]:
		if id not in client.view.bodies:
			return "villager %s isn't drawn" % id
		var villager := client.model.villagers[id]
		var body := client.view.bodies[id]
		if not body.visible and not villager.is_inside:
			return "villager %s should be drawn" % id
		var drawn := _ground(body)
		var nearest := INF
		for i in _spots.size():
			var before: Vector2 = _spots[maxi(i - 1, 0)].get(id, _spots[-1][id])
			var on_way := Geometry2D.get_closest_point_to_segment(
				drawn, before, _spots[i].get(id, _spots[-1][id])
			)
			nearest = minf(nearest, drawn.distance_to(on_way))
		if nearest > (STRAYS_MOST if villager.strays else TOLERANCE):
			return "villager %s is drawn at %s, not on the way to %s" % [id, drawn, _spots[-1][id]]
	return ""


## Whether every model shows what the newest snapshot says about its place. Says how many places
## have one, because in a checkout that was never imported none has.
func models_problem() -> String:
	var with_model := 0
	for id: String in client.view.place_shapes:
		with_model += int(not client.view.place_shapes[id] is MeshInstance3D)
		var model := client.view.place_shapes[id] as PlacedModel
		if model == null:
			continue
		var home: Dictionary = client.model.homes.get(id, {})
		if model.has_smoke() != (home.get("hearth", false) and model.has_spot("smoke")):
			return "the smoke over %s is wrong" % id
		if model.has_lamplight() != (home.get("lamp", false) and model.has_spot("light")):
			return "the light in %s is wrong" % id
	var kit := client.view.bodies.values().filter(func(one: Node3D) -> bool: return one is Person)
	print("self-test: %d of %d villagers are people" % [kit.size(), client.view.bodies.size()])
	print("self-test: %d of %d places have a model" % [with_model, client.view.place_shapes.size()])
	return ""


## The island again, without any models.
func boxes_problem() -> String:
	client.view.use_models(ModelLibrary.new(""))
	await get_tree().process_frame
	for shape in client.view.place_shapes.values():
		if not shape is MeshInstance3D:
			return "there's still a model on the island"
	if client.view.bodies.values().any(func(one: Node3D) -> bool: return one is Person):
		return "there's still a person who isn't a capsule"
	for problem: String in [scene_problem(), village_problem()]:
		if not problem.is_empty():
			return "without models: %s" % problem
	return ""


## Whether the panels have all the goods, sites, spots and requests of the newest snapshot,
## and the sites are drawn.
func village_problem() -> String:
	var expected := []
	for counts: Dictionary in _village.get("stores", {}).values():
		for item: String in counts:
			expected.append("%d %s" % [counts[item], item.replace("_", " ")])
	for count: float in _village.get("resources", {}).values():
		expected.append(" %d" % count)
	for project: Dictionary in _village.get("projects", []):
		expected.append("%s: %s" % [project["label"], SiteWords.of(project, true)])
		if project["id"] not in client.view.project_shapes:
			return "%s isn't drawn" % project["id"]
	var shown := client.village_column.village.text()
	for text: String in expected:
		if text.to_lower() not in shown.to_lower():
			return "the village panel doesn't show: %s" % text
	for request: Dictionary in _village.get("requests", []):
		var title := Names.capital(request["title"])
		for text: String in [request["askers"][0]["name"], request["reason"], title]:
			if text not in client.village_column.requests.text():
				return "the requests don't show: %s" % text
	return ""


## Whether the inspector shows the mind it was sent, or says that it can't.
func mind_problem() -> String:
	var details := client.model.details
	var shown := client.inspector.text()
	var expected := []
	for field: String in ["thought", "reflection"]:
		if field in details:
			expected.append(details[field])
	for memory: Dictionary in details.get("memories", []):
		expected.append(memory["text"])
	for text: String in expected:
		if text not in shown:
			return "the inspector doesn't show: %s" % text
	return ""


## Whether the card has the family of the selected villager, the graves stand where they should,
## and the chronicle has every entry that was sent.
func lives_problem() -> String:
	var model := client.model
	var person: Dictionary = model.people.get(model.selected, {})
	var expected: Array = person.get("parents", []).duplicate()
	if person.get("partner") != null:
		expected.append(person["partner"]["villager_id"])
	client.inspector.show_villager(model)
	for id: String in expected:
		if client.People.name_of(id, model) not in client.inspector.text():
			return "the inspector doesn't show their relative %s" % id
	if client.view.grave_shapes.size() != _graves.size():
		return "%d graves drawn, %d sent" % [client.view.grave_shapes.size(), _graves.size()]
	for grave: Dictionary in _graves:
		var at := Vector2(grave["x"], grave["z"])
		if _ground(client.view.grave_shapes[grave["id"]]).distance_to(at) > TOLERANCE:
			return "the grave of %s isn't drawn at %s" % [grave["id"], at]
	client.chronicle.show()
	client.chronicle.show_chronicle(model)
	for entry: Dictionary in _entries:
		var shown := client.chronicle.text("News") + client.chronicle.text("History")
		if entry["text"] not in shown:
			return "the chronicle doesn't show: %s" % entry["text"]
	client.chronicle.hide()
	return ""


## Whether the inspector fits a small window with the longest texts there can be.
func fit_problem() -> String:
	var window := SubViewport.new()
	window.size = SMALL_WINDOW
	add_child(window)
	var inspector := Client.Inspector.new()
	inspector.theme = Client.Cozy.theme()
	window.add_child(inspector)
	var model := longest_model()
	for i in LAYOUT_FRAMES:
		inspector.show_villager(model)
		await get_tree().process_frame
	var panel := inspector.get_global_rect()
	window.queue_free()
	if not Rect2(Vector2.ZERO, SMALL_WINDOW).encloses(panel):
		return "the inspector is at %s, outside a %s window" % [panel, SMALL_WINDOW]
	if panel.size.y > SMALL_WINDOW.y * Client.Inspector.MAX_HEIGHT + 1.0:
		return "the inspector is %d high" % panel.size.y
	if absf(panel.size.x - Client.Inspector.WIDTH) > 1.0:
		return "long texts made the inspector %d wide" % panel.size.x
	return ""


## A villager with every text at the contract's limit.
static func longest_model() -> ViewModel:
	var words := "remembers the long winter ".repeat(30)
	var model := ViewModel.new()
	var relationships := []
	for i in 13:
		var id := "v%d" % i
		model.villagers[id] = ViewModel.Villager.new()
		model.villagers[id].name = "Bartholomew Longfellow %d" % i
		if i > 0:
			relationships.append({"villager_id": id, "score": 0.5 if i % 2 == 0 else -0.5})
	for need: String in ["hunger", "purpose", "rest", "safety", "social", "warmth"]:
		model.villagers["v0"].needs[need] = 50.0
	model.villagers["v0"].activity = "waiting at the food store (ordered)"
	model.selected = "v0"
	var memories := range(5).map(
		# One without spaces, which can't wrap between words.
		func(i: int) -> Dictionary:
			return {"tick": i, "text": "x".repeat(160) if i == 0 else words.left(160)}
	)
	for i in 13:
		var parents := [] if i in [0, 1] else ["v0", "v1"]
		var partner: Variant = {"villager_id": "v1", "stage": "married"} if i == 0 else null
		model.people["v%d" % i] = {
			"id": "v%d" % i,
			"name": "Bartholomew Longfellow %d" % i,
			"family": "longfellow",
			"age": 60 - i,
			"parents": parents,
			"partner": partner,
		}
	model.details = {
		"id": "v0",
		"age": 60,
		"health": "injured",
		"job": "stone cutter",
		"trade": "stone cutter",
		"practice": 0.55,
		"reputation": "the grasping, hard-working, quarrelsome Longfellows",
		"habits": [words.left(80), words.left(80)],
		"trust": 0.5,
		"fear": 0.2,
		"thought": words.left(160),
		"memories": memories,
		"reflection": words.left(600),
		"relationships": relationships,
	}
	return model


## Without a brain the command fails, which is fine: the box has to show it.
func _try_a_command() -> void:
	var box := client.command_box
	if not _is_command_given:
		_is_command_given = true
		box.submit("go home")
	elif box.confirm.visible:
		box.cancel.pressed.emit()
	elif box.close.visible:
		_is_command_over = not box.text().is_empty()


func _on_received(type: String, body: Dictionary, _tick: int) -> void:
	_received[type] = _received.get(type, 0) + 1
	if type == "command_status" and body["status"] == "cancelled":
		_is_command_over = true
	if type == "graves":
		_graves = body["graves"]
	if type in ["history", "news"]:
		_entries.append_array(body["entries"])
	if type == "world_static":
		_places = body["places"]
	elif type == "snapshot":
		_village = body
		var spots := {}
		for villager: Dictionary in body["villagers"]:
			spots[villager["id"]] = Vector2(villager["x"], villager["z"])
		_spots.append(spots)
		if client.model.selected.is_empty() and not spots.is_empty():
			client.select(spots.keys()[0])


func _has_everything() -> bool:
	return (
		"welcome" in _received
		and "world_static" in _received
		and _spots.size() >= SNAPSHOTS_NEEDED
		and not client.model.details.is_empty()
	)


func _finish(problem: String) -> void:
	set_process(false)
	finished.emit(problem)


func _ground(shape: Node3D) -> Vector2:
	return Vector2(shape.position.x, shape.position.z)
