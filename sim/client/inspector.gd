extends PanelContainer
## The panel about the selected villager: who they are, what they're doing, all
## their needs and what's on their mind.

const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 320.0
const SMALL_FONT := 13

## From this score up they're a friend, and below the other a rival. Placeholders,
## the same as in the brain's prompts.
const FRIEND_FROM := 0.2
const RIVAL_BELOW := -0.2

const NO_MIND := "What's on their mind isn't available right now."

var _title := Label.new()
var _about := Label.new()
var _activity := Label.new()
var _needs := GridContainer.new()
var _bars: Dictionary[String, ProgressBar] = {}
var _people := Label.new()
var _mind := Label.new()


func _init() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	var rows := VBoxContainer.new()
	add_child(rows)
	_title.add_theme_font_size_override("font_size", 22)
	_activity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_needs.columns = 2
	for label: Label in [_people, _mind]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", SMALL_FONT)
	var parts := [_title, _about, _activity, HSeparator.new(), _needs]
	for row: Control in parts + [HSeparator.new(), _people, _mind]:
		rows.add_child(row)


## Uses the snapshot for what changes and the details for the rest.
func show_villager(model: ViewModel) -> void:
	visible = model.selected in model.villagers
	if not visible:
		return
	var villager := model.villagers[model.selected]
	_title.text = villager.name
	_about.text = "%s family" % villager.family.capitalize()
	if not model.details.is_empty():
		_about.text += ", age %d" % model.details["age"]
		if "job" in model.details:
			_about.text += ", %s" % model.details["job"]
		if "tool" in model.details:
			var uses: int = model.details["tool"]
			_about.text += "\nTool, %d use%s left" % [uses, "" if uses == 1 else "s"]
	_activity.text = villager.activity.left(1).to_upper() + villager.activity.substr(1)
	if _bars.keys() != villager.needs.keys():
		_make_bars(villager.needs.keys())
	for need in _bars:
		_bars[need].value = villager.needs[need]
	_people.text = _people_text(model)
	_people.visible = not _people.text.is_empty()
	_mind.text = _mind_text(model.details)
	_mind.visible = not _mind.text.is_empty()


## What's on the panel, for tests.
func text() -> String:
	var lines := [_title.text, _about.text, _activity.text]
	for need in _bars:
		lines.append("%s %d" % [need, roundi(_bars[need].value)])
	lines.append_array([_people.text, _mind.text])
	return "\n".join(lines)


## How they feel about their god, then friends and rivals by name, the strongest
## feelings first.
func _people_text(model: ViewModel) -> String:
	var ranked: Array = model.details.get("relationships", []).duplicate()
	ranked.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return absf(a["score"]) > absf(b["score"])
	)
	var friends := PackedStringArray()
	var rivals := PackedStringArray()
	for entry: Dictionary in ranked:
		if entry["villager_id"] not in model.villagers:
			continue
		var name_text := model.villagers[entry["villager_id"]].name
		if entry["score"] >= FRIEND_FROM:
			friends.append(name_text)
		elif entry["score"] < RIVAL_BELOW:
			rivals.append(name_text)
	var lines := PackedStringArray()
	if "trust" in model.details:
		var feelings := [model.details["trust"] * 100.0, model.details["fear"] * 100.0]
		lines.append("Trust in you %d, fear of you %d" % feelings.map(roundi))
	if not friends.is_empty():
		lines.append("Friends: %s" % ", ".join(friends))
	if not rivals.is_empty():
		lines.append("Rivals: %s" % ", ".join(rivals))
	return "\n".join(lines)


## "" until the details arrive. They have memories, if only an empty list, unless
## the brain couldn't be asked.
func _mind_text(details: Dictionary) -> String:
	if details.is_empty():
		return ""
	if "memories" not in details:
		return NO_MIND
	var parts := PackedStringArray()
	if "thought" in details:
		parts.append('Thinking: "%s"' % details["thought"])
	var memories: Array = details["memories"]
	if not memories.is_empty():
		var lines := memories.map(
			func(memory: Dictionary) -> String: return "- %s" % memory["text"]
		)
		parts.append("Remembers:\n%s" % "\n".join(lines))
	if "reflection" in details:
		parts.append('Looking back on their day: "%s"' % details["reflection"])
	return "Nothing on their mind yet." if parts.is_empty() else "\n\n".join(parts)


func _make_bars(needs: Array) -> void:
	for child in _needs.get_children():
		_needs.remove_child(child)
		child.queue_free()
	_bars.clear()
	for need: String in needs:
		var label := Label.new()
		label.text = need.capitalize()
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.step = 0.1
		_needs.add_child(label)
		_needs.add_child(bar)
		_bars[need] = bar
