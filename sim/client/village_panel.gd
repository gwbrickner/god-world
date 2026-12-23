extends VBoxContainer
## What the village has: a wooden board with how much of each item there is in all its stores.
## Behind the button below it: the goods in each store, the sites with how far they are, and
## what's left at the spots that can run out (docs/contracts/sim-client.md, Buildings). All of it
## comes from the snapshots.

const Cozy := preload("res://client/cozy.gd")
const PeopleList := preload("res://client/people_list.gd")
const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 330.0
const ICON := 28.0

var more := Button.new()
var people := PeopleList.new()

var _counts_board := PanelContainer.new()
var _rows := VBoxContainer.new()
var _numbers: Dictionary[String, Label] = {}  # by item
var _paper := PanelContainer.new()
var _text := Label.new()


func _init() -> void:
	_counts_board.theme_type_variation = Cozy.BOARD
	_counts_board.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_counts_board.add_child(_rows)
	_paper.visible = false
	_paper.custom_minimum_size.x = WIDTH
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var page := VBoxContainer.new()
	page.add_child(_text)
	page.add_child(HSeparator.new())
	page.add_child(people)
	_paper.add_child(page)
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
	var lines := PackedStringArray()
	for id: String in model.stores:
		lines.append("%s: %s" % [_label_of(id, model), _counts(model.stores[id], "empty")])
	for project: Dictionary in model.projects:
		lines.append(_project_text(project))
	if not model.resources.is_empty():
		var left := PackedStringArray()
		for id: String in model.resources:
			left.append("%s %d" % [_label_of(id, model), model.resources[id]])
		lines.append("Left to gather: %s" % ", ".join(left))
	_text.text = "\n".join(lines)
	people.show_people(model)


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
	return _text.text


## For example "Storehouse: walls, 40%, needs 12 wood, 2 building".
func _project_text(project: Dictionary) -> String:
	var percent := floori(project["progress"] * 100.0)
	var name_and_stage := "%s: %s" % [project["label"], project["stage_label"]]
	var parts := [name_and_stage.left(1).to_upper() + name_and_stage.substr(1)]
	parts.append("%d%%" % percent)
	if "missing" in project:
		parts.append("needs %s" % _counts(project["missing"], "nothing"))
	var builders: Array = project.get("builders", [])
	parts.append("nobody building" if builders.is_empty() else "%d building" % builders.size())
	return ", ".join(parts)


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
