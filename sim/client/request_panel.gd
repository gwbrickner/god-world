extends VBoxContainer
## The request board (decision 0036): what villagers ask for, each with the answers it
## can get. What it shows comes from the sim, so an answer shows on every client.

## `reply` is "yes", "no" or "build_it".
signal answered(request: Dictionary, reply: String)

const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 360.0

## Where a new issue goes. The same as in panel/requests.mjs.
const REPO_URL := "https://github.com/gwbrickner/god-world"
const ISSUE_LABEL := "villager-request"

const CAPTIONS := {"yes": "Yes", "build_it": "Build it", "no": "No"}

## The buttons, by request id and then by reply.
var buttons: Dictionary[String, Dictionary] = {}

var _labels: Dictionary[String, Label] = {}
var _requests: Dictionary[String, Dictionary] = {}  # by id, as last shown


func _init() -> void:
	custom_minimum_size.x = WIDTH


func show_requests(model: ViewModel) -> void:
	_requests.clear()
	for request: Dictionary in model.requests:
		_requests[request["id"]] = request
	if _requests.keys() != _labels.keys():
		_rebuild(_requests.keys())
	for id in _requests:
		var is_answered: bool = id in model.answered_requests and _requests[id]["status"] == "open"
		_labels[id].text = _text_for(_requests[id], is_answered)
		var replies := [] if is_answered else replies_for(_requests[id])
		for reply: String in buttons[id]:
			buttons[id][reply].visible = reply in replies


## What's on the panel, for tests.
func text() -> String:
	return "\n".join(_labels.values().map(func(label: Label) -> String: return label.text))


## The answers a request can still get. The game has to have it for a yes, and "build it"
## is for what it doesn't have.
static func replies_for(request: Dictionary) -> Array:
	if request["status"] != "open":
		return []
	if request["can_grant"]:
		return ["yes", "no"]
	return ["build_it", "no"] if request["kind"] == "idea" else ["no"]


## GitHub's new-issue page for an idea, filled in. Nothing is sent before it's submitted there.
static func issue_url(request: Dictionary) -> String:
	var title := "Villager request: %s" % request["title"]
	var fields := [title.uri_encode(), request["issue_text"].uri_encode(), ISSUE_LABEL]
	return "%s/issues/new?title=%s&body=%s&labels=%s" % ([REPO_URL] + fields)


func _text_for(request: Dictionary, is_answered: bool) -> String:
	var title: String = request["title"]
	if "near_label" in request:
		title += ", near %s" % request["near_label"]
	var names: Array = request["askers"].map(
		func(asker: Dictionary) -> String: return asker["name"]
	)
	var lines := [title, '"%s"' % request["reason"], "Asked by %s" % names[0]]
	if names.size() > 1:
		lines[-1] += ", backed by %s" % ", ".join(names.slice(1))
	if "detail" in request:
		lines.append(request["detail"])
	if is_answered:
		lines.append("Telling the village…")
	elif request["status"] == "being_made":
		lines.append("Being made")
	return "\n".join(lines)


func _rebuild(ids: Array) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_labels.clear()
	buttons.clear()
	for id: String in ids:
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_labels[id] = label
		buttons[id] = {}
		var row := HBoxContainer.new()
		for reply: String in CAPTIONS:
			buttons[id][reply] = _button(id, reply)
			row.add_child(buttons[id][reply])
		var rows := VBoxContainer.new()
		rows.add_child(label)
		rows.add_child(row)
		var panel := PanelContainer.new()
		panel.add_child(rows)
		add_child(panel)


func _button(id: String, reply: String) -> Button:
	var button := Button.new()
	button.text = CAPTIONS[reply]
	button.focus_mode = Control.FOCUS_NONE  # so Enter can't answer by accident
	button.pressed.connect(func() -> void: answered.emit(_requests[id], reply))
	return button
