extends PanelContainer
## The village's news and history, newest first, with who each entry is about to click on.

signal person_chosen(id: String)

const Cozy := preload("res://client/cozy.gd")
const People := preload("res://client/people.gd")
const ViewModel := preload("res://client/view_model.gd")

const SIZE := Vector2(460.0, 420.0)
const NOTHING := {"News": "No news yet.", "History": "Nothing has happened yet."}

var tabs := TabContainer.new()

var _texts: Dictionary[String, RichTextLabel] = {}
var _shown := []


func _init() -> void:
	visible = false
	custom_minimum_size = SIZE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var rows := VBoxContainer.new()
	var close := Button.new()
	close.text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(hide)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for title: String in NOTHING:
		var text_box := RichTextLabel.new()
		text_box.name = title
		text_box.bbcode_enabled = true
		text_box.meta_clicked.connect(func(id: Variant) -> void: person_chosen.emit(str(id)))
		_texts[title] = text_box
		tabs.add_child(text_box)
	var title := Label.new()
	title.text = "The chronicle"
	title.theme_type_variation = Cozy.TITLE
	rows.add_child(title)
	rows.add_child(tabs)
	rows.add_child(close)
	add_child(rows)


## The wheel over it never zooms the camera.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()


func toggle() -> void:
	visible = not visible


func show_chronicle(model: ViewModel) -> void:
	var now := [model.news.size(), model.history.size(), model.people_version, model.today]
	if not visible or now == _shown:
		return
	_shown = now
	_write("News", model.news, model, _today(model))
	_write("History", model.history, model)


## What's in a tab, for tests: without the links.
func text(title: String) -> String:
	return _texts[title].get_parsed_text()


## Until the news of a day is written, the night after, there are only the lines about it.
func _today(model: ViewModel) -> PackedStringArray:
	if model.today.is_empty():
		return []
	var lines := PackedStringArray()
	for one: Dictionary in model.today:
		lines.insert(0, People.plain(one["text"]))
	return ["[color=#6a4f38]Today[/color]\n%s" % "\n".join(lines)]


func _write(title: String, entries: Array, model: ViewModel, parts := PackedStringArray()) -> void:
	for i in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[i]
		var date: String = entry["date"]
		var part := (
			"[color=#6a4f38]%s[/color]\n%s"
			% [People.plain(date.left(1).to_upper() + date.substr(1)), People.plain(entry["text"])]
		)
		var about: Array = entry.get("villager_ids", [])
		if not about.is_empty():
			part += "\n%s" % People.links(about, model)
		parts.append(part)
	_replace(_texts[title], NOTHING[title] if parts.is_empty() else "\n\n".join(parts))


## New entries go in at the top. Whoever has scrolled down keeps their place, so it's measured from
## the bottom. The new height is only known a frame later.
func _replace(box: RichTextLabel, new_text: String) -> void:
	var bar := box.get_v_scroll_bar()
	var from_bottom := bar.max_value - bar.value
	var is_reading := bar.value > 0.0
	box.text = new_text
	if is_reading and is_inside_tree():
		await get_tree().process_frame
		bar.value = bar.max_value - from_bottom
