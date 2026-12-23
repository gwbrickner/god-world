extends Control
## What the god can do (#509): a small button, the powers as cards, and a sheet for the one in
## hand, with what it still needs. It knows no power by name: all of them come from the sim's
## world_static, and with an older sim there's no button.

## He has everything together. `wish` is the body of a use_power message.
signal used(wish: Dictionary)

const Cozy := preload("res://client/cozy.gd")
const Frames := preload("res://client/look/frames.gd")
const Names := preload("res://client/names.gd")
const PowerOrder := preload("res://client/power_order.gd")
const ViewModel := preload("res://client/view_model.gd")

const SPOT := "spot"
const VILLAGER := "villager"
const PLACE := "place"
const NOTHING := "nothing"
const TEXT := "text"
const HOUR := "hour"

const CARD := Vector2(236.0, 118.0)
const COLUMNS := 4
const GAP := 8
const OUTLINE := 6  # around the headings, so that the planks don't go through them
const UNDER_MOUSE := Color(1.0, 0.88, 0.62)
const PRESSED := Color(0.92, 0.78, 0.52)
const CARDS_HEIGHT := 400.0
const SHEET_WIDTH := 470.0
const NAMES_HEIGHT := 96.0
const EDGE := 12.0
const ICON := 34.0
## As in the use_power schema.
const MOST := 1000
const LONGEST := 120  # as in powers.gd
## How long the answer to a power without a place stays, in seconds.
const ANSWER_SECONDS := 8.0

## What a power for a place can be `on`, and what's said when there's none.
const FIELD := "field"
const SITE := "site"
const NONE_THERE := {
	FIELD: "There's no field right now.", SITE: "Nothing is being built right now."
}

## The same for a power that's only for one kind of place.
const POINT_ON := {FIELD: "Click a field.", SITE: "Click a building site."}

const POINT := {
	SPOT: "Click a spot on the island.",
	VILLAGER: "Click somebody, or pick a name.",
	PLACE: "Click a building, a field or a building site.",
	NOTHING: "",
}
## The last step of the punishment ladder is only for somebody who had all the others.
const LAST_STEP := 5
const NOT_YET := "The other steps come first, and nobody had all of them."

## Kinds of icons that a word of a power's id can stand for.
const ICON_KINDS: Array[String] = ["items", "weather", "seasons", "jobs"]

var button := Button.new()
var cards := PanelContainer.new()
var sheet := PanelContainer.new()

## The power in his hand, as in world_static, or {}.
var power := {}
var count := SpinBox.new()
var text := LineEdit.new()
var hour := OptionButton.new()
var names := HFlowContainer.new()
var go := Button.new()
var yes := Button.new()
var no := Button.new()
var away := Button.new()

var _model: ViewModel
var _sections := HFlowContainer.new()  # short groups stand side by side
var _cards: Dictionary[String, Control] = {}  # by power
var _shown_order := []
var _shown_powers := []
var _shown_names: Variant = null  # not looked for yet
var _wish := {}  # what waits for a yes
var _named := ""  # who or what it's for
var _title: Label
var _line: Label
var _hint: Label
var _icon: TextureRect
var _count_row := HBoxContainer.new()
var _hour_row := HBoxContainer.new()
var _names_box := ScrollContainer.new()
var _answer := Label.new()
var _answer_left := 0.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.text = "Powers"
	button.icon = Frames.part("seal")
	button.add_theme_constant_override("icon_max_width", 26)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_button_pressed)
	add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	button.offset_left = -EDGE
	button.offset_top = -EDGE
	button.offset_right = -EDGE
	button.offset_bottom = -EDGE
	_build_cards()
	_build_sheet()
	for window: Control in [cards, sheet, _answer]:
		add_child(window)
		window.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		window.grow_horizontal = Control.GROW_DIRECTION_BOTH
		window.grow_vertical = Control.GROW_DIRECTION_BEGIN
		window.offset_top = -EDGE
		window.offset_bottom = -EDGE
	_answer.visible = false
	_answer.theme_type_variation = Cozy.ANSWER


func _process(delta: float) -> void:
	_answer_left -= delta
	_answer.visible = _answer_left > 0.0 and not sheet.visible and not cards.visible


## Once a frame, with what the sim has right now.
func show_powers(model: ViewModel) -> void:
	_model = model
	button.visible = not model.powers.is_empty() and power.is_empty()
	if cards.visible:  # as high as the cards, until there are too many
		var scroll: ScrollContainer = _sections.get_parent()
		scroll.custom_minimum_size.y = minf(_sections.get_combined_minimum_size().y, CARDS_HEIGHT)
	if _shown_powers != model.powers:
		_shown_powers = model.powers.duplicate(true)
		put_away()
		_fill_cards()
	if power.get("needs", "") in [VILLAGER, PLACE]:
		_show_names(model)


func is_holding() -> bool:
	return not power.is_empty()


## Whether something of it is open that Escape can close.
func is_open() -> bool:
	return is_holding() or cards.visible


## Takes a power in his hand.
func pick(chosen: Dictionary) -> void:
	power = chosen
	_wish = {}
	cards.hide()
	_answer_left = 0.0
	_title.text = power["label"]
	_line.text = power["line"]
	_icon.texture = icon_of(power["id"])
	count.value = power.get("count", 1)
	text.clear()
	hour.select(0)
	_shown_names = null
	for old in names.get_children():
		names.remove_child(old)
		old.queue_free()
	_show_sheet()
	sheet.show()


## Nothing in his hand, and everything closed.
func put_away() -> void:
	power = {}
	_wish = {}
	cards.hide()
	sheet.hide()


## He has pointed: `where` is {at} or {target}, or {} for a power that needs neither. The power
## is used now, unless something is missing or it's a dangerous one.
func point(where: Dictionary) -> void:
	if not is_holding() or not _wish.is_empty():
		return
	var asks: Array = power.get("asks", [])
	var words := text.text.strip_edges()
	if TEXT in asks and words.is_empty():
		_hint.text = "First write what it's about."
		text.grab_focus()
		return
	var wish := {"power": power["id"]}.merged(where)
	if "count" in power:
		if count.get_line_edit().has_focus():
			count.apply()  # what he has typed so far
		wish["count"] = int(count.value)
	if TEXT in asks:
		wish["text"] = words
	if HOUR in asks and hour.selected > 0:
		wish["hour"] = hour.selected - 1
	if power["dangerous"]:
		_wish = wish
		_named = _name_of(where.get("target", ""))
		_show_sheet()
	else:
		_use(wish)


## Says something that has no place on the island.
func say(line: String) -> void:
	_answer.text = line
	_answer_left = ANSWER_SECONDS


## What the sheet says, for tests.
func hint() -> String:
	return _hint.text


## A power's own icon once the artist has drawn it, or else what a word of its id has, or else
## the seal. "gift_tools" finds the tool.
static func icon_of(id: String) -> Texture2D:
	var looks := [["powers", id]]
	for word in id.split("_"):
		for kind in ICON_KINDS:
			looks.append([kind, word])
			looks.append([kind, word.trim_suffix("s")])
	for look: Array in looks:
		var path := "res://client/look/ui/%s/%s.svg" % look
		if ResourceLoader.exists(path):
			return Frames.icon(look[0], look[1])
	return Frames.part("seal")


func _use(wish: Dictionary) -> void:
	put_away()
	used.emit(wish)


func _show_sheet() -> void:
	var is_asking := not _wish.is_empty()
	var needs: String = power["needs"]
	var asks: Array = power.get("asks", [])
	_hint.text = str(POINT.get(needs, ""))
	if needs == PLACE:
		_hint.text = POINT_ON.get(power.get("on", ""), _hint.text)
	if is_asking:
		_hint.text = "%s%s? This can't be taken back." % [power["label"], _named]
	elif power.get("step", 0) == LAST_STEP and _shown_names is Array and _shown_names.is_empty():
		_hint.text = NOT_YET
	elif needs == PLACE and _shown_names is Array and _shown_names.is_empty():
		_hint.text = NONE_THERE.get(power.get("on", ""), "There's no place for it right now.")
	_hint.visible = not _hint.text.is_empty()
	_count_row.visible = "count" in power and not is_asking
	text.visible = TEXT in asks and not is_asking
	_hour_row.visible = HOUR in asks and not is_asking
	_names_box.visible = not names.get_children().is_empty() and not is_asking
	go.visible = needs == NOTHING and not is_asking
	yes.visible = is_asking
	no.visible = is_asking
	away.visible = not is_asking


## Names to pick from, for who or what's hard to click on, the likeliest first.
func _show_names(model: ViewModel) -> void:
	var found := (
		people_for(power, model) if power["needs"] == VILLAGER else places_for(power, model)
	)
	if found == _shown_names:
		return
	_shown_names = found
	for old in names.get_children():
		names.remove_child(old)
		old.queue_free()
	for one: Array in found:
		var chosen := _small_button(one[1])
		chosen.pressed.connect(point.bind({"target": one[2]}))
		names.add_child(chosen)
	_show_sheet()


## ": Tom Holt", so that a slip gets noticed.
func _name_of(id: String) -> String:
	if _shown_names is Array:
		for one: Array in _shown_names:
			if one[2] == id:
				return ": %s" % one[1]
	return ""


## Who a power can be for, as [order, name, id]. Whoever isn't well comes first: they're in bed at
## home, where nobody can click on them.
static func people_for(one: Dictionary, model: ViewModel) -> Array:
	var found := []
	for id in model.villagers:
		var villager := model.villagers[id]
		if one.get("step", 0) == LAST_STEP and villager.punished < LAST_STEP - 1:
			continue
		var is_well := villager.health.is_empty()
		found.append([is_well, villager.name + ("" if is_well else " (%s)" % villager.health), id])
	found.sort()
	return found


## The places a power can be for, each as [order, label, id]: only fields or only building sites
## if the sim says so, and otherwise all of them, with fields and sites first.
static func places_for(one: Dictionary, model: ViewModel) -> Array:
	var on: String = one.get("on", "")
	var found := []
	for site: Dictionary in model.projects:
		if on != FIELD:
			found.append([0, Names.capital(site["label"]) + " (being built)", site["id"]])
	var sites := found.map(func(site: Array) -> String: return site[2])
	for place: Dictionary in model.places:
		var is_field: bool = place["id"] in model.fields
		if place["id"] not in sites and on != SITE and (is_field or on != FIELD):
			var label: String = place["label"]
			var words: String = Names.capital(label if not label.is_empty() else place["id"])
			found.append([0 if is_field else 1, words, place["id"]])
	found.sort()
	return found


func _build_cards() -> void:
	cards.hide()
	cards.theme_type_variation = Cozy.BOARD
	_sections.add_theme_constant_override("h_separation", GAP)
	_sections.add_theme_constant_override("v_separation", GAP)
	_sections.custom_minimum_size.x = COLUMNS * CARD.x + (COLUMNS - 1) * GAP
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(_sections)
	cards.add_child(scroll)


## Their order is made when he opens them. While he looks at them, nothing moves.
func _on_button_pressed() -> void:
	cards.visible = not cards.visible
	if cards.visible and _model != null:
		_fill_cards()
		(_sections.get_parent() as ScrollContainer).scroll_vertical = 0


func _fill_cards() -> void:
	var order := PowerOrder.sections(_shown_powers, _model)
	if order == _shown_order:
		return
	_shown_order = order
	_cards.clear()
	for old in _sections.get_children():
		_sections.remove_child(old)
		old.queue_free()
	for section: Array in order:
		var heading := Label.new()
		heading.theme_type_variation = Cozy.TITLE_ON_WOOD
		heading.add_theme_color_override("font_outline_color", Cozy.INK)
		heading.add_theme_constant_override("outline_size", OUTLINE)
		heading.text = section[0]
		var grid := GridContainer.new()
		grid.columns = mini(section[1].size(), COLUMNS)
		grid.add_theme_constant_override("h_separation", GAP)
		grid.add_theme_constant_override("v_separation", GAP)
		var group := VBoxContainer.new()
		group.add_child(heading)
		group.add_child(grid)
		_sections.add_child(group)
		for one: Dictionary in section[1]:
			_cards[one["id"]] = _card(one)
			grid.add_child(_cards[one["id"]])


## The whole card is a button that lies over what's written on it.
func _card(one: Dictionary) -> Control:
	var picture := _picture()
	picture.texture = icon_of(one["id"])
	var title := _label("")
	title.text = one["label"]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var top := HBoxContainer.new()
	top.add_child(picture)
	top.add_child(title)
	var line := _label(Cozy.SMALL)
	line.text = one["line"]
	var rows := VBoxContainer.new()
	rows.add_child(top)
	rows.add_child(line)
	var chosen := Button.new()
	chosen.theme_type_variation = Cozy.CARD
	chosen.focus_mode = Control.FOCUS_NONE
	chosen.pressed.connect(pick.bind(one))
	var card := PanelContainer.new()
	card.name = "card_%s" % one["id"]
	card.custom_minimum_size = CARD
	card.add_child(rows)
	card.add_child(chosen)
	# The paper itself gets warmer and darker, and the writing on it stays as it is.
	chosen.mouse_entered.connect(func() -> void: card.self_modulate = UNDER_MOUSE)
	chosen.mouse_exited.connect(func() -> void: card.self_modulate = Color.WHITE)
	chosen.button_down.connect(func() -> void: card.self_modulate = PRESSED)
	return card


func _build_sheet() -> void:
	sheet.hide()
	sheet.custom_minimum_size.x = SHEET_WIDTH
	_title = _label(Cozy.TITLE)
	_line = _label(Cozy.SMALL)
	_hint = _label("")
	_icon = _picture()
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(_title)
	words.add_child(_line)
	var top := HBoxContainer.new()
	top.add_child(_icon)
	top.add_child(words)
	count.min_value = 1
	count.max_value = MOST
	text.max_length = LONGEST
	text.placeholder_text = "What is it about?"
	hour.focus_mode = Control.FOCUS_NONE
	hour.add_item("now")
	for i in 24:
		hour.add_item("at %02d:00" % i)
	for row: Array in [[_count_row, "How many", count], [_hour_row, "When", hour]]:
		var about := _label("")
		about.text = row[1]
		about.autowrap_mode = TextServer.AUTOWRAP_OFF
		row[0].add_child(about)
		row[0].add_child(row[2])
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_names_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_names_box.custom_minimum_size.y = NAMES_HEIGHT
	_names_box.add_child(names)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	for one: Array in [
		[go, "Do it", point.bind({})],
		[yes, "Yes, do it", func() -> void: _use(_wish)],
		[no, "No", put_away],
		[away, "Put it away (Esc)", put_away],
	]:
		one[0].text = one[1]
		one[0].focus_mode = Control.FOCUS_NONE
		one[0].pressed.connect(one[2])
		buttons.add_child(one[0])
	yes.theme_type_variation = Cozy.YES
	no.theme_type_variation = Cozy.NO
	Cozy.give_icon(yes, "answers", "yes_light")
	Cozy.give_icon(no, "answers", "no_light")
	var rows := VBoxContainer.new()
	for row: Control in [top, _count_row, text, _hour_row, _hint, _names_box, buttons]:
		rows.add_child(row)
	sheet.add_child(rows)


static func _small_button(words: String) -> Button:
	var made := Button.new()
	made.text = words
	made.focus_mode = Control.FOCUS_NONE
	made.theme_type_variation = Cozy.SMALL_BUTTON
	return made


static func _label(kind: String) -> Label:
	var made := Label.new()
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.theme_type_variation = kind
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


static func _picture() -> TextureRect:
	var made := TextureRect.new()
	made.custom_minimum_size = Vector2(ICON, ICON)
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made
