extends VBoxContainer
## What the village has: a wooden board with how much of each item there is in all its stores.
## Behind the button below it: the goods in each store, the sites with how far they are, and
## what's left at the spots that can run out (docs/contracts/sim-client.md, Buildings). All of it
## comes from the snapshots.

const Cozy := preload("res://client/cozy.gd")
const Names := preload("res://client/names.gd")
const PeopleList := preload("res://client/people_list.gd")
const SiteWords := preload("res://client/site_words.gd")
const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 330.0
const ICON := 28.0
const BAR := 10.0
## The board is no higher than so many kinds of goods, and than this share of the room that the
## window has. More of them get another column, up to so many.
const ROWS := 8
const BOARD_SHARE := 0.4
const COLUMNS := 4
## In pixels, between the text and what scrolls it.
const SCROLL_BAR := 12.0
## One step of the wheel, in pixels. Its own is a share of what shows, and next to nothing when
## little does.
const WHEEL := 80

var more := Button.new()
var people := PeopleList.new()

var _counts_board := PanelContainer.new()
var _rows := GridContainer.new()
var _numbers: Dictionary[String, Label] = {}  # by item
var _paper := PanelContainer.new()
var _scroll := ScrollContainer.new()  # inside the paper, so the board stays where it is
var _page := VBoxContainer.new()
var _text := Label.new()
var _gather := Label.new()
var _sites := VBoxContainer.new()  # a line and a bar for each


func _init() -> void:
	_counts_board.theme_type_variation = Cozy.BOARD
	_counts_board.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_counts_board.add_child(_rows)
	_paper.visible = false
	_paper.custom_minimum_size.x = WIDTH + SCROLL_BAR
	_scroll.gui_input.connect(roll.bind(_scroll))
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for label: Label in [_text, _gather]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for part: Control in [_text, _sites, HSeparator.new(), people, HSeparator.new(), _gather]:
		_page.add_child(part)
	_scroll.add_child(_page)
	_paper.add_child(_scroll)
	more.text = "Village"
	more.toggle_mode = true
	more.tooltip_text = "Who lives here, each store, building site and gathering place"
	more.focus_mode = Control.FOCUS_NONE
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	more.toggled.connect(func(is_on: bool) -> void: _paper.visible = is_on)
	for part: Control in [_counts_board, more, _paper]:
		add_child(part)


func show_village(model: ViewModel) -> void:
	_show_totals(model.stores)
	var lines := PackedStringArray(model.village_says)
	for id: String in model.stores:
		lines.append("%s: %s" % [_label_of(id, model), _counts(model.stores[id], "empty")])
	_show_sites(model.projects)
	var left := PackedStringArray()
	for id: String in model.resources:
		left.append("%s %d" % [_label_of(id, model), model.resources[id]])
	_gather.text = "" if left.is_empty() else "Left to gather: %s" % ", ".join(left)
	_gather.visible = not left.is_empty()
	(_page.get_child(_gather.get_index() - 1) as Control).visible = _gather.visible
	_text.text = "\n".join(lines)
	people.show_people(model)


static func roll(event: InputEvent, what: ScrollContainer) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	var way := {MOUSE_BUTTON_WHEEL_UP: -1, MOUSE_BUTTON_WHEEL_DOWN: 1}
	if button.button_index in way:
		var step := minf(WHEEL, what.size.y / 2.0)  # so that no line is skipped
		what.scroll_vertical += roundi(way[button.button_index] * step * button.factor)
		what.accept_event()  # and the camera never zooms


## The board, as high as it may be where there's so much room for everything.
func fit_board(room: float) -> void:
	if _numbers.is_empty():
		return
	var now := ceilf(_numbers.size() / float(_rows.columns))
	var row := maxf(_rows.get_combined_minimum_size().y / now, 1.0)
	var most := clampi(floori(room * BOARD_SHARE / row), 1, ROWS)
	var columns := mini(ceili(_numbers.size() / float(most)), COLUMNS)
	if columns != _rows.columns:
		_rows.columns = columns


## How high the paper's text is, and how much of that shows. The rest scrolls.
func wants() -> float:
	return _page.get_combined_minimum_size().y if _paper.visible else 0.0


func shows() -> float:
	return _scroll.custom_minimum_size.y if _paper.visible else 0.0


func show_as_much_as(height: float) -> void:
	_scroll.custom_minimum_size.y = height


## How much of an item the board says there is, or -1 when it isn't on it.
func total(item: String) -> int:
	return _numbers[item].text.to_int() if item in _numbers else -1


func _show_totals(stores: Dictionary) -> void:
	var totals := {}
	for store: Dictionary in stores.values():
		for item: String in store:
			totals[item] = totals.get(item, 0) + int(store[item])
	if _numbers.keys() != totals.keys():
		_make_rows(totals.keys())
	for item: String in totals:
		_numbers[item].text = str(totals[item])
	_counts_board.visible = not totals.is_empty()


func _make_rows(items: Array) -> void:
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_numbers.clear()
	for item: String in items:
		var row := HBoxContainer.new()
		row.tooltip_text = item.replace("_", " ").capitalize()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var number := Label.new()
		number.theme_type_variation = Cozy.TITLE_ON_WOOD
		row.add_child(Cozy.icon("items", item, ICON))
		row.add_child(number)
		_rows.add_child(row)
		_numbers[item] = number


## What's on the paper, for tests, also while it's folded away.
func text() -> String:
	var lines := PackedStringArray([_text.text])
	for row in _sites.get_children():
		if row is Label:
			lines.append(row.text)
	lines.append(_gather.text)
	return "\n".join(lines).strip_edges()


## For example "Storehouse: waiting for 12 wood", with a bar under it.
func _show_sites(projects: Array) -> void:
	while _sites.get_child_count() > projects.size() * 2:
		var last := _sites.get_child(-1)
		_sites.remove_child(last)
		last.queue_free()
	while _sites.get_child_count() < projects.size() * 2:
		var words := Label.new()
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.step = 0.01
		bar.custom_minimum_size.y = BAR
		_sites.add_child(words)
		_sites.add_child(bar)
	for i in projects.size():
		var project: Dictionary = projects[i]
		var words := "%s: %s" % [Names.capital(project["label"]), SiteWords.of(project, true)]
		(_sites.get_child(i * 2) as Label).text = words
		(_sites.get_child(i * 2 + 1) as ProgressBar).value = project["progress"]


func _counts(counts: Dictionary, otherwise: String) -> String:
	var parts := PackedStringArray()
	for item: String in counts:
		parts.append("%d %s" % [counts[item], item.replace("_", " ")])
	return otherwise if parts.is_empty() else ", ".join(parts)


func _label_of(place_id: String, model: ViewModel) -> String:
	for place: Dictionary in model.places:
		if place["id"] == place_id:
			return place["label"]
	return place_id
