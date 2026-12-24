extends VBoxContainer
## The request board (decision 0036): what villagers ask for, each on a note with a picture of
## who asked, in their words, and with the answers it can get. What it shows comes from the sim,
## so an answer shows on every client.

## `reply` is "yes", "no" or "build_it".
signal answered(request: Dictionary, reply: String)

const Cozy := preload("res://client/cozy.gd")
const Frames := preload("res://client/look/frames.gd")
const Names := preload("res://client/names.gd")
const Portraits := preload("res://client/portraits.gd")
const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 330.0
const FACE := 76.0
const PIN := 20.0

## Where a new issue goes. The same as in panel/requests.mjs.
const REPO_URL := "https://github.com/gwbrickner/god-world"
const ISSUE_LABEL := "villager-request"

const CAPTIONS := {"yes": "Yes", "build_it": "Build it", "no": "No"}

## The buttons, by request id and then by reply.
var buttons: Dictionary[String, Dictionary] = {}

## Takes the pictures. Without one, notes have none.
var portraits: Portraits

var _pin := Frames.part("pin")  # kept, because what's drawn doesn't keep it

var _labels: Dictionary[String, Label] = {}  # what each asks for and why
var _titles: Dictionary[String, Label] = {}
var _more: Dictionary[String, Label] = {}  # who's behind it, and what it takes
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
		var request := _requests[id]
		_titles[id].text = _title_of(request)
		_labels[id].text = "“%s”" % request["reason"]
		_more[id].text = _rest_of(request, is_answered)
		var replies := [] if is_answered else replies_for(_requests[id])
		for reply: String in buttons[id]:
			buttons[id][reply].visible = reply in replies


## What's on the panel, for tests.
func text() -> String:
	var lines := PackedStringArray()
	for id in _labels:
		lines.append_array([_titles[id].text, _labels[id].text, _more[id].text])
	return "\n".join(lines)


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


static func _title_of(request: Dictionary) -> String:
	var title := Names.capital(request["title"])
	if "near_label" in request:
		return "%s, near %s" % [title, request["near_label"]]
	return title


static func _rest_of(request: Dictionary, is_answered: bool) -> String:
	var names: Array = request["askers"].map(
		func(asker: Dictionary) -> String: return asker["name"]
	)
	var lines := ["Asked by %s" % names[0]]
	if names.size() > 1:
		lines[0] += ", backed by %s" % ", ".join(names.slice(1))
	if "detail" in request:
		lines.append(request["detail"])
	if "builds_on" in request:
		lines.append("Grows out of: %s" % request["builds_on"])
	if is_answered:
		lines.append("Telling the village…")
	elif request["status"] == "being_made":
		lines.append("Being made")
	return "\n".join(lines)


func _rebuild(ids: Array) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for labels: Dictionary in [_labels, _titles, _more, buttons]:
		labels.clear()
	for id: String in ids:
		add_child(_note(id))


## One request on a sheet that's pinned up.
func _note(id: String) -> Control:
	_titles[id] = _label(Cozy.TITLE)
	_labels[id] = _label("")
	_more[id] = _label(Cozy.SMALL)
	var top := HBoxContainer.new()
	if portraits != null:
		top.add_child(portraits.face(_requests[id]["askers"][0]["villager_id"], FACE))
	_titles[id].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_titles[id])
	var answers := HBoxContainer.new()
	buttons[id] = {}
	for reply: String in CAPTIONS:
		buttons[id][reply] = _button(id, reply)
		answers.add_child(buttons[id][reply])
	var rows := VBoxContainer.new()
	for row: Control in [top, _labels[id], _more[id], answers]:
		rows.add_child(row)
	var note := PanelContainer.new()
	note.theme_type_variation = Cozy.NOTE
	note.add_child(rows)
	note.draw.connect(_draw_pin.bind(note))
	return note


func _draw_pin(note: Control) -> void:
	var at := Vector2((note.size.x - PIN) / 2.0, -PIN / 3.0)
	note.draw_texture_rect(_pin, Rect2(at, Vector2.ONE * PIN), false)


static func _label(kind: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = kind
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(id: String, reply: String) -> Button:
	var button := Button.new()
	button.text = CAPTIONS[reply]
	button.theme_type_variation = Cozy.NO if reply == "no" else Cozy.YES
	Cozy.give_icon(button, "answers", "no_light" if reply == "no" else "yes_light")
	button.focus_mode = Control.FOCUS_NONE  # so Enter can't answer by accident
	button.pressed.connect(func() -> void: answered.emit(_requests[id], reply))
	return button
