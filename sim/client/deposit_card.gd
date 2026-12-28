extends PanelContainer
## The card of a big deposit (#727): what's there, how much of it, and the button to have something
## built on it. The sim says whether they will, and its words are shown as they are.

## He wants a building there. The client sends it, and tells the card with wait_for().
signal build_chosen(building: String, place: String)

const Cozy := preload("res://client/cozy.gd")
const Deposits := preload("res://client/deposits.gd")
const Names := preload("res://client/names.gd")
const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 300.0
const MARGIN := 14.0
const WAITING := "They're thinking about it…"
const NO_CONNECTION := "There's no connection."
## How much is left, from this share on.
const LEFT := [
	[0.6, "There's plenty of %s here."],
	[0.2, "There's still some %s here."],
	[0.001, "There's only a little %s left."],
	[0.0, "There's no %s left."],
]

var close := Button.new()
## Building id -> its button.
var buttons := {}
var deposit := ""

var _deposits: Deposits
var _title := Label.new()
var _left := Label.new()
var _state := Label.new()
var _offers := VBoxContainer.new()
var _answer := Label.new()
var _asked := ""  # the message id that waits for an answer
var _shown := []


func _init(deposits: Deposits) -> void:
	_deposits = deposits
	visible = false
	custom_minimum_size.x = WIDTH
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_right = -MARGIN
	offset_left = -MARGIN - WIDTH
	offset_top = MARGIN
	_title.theme_type_variation = Cozy.TITLE
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(put_away)
	var rows := VBoxContainer.new()
	for label: Label in [_title, _left, _state, _answer]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for row: Control in [_title, _left, _state, _offers, _answer, close]:
		rows.add_child(row)
	add_child(rows)


## With a click on a place. Returns whether it's a deposit, or a building on one.
func open(place: String, model: ViewModel) -> bool:
	var meant := _deposits.under(place, model)
	if meant.is_empty():
		put_away()
		return false
	if meant != deposit:
		_answer.text = ""
		_asked = ""
	deposit = meant
	_shown = []
	refresh(model)
	return visible


func put_away() -> void:
	visible = false
	deposit = ""
	_answer.text = ""
	_asked = ""


## With each frame. Only what's different is written again.
func refresh(model: ViewModel) -> void:
	if deposit.is_empty():
		return
	var entry := {}
	for place: Dictionary in model.places:
		if place["id"] == deposit:
			entry = place
	if entry.is_empty():
		put_away()
		return
	visible = true
	var there := _deposits.on_it(deposit, model)
	var now := [
		deposit, model.resources.get(deposit), there.get("id", ""), "stage" in there, _asked
	]
	if now == _shown:
		return
	_shown = now
	_title.text = Names.capital(entry["label"])
	_left.text = _how_much(model.resources.get(deposit))
	_left.visible = not _left.text.is_empty()
	_state.visible = not there.is_empty()
	if not there.is_empty():
		var words := "The %s is being built." if "stage" in there else "The %s stands here."
		_state.text = words % _deposits.buildings[there["building"]]["label"]
	_offer([] if not there.is_empty() else _deposits.fitting(deposit))


## In words, because he doesn't like bare numbers. "" when the sim doesn't say.
func _how_much(count: Variant) -> String:
	var resource: Dictionary = _deposits.places[deposit].get("resource", {})
	if count == null or resource.get("amount", 0) <= 0:
		return ""
	for step: Array in LEFT:
		if float(count) / resource["amount"] >= step[0]:
			return step[1] % String(resource["item"]).replace("_", " ")
	return ""


func _offer(those: Array) -> void:
	for row in _offers.get_children():
		_offers.remove_child(row)
		row.queue_free()
	buttons.clear()
	for building: Dictionary in those:
		var button := Button.new()
		button.text = "Build a %s here" % building["label"]
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = not _asked.is_empty()
		button.pressed.connect(func() -> void: build_chosen.emit(building["id"], deposit))
		buttons[building["id"]] = button
		var about := Label.new()
		about.theme_type_variation = Cozy.SMALL
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.text = _what_it_takes(building)
		_offers.add_child(button)
		_offers.add_child(about)


## "Takes 40 wood and 20 stone. They need to know masonry."
func _what_it_takes(building: Dictionary) -> String:
	var goods: Array = building.get("cost", {}).keys().map(
		func(item: String) -> String:
			return "%d %s" % [building["cost"][item], item.replace("_", " ")]
	)
	var text := "Takes %s." % " and ".join(goods) if not goods.is_empty() else ""
	var known: Array = building.get("requires_tech", []).map(
		func(skill: String) -> String: return String(_deposits.skills.get(skill, skill)).to_lower()
	)
	if not known.is_empty():
		text += " They need to know %s." % " and ".join(known)
	return text.strip_edges()


## The wish is on its way, or "" when it couldn't be sent.
func wait_for(message_id: String, model: ViewModel) -> void:
	_asked = message_id
	_answer.text = NO_CONNECTION if message_id.is_empty() else WAITING
	refresh(model)


## `build_result`. Returns whether it was for this card.
func hear(body: Dictionary, model: ViewModel) -> bool:
	if _asked.is_empty() or body["re"] != _asked:
		return false
	_asked = ""
	_answer.text = body["text"]
	refresh(model)
	return true


## Everything that's to be read on it, for tests.
func text() -> String:
	var found := [_title.text, _left.text if _left.visible else ""]
	found.append(_state.text if _state.visible else "")
	for row in _offers.get_children():
		found.append(row.get("text"))
	found.append(_answer.text)
	return "\n".join(found.filter(func(line: String) -> bool: return not line.is_empty()))
