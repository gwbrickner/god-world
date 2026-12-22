extends GutTest
## The sim's schema checker, against the same examples the brain is tested with.

const MessageSchemas := preload("res://message_schemas.gd")

const DIR := "user://gut_schemas"
const HELLO := {
	"v": 1.0,
	"type": "hello",
	"id": "a",
	"tick": 0.0,
	"body": {"world_id": "w", "sim_version": "1"},
}


func after_each() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


## File name -> message, from tests/contracts/<folder>.
func _examples(folder: String) -> Dictionary:
	var dir := ProjectSettings.globalize_path("res://").path_join("../tests/contracts")
	var found := {}
	for file in DirAccess.get_files_at(dir.path_join(folder)):
		var text := FileAccess.get_file_as_string(dir.path_join(folder).path_join(file))
		found[file] = JSON.parse_string(text)
	return found


func test_agrees_with_every_example() -> void:
	var schemas := MessageSchemas.new()
	assert_eq(schemas.problem, "")
	var good := _examples("examples")
	var bad := _examples("invalid")
	assert_gt(good.size(), 10)
	assert_gt(bad.size(), 10)
	for file: String in good:
		assert_eq(schemas.check(good[file]), "", file)
	for file: String in bad:
		assert_ne(schemas.check(bad[file]), "", file)


func test_says_what_is_wrong_and_where() -> void:
	var schemas := MessageSchemas.new()
	assert_eq(schemas.check(HELLO), "")
	var cases := {
		'envelope breaks type: "object"': [],
		'envelope.tick breaks type: "integer"': HELLO.merged({"tick": 1.5}, true),
		"envelope.tick breaks minimum: 0": HELLO.merged({"tick": -1.0}, true),
		"envelope.extra isn't allowed": HELLO.merged({"extra": 1}),
		'hello.world_id breaks type: "string"':
		HELLO.merged({"body": {"world_id": 1.0, "sim_version": "1"}}, true),
	}
	for expected: String in cases:
		assert_string_starts_with(schemas.check(cases[expected]), expected)


func test_too_many_fields() -> void:
	var message: Dictionary = _examples("examples")["thought_request_recap.json"]
	for i in 201:
		message["body"]["recap"]["names"]["v-%d" % i] = "Someone"
	assert_string_contains(MessageSchemas.new().check(message), "names breaks maxProperties: 200")


func test_too_few_fields() -> void:
	var message: Dictionary = _examples("examples")["thought_request_courtship.json"]
	message["body"]["courtship"] = {}
	assert_string_contains(MessageSchemas.new().check(message), "courtship breaks minProperties: 1")


func test_schemas_it_cannot_fully_check_are_refused() -> void:
	assert_string_contains(MessageSchemas.new("user://nowhere").problem, "no message schemas")
	DirAccess.make_dir_absolute(DIR)
	var path := DIR.path_join("envelope.schema.json")
	var texts := {
		"uses multipleOf": '{"properties": {"a": {"anyOf": [{"multipleOf": 2}]}}}',
		"which isn't there": '{"$ref": "gone.schema.json#/$defs/id"}',
		"isn't JSON": "{",
	}
	for expected: String in texts:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(texts[expected])
		file.close()
		assert_string_contains(MessageSchemas.new(DIR).problem, expected)
