extends RefCounted
## Reads the JSON files in the repo's content/ folder.
##
## Schemas are enforced by `make test-content`, not here.


static func default_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../content").simplify_path()


## Returns the parsed object, or an empty Dictionary (with an error logged)
## if the file is missing or isn't a JSON object.
static func load_object(type_dir: String, id: String, content_dir := default_dir()) -> Dictionary:
	var path := content_dir.path_join(type_dir).path_join(id + ".json")
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("content: can't read %s" % path)
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		push_error("content: %s is not a JSON object" % path)
		return {}
	return json.data
