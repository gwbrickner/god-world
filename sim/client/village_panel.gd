extends PanelContainer
## What the village has and what it's building: the goods in each store, the sites with
## how far they are, and what's left at the spots that can run out
## (docs/contracts/sim-client.md, Buildings). All of it comes from the snapshots.
## What villagers ask for is below it, in proposal_panel.gd.

const ViewModel := preload("res://client/view_model.gd")

const WIDTH := 360.0

var _text := Label.new()


func _init() -> void:
	custom_minimum_size.x = WIDTH
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_text)


func show_village(model: ViewModel) -> void:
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


## What's on the panel, for tests.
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
