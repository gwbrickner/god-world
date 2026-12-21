extends Node
## Checks the whole client against a real server, with no window or person
## needed: it connects, inspects a villager and their mind, gives a command and
## cancels its plan, and compares the island and the village panel with what the server
## sent. CI runs the exported client this way.

## Emitted once, with what went wrong, or "" if everything worked.
signal finished(problem: String)

const Client := preload("res://client/client.gd")

const GIVE_UP_SECONDS := 30.0
const SNAPSHOTS_NEEDED := 2

## Meters a shape may be off, for rounding.
const TOLERANCE := 0.01

var client: Client

var _seconds := 0.0
var _is_command_given := false
var _is_command_over := false
var _received := {}  # message type -> how many
var _places: Array = []
var _spots: Array[Dictionary] = []  # villager id -> position, per snapshot
var _village := {}  # the newest snapshot


func _init(address: String) -> void:
	client = Client.new(address)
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
			var problems := [scene_problem(), village_problem(), mind_problem()]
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
	for id: String in newest:
		# They're drawn somewhere on the way between the last two snapshots.
		var before: Vector2 = _spots[-2].get(id, newest[id])
		if id not in bodies:
			return "villager %s isn't drawn" % id
		var drawn := _ground(bodies[id])
		var nearest := Geometry2D.get_closest_point_to_segment(drawn, before, newest[id])
		if drawn.distance_to(nearest) > TOLERANCE:
			return "villager %s is drawn at %s, not on the way to %s" % [id, drawn, newest[id]]
	return ""


## Whether the panels have all the goods, sites, spots and proposals of the newest snapshot,
## and the sites are drawn.
func village_problem() -> String:
	var expected := []
	for counts: Dictionary in _village.get("stores", {}).values():
		for item: String in counts:
			expected.append("%d %s" % [counts[item], item.replace("_", " ")])
	for count: float in _village.get("resources", {}).values():
		expected.append(" %d" % count)
	for project: Dictionary in _village.get("projects", []):
		expected.append("%s: %s" % [project["label"], project["stage_label"]])
		if project["id"] not in client.view.project_shapes:
			return "%s isn't drawn" % project["id"]
	var shown := client.village_column.village.text()
	for text: String in expected:
		if text.to_lower() not in shown.to_lower():
			return "the village panel doesn't show: %s" % text
	for proposal: Dictionary in _village.get("proposals", []):
		for text: String in [proposal["name"], proposal["reason"], proposal["detail"]]:
			if text not in client.village_column.proposals.text():
				return "the proposals don't show: %s" % text
	return ""


## Whether the inspector shows the mind it was sent, or says that it can't.
func mind_problem() -> String:
	var details := client.model.details
	var shown := client.inspector.text()
	var expected := [] if "memories" in details else [client.Inspector.NO_MIND]
	for field: String in ["thought", "reflection"]:
		if field in details:
			expected.append(details[field])
	for memory: Dictionary in details.get("memories", []):
		expected.append(memory["text"])
	for text: String in expected:
		if text not in shown:
			return "the inspector doesn't show: %s" % text
	return ""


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
