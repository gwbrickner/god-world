extends RefCounted
## Reads the JSON files in the repo's content/ folder.
##
## Schemas are enforced by `make test-content`, not here.


static func default_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../content").simplify_path()


## Every object of a type, in id order. Files that can't be read are left out,
## with an error logged.
static func load_all(type_dir: String, content_dir := default_dir()) -> Array[Dictionary]:
	var objects: Array[Dictionary] = []
	var files := DirAccess.get_files_at(content_dir.path_join(type_dir))
	files.sort()
	for file in files:
		if file.get_extension() == "json":
			var object := load_object(type_dir, file.get_basename(), content_dir)
			if not object.is_empty():
				objects.append(object)
	return objects


## Like load_all(), for a type that may have no folder yet.
static func load_all_if_any(type_dir: String, content_dir := default_dir()) -> Array[Dictionary]:
	if not DirAccess.dir_exists_absolute(content_dir.path_join(type_dir)):
		return []
	return load_all(type_dir, content_dir)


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
