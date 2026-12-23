extends PanelContainer
## A small wooden sign at the top edge when something has just been begun or finished, somebody was
## born, married or came to stay, or asks for something (#646). One at a time, gone after some
## seconds, and a click flies there. In fast speed there's none.

## `entry` has the text, and where it is as in `happenings`, or the `asker` of a request.
signal clicked(entry: Dictionary)

const Cozy := preload("res://client/cozy.gd")
const ViewModel := preload("res://client/view_model.gd")

## The kinds of happenings that get one. The others are in the chronicle.
const TOLD: Array[String] = [
	"started", "built", "first", "made", "birth", "wedding", "arrival", "first_home"
]
const SECONDS := 7.0
const FADES := 0.4
## So many wait for their turn. When there are more, the oldest of them are left out.
const MOST := 3
## As a share of the window, and in pixels at least and at most.
const SHARE := 0.27
const LEAST_WIDTH := 240.0
const MOST_WIDTH := 460.0

var _text := Label.new()
var _waiting: Array[Dictionary] = []
var _shown := {}
var _left := 0.0
var _heard := 0  # so many happenings of the model
var _asked := {}  # ids of the requests that he can know of
var _visit := -1


func _init() -> void:
	theme_type_variation = Cozy.SIGN
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	visible = false
	_text.theme_type_variation = Cozy.ON_WOOD
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.max_lines_visible = 2
	_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_text)


## Once a frame. While `may_show` is false the next one waits, and time stands still for this one.
func show_news(model: ViewModel, delta: float, may_show: bool) -> void:
	_listen(model)
	if model.is_fast():
		_waiting.clear()
		_left = minf(_left, FADES)
	if may_show or model.is_fast():
		_left -= delta
	if _left <= 0.0 and may_show:
		_shown = {} if _waiting.is_empty() else _waiting.pop_front()
		if not _shown.is_empty():
			_put_up()
	visible = may_show and not _shown.is_empty()
	modulate.a = clampf(minf(_left, SECONDS - _left) / FADES, 0.0, 1.0)


func _put_up() -> void:
	_left = SECONDS
	_text.text = _shown["text"]
	var can_go := "x" in _shown or "asker" in _shown
	tooltip_text = "%s\nClick to go there" % _text.text if can_go else _text.text
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if can_go else CURSOR_ARROW
	var width := MOST_WIDTH
	if is_inside_tree():
		width = clampf(get_viewport_rect().size.x * SHARE, LEAST_WIDTH, MOST_WIDTH)
	var font := _text.get_theme_font("font")
	var letters := _text.get_theme_font_size("font_size")
	var needed := font.get_string_size(_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	_text.custom_minimum_size.x = minf(ceilf(needed) + 2.0, width)  # no wider than what it says


## What's new since the last frame. All that was there when the app connected is old.
func _listen(model: ViewModel) -> void:
	var is_first := _visit != model.visit
	if is_first and model.tick < 0:
		return  # nothing has come yet
	if is_first:
		_visit = model.visit
		_heard = 0
		_asked.clear()
		_waiting.clear()
		_shown = {}
	for entry: Dictionary in model.happenings.slice(_heard):
		if entry["kind"] in TOLD:
			_waiting.append(entry)
	_heard = model.happenings.size()
	for request: Dictionary in model.requests:
		if request["id"] in _asked:
			continue
		_asked[request["id"]] = true
		if not is_first and request["status"] == "open":
			_waiting.append(_sign_for(request))
	while _waiting.size() > MOST:
		_waiting.pop_front()


static func _sign_for(request: Dictionary) -> Dictionary:
	var askers: Array = request.get("askers", [])
	if askers.is_empty():
		return {"kind": "request", "text": "A new request: %s" % request["title"]}
	return {
		"kind": "request",
		"text": "%s asks you: %s" % [askers[0]["name"], request["title"]],
		"asker": askers[0]["villager_id"],
	}


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null:
		return
	accept_event()  # the wheel over it doesn't zoom either
	if button.pressed and button.button_index == MOUSE_BUTTON_LEFT and not _shown.is_empty():
		clicked.emit(_shown)
		_left = minf(_left, FADES)


## What's on it, for tests.
func text() -> String:
	return _shown.get("text", "") if visible else ""
