extends PanelContainer
## The panel about the selected villager: who they are, what they're doing, all their needs,
## their family and what's on their mind. What doesn't fit scrolls, below the needs. For
## someone who died, it's who they were. Clicking a relative chooses them.

signal person_chosen(id: String)

const ChatBox := preload("res://client/chat_box.gd")
const Cozy := preload("res://client/cozy.gd")
const Frames := preload("res://client/look/frames.gd")
const Names := preload("res://client/names.gd")
const NeedWords := preload("res://client/need_words.gd")
const People := preload("res://client/people.gd")
const Portraits := preload("res://client/portraits.gd")
const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 340.0
const MARGIN := 12.0  # to the edge of the window
const FACE := 92.0

## The most of the window's height it takes up. A placeholder.
const MAX_HEIGHT := 0.7
const MAX_TALK_HEIGHT := 0.85

## From this score up they're a friend, and below the other a rival. Placeholders,
## the same as in the brain's prompts.
const BAR := 16.0  # how high a need's bar is
const FRIEND_FROM := 0.2
const RIVAL_BELOW := -0.2

## Takes the pictures. Without one there's none on the card.
const BENTS := {
	"plants": "what grows",
	"buildings": "how things are built",
	"sick": "the sick",
	"stars": "the stars and time",
	"nicer": "what makes life nicer",
}
const STEPS := {
	"look": "Watches where the trouble is",
	"think": "Thinks it over",
	"try": "Tries something",
	"tell": "Shows the others what worked",
}

var portraits: Portraits

var close := Button.new()
var chat := ChatBox.new()

var _title := Label.new()
var _face := MarginContainer.new()
var _trade := Cozy.icon("jobs", "farmer")
var _shown_face := []
var _about := Label.new()
var _activity := Label.new()
var _needs := GridContainer.new()
var _bars: Dictionary[String, ProgressBar] = {}
var _words: Dictionary[String, Label] = {}  # by need, beside its bar
var _rows := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _scrolled := VBoxContainer.new()
var _family := RichTextLabel.new()
var _known := Label.new()
var _people := Label.new()
var _mind := Label.new()
var _facts: Array[Control] = []  # what makes room for a talk
var _shown_id := ""
var _shown_family := []


func _init() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_right = -MARGIN
	offset_left = -MARGIN - WIDTH
	offset_top = MARGIN
	add_child(_rows)
	_title.theme_type_variation = Cozy.TITLE_ON_WOOD
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ribbon := PanelContainer.new()
	ribbon.theme_type_variation = Cozy.RIBBON
	Cozy.give_icon(close, "answers", "no_light", "Close")
	close.add_theme_constant_override("icon_max_width", 16)
	for look: String in ["normal", "hover", "pressed"]:  # only the sign, so the ribbon stays low
		close.add_theme_stylebox_override(look, StyleBoxEmpty.new())
	close.focus_mode = Control.FOCUS_NONE
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := HBoxContainer.new()
	heading.add_child(_title)
	heading.add_child(close)
	ribbon.add_child(heading)
	for label: Label in [_title, _about, _activity]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_needs.columns = 2
	for label: Label in [_known, _people, _mind]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.theme_type_variation = Cozy.SMALL
		_scrolled.add_child(label)
	_family.bbcode_enabled = true
	_family.fit_content = true
	_family.scroll_active = false
	_family.theme_type_variation = Cozy.SMALL_LINKS
	_family.meta_clicked.connect(func(id: Variant) -> void: person_chosen.emit(str(id)))
	_scrolled.add_child(_family)
	_scrolled.move_child(_family, 0)
	_scrolled.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_scrolled)
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	_trade.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	facts.add_child(_trade)
	facts.add_child(_about)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 12)
	who.add_child(_face)
	who.add_child(facts)
	_facts = [HSeparator.new(), _needs, HSeparator.new(), _scroll]
	for row: Control in [ribbon, who, _activity, chat] + _facts:
		_rows.add_child(row)


## The wheel over the panel never zooms the camera, also at the end of the text.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()


## Uses the snapshot for what changes and the details for the rest.
func show_villager(model: ViewModel) -> void:
	var is_dead := model.is_dead(model.selected)
	visible = model.selected in model.villagers or is_dead
	if not visible:
		return
	_show_family(model)
	for part: Control in [_activity, chat, _known, _people, _mind] + _facts:
		part.visible = not is_dead
	_scroll.visible = true
	if _shown_id != model.selected:
		_shown_id = model.selected
		_scroll.scroll_vertical = 0
	if is_dead:
		_show_the_dead(model.people[model.selected])
		return
	chat.show_chat(model)
	for part in _facts:
		part.visible = not chat.is_open()
	var villager := model.villagers[model.selected]
	_show_face(villager)
	_title.text = villager.name
	_about.text = "%s family" % villager.family.capitalize()
	if not model.details.is_empty():
		_about.text += _about_text(model.details)
		if "tool" in model.details:
			var uses: int = model.details["tool"]
			_about.text += "\nTool, %d use%s left" % [uses, "" if uses == 1 else "s"]
	_activity.text = villager.activity.left(1).to_upper() + villager.activity.substr(1)
	if _bars.keys() != villager.needs.keys():
		_make_bars(villager.needs.keys())
	for need in _bars:
		_bars[need].value = villager.needs[need]
		_words[need].text = NeedWords.of(need, villager.needs[need])
	_known.text = _known_text(model.details)
	_known.visible = not _known.text.is_empty()
	_people.text = _people_text(model)
	_people.visible = not _people.text.is_empty()
	_mind.text = _mind_text(model.details)
	_mind.visible = not _mind.text.is_empty()
	_fit()


## Their picture and the sign of their trade. The picture is a new one when they look different.
func _show_face(villager: ViewModel.Villager) -> void:
	_trade.visible = not villager.trade.is_empty()
	var now := [_shown_id, villager.trade, villager.looks]
	if _shown_face == now:
		return
	_shown_face = now
	if _trade.visible:
		_trade.texture = Frames.icon("jobs", villager.trade)
	_clear_face()
	if portraits != null:
		_face.add_child(portraits.face(_shown_id, FACE))


func _clear_face() -> void:
	for old in _face.get_children():
		_face.remove_child(old)
		old.queue_free()


func _show_the_dead(person: Dictionary) -> void:
	_trade.visible = false
	_shown_face = []
	_clear_face()
	_title.text = person["name"]
	_about.text = "%s family\n%s" % [person["family"].capitalize(), People.death_text(person)]
	_fit()


func _show_family(model: ViewModel) -> void:
	var now := [model.selected, model.people_version]
	if _shown_family == now:
		return
	_shown_family = now
	_family.text = People.family_text(model.selected, model)
	_family.visible = not _family.text.is_empty()


## What the details add to their family's name: age, work and health.
static func _about_text(details: Dictionary) -> String:
	var parts := PackedStringArray(["age %d" % details["age"]])
	if "job" in details and "trade" not in details:
		parts.append(details["job"])
	var text := ", " + ", ".join(parts)
	if "health" in details:
		var health: String = details["health"]
		text += "\n%s" % People.HEALTH.get(health, health.capitalize())
	return text


## Their work, and what they and their family are known for. Each only if the server sent it.
static func _known_text(details: Dictionary) -> String:
	var lines := PackedStringArray()
	if "expecting" in details:
		lines.append("Expecting a child")
	if "trade" in details:
		lines.append(_work_text(details))
	if "guild" in details:
		var guild: String = details["guild"]
		lines.append(guild.left(1).to_upper() + guild.substr(1))
	if "study" in details:
		lines.append(_study_text(details["study"]))
	if "reputation" in details:
		lines.append("One of %s" % details["reputation"])
	if "feuds" in details:
		lines.append("Feuding with %s" % " and ".join(details["feuds"]))
	for habit: String in details.get("habits", []):
		lines.append(habit.left(1).to_upper() + habit.substr(1))
	return "\n".join(lines)


## What a scholar works on over days, like "Watches where the trouble is: Why does the food rot?",
## and between two questions what they care about most (#733).
static func _study_text(study: Dictionary) -> String:
	if "question" not in study:
		return "Cares most about %s" % BENTS.get(study["bent"], study["bent"])
	var text: String = "%s: %s" % [STEPS.get(study["step"], "Thinks"), study["question"]]
	var failed := int(study["tried"])
	if failed > 0:
		text += " %d %s failed" % [failed, "try" if failed == 1 else "tries"]
	return text


## Like "Farmer, new to it. Stone cutter today".
static func _work_text(details: Dictionary) -> String:
	var trade: String = details["trade"]
	var text := "%s, %s" % [Names.capital(trade), _practice_text(details.get("practice", 0.0))]
	var job: String = details.get("job", trade)
	return text if job == trade else "%s. %s today" % [text, Names.capital(job)]


static func _practice_text(practice: float) -> String:
	if practice >= 1.0:
		return "a master"
	return (
		"new to it"
		if practice < 0.1
		else (
			"still learning"
			if practice < 0.4
			else "good at it" if practice < 0.75 else "almost a master"
		)
	)


## Makes the scrolling part, or the talk, as tall as its text, or as the window has room for.
## Runs every frame, because text only knows its height once it's laid out.
func _fit() -> void:
	if not is_inside_tree():
		return  # no window to fit
	var part := chat.scroll if chat.visible and chat.is_open() else _scroll
	var inside: Control = chat.lines if part == chat.scroll else _scrolled
	var most := MAX_TALK_HEIGHT if part == chat.scroll else MAX_HEIGHT
	var rest := get_combined_minimum_size().y - part.get_combined_minimum_size().y
	var room := get_viewport_rect().size.y * most - rest
	var wanted := inside.get_combined_minimum_size().y
	part.custom_minimum_size.y = clampf(room, 0.0, wanted)


## What's on the panel, for tests.
func text() -> String:
	var lines := [_title.text, _about.text, _activity.text]
	for need in _bars:
		lines.append("%s %d: %s" % [need, roundi(_bars[need].value), _words[need].text])
	lines.append_array([_family.get_parsed_text(), _known.text, _people.text, _mind.text])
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
	var family := People.closest_kin(model.selected, model)
	for entry: Dictionary in ranked:
		if entry["villager_id"] not in model.villagers:
			continue
		var name_text := model.villagers[entry["villager_id"]].name
		if entry["score"] >= FRIEND_FROM:
			if entry["villager_id"] not in family:  # they stand above already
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
		return ""  # the brain isn't there, and nothing is no news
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
	_words.clear()
	for need: String in needs:
		var label := Label.new()
		label.tooltip_text = "%s. A full bar is good." % need.replace("_", " ").capitalize()
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.step = 0.1
		bar.show_percentage = false  # the words beside it say how it is
		bar.custom_minimum_size.y = BAR
		_needs.add_child(label)
		_needs.add_child(bar)
		_bars[need] = bar
		_words[need] = label
