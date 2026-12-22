extends RefCounted
## Checks messages against the JSON Schemas in the repo's schemas/messages/.
##
## Knows only the keywords those schemas use, and refuses to load one with any
## other, so that a new rule there can't go unchecked here.

const SUFFIX := ".schema.json"
const ENVELOPE := "envelope"

const NOTES := ["$schema", "$id", "$defs", "title", "description"]
const CHECKED := [
	"$ref",
	"allOf",
	"anyOf",
	"oneOf",
	"not",
	"if",
	"then",
	"else",
	"type",
	"const",
	"enum",
	"minimum",
	"maximum",
	"exclusiveMinimum",
	"minLength",
	"maxLength",
	"pattern",
	"items",
	"minItems",
	"maxItems",
	"uniqueItems",
	"minProperties",
	"maxProperties",
	"required",
	"properties",
	"additionalProperties",
]

## Why the schemas can't be used, or "".
var problem := ""

var _schemas := {}  # file name -> its schema


static func default_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../schemas/messages").simplify_path()


func _init(dir := default_dir()) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		problem = "no message schemas in %s" % dir
		return
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(SUFFIX):
			var json := JSON.new()
			if json.parse(FileAccess.get_file_as_string(dir.path_join(file))) != OK:
				problem = "%s isn't JSON" % file
				return
			_schemas[file] = json.data
	if ENVELOPE + SUFFIX not in _schemas:
		problem = "no message schemas in %s" % dir
		return
	for file: String in _schemas:
		_look_for_unknown_rules(_schemas[file], file)


## Returns what's wrong with a message (its envelope, then its body), or "".
func check(message: Variant) -> String:
	var wrong := _check(message, _schemas[ENVELOPE + SUFFIX], ENVELOPE + SUFFIX, ENVELOPE)
	if wrong.is_empty():
		var file: String = message["type"] + SUFFIX
		wrong = _check(message["body"], _schemas[file], file, message["type"])
	return wrong


func _look_for_unknown_rules(schema: Variant, file: String) -> void:
	if not schema is Dictionary:
		return
	for keyword: String in schema:
		var inner: Array = []
		if keyword in ["properties", "$defs"]:
			inner = schema[keyword].values()
		elif keyword in ["allOf", "anyOf", "oneOf"]:
			inner = schema[keyword]
		elif keyword in ["not", "if", "then", "else", "items", "additionalProperties"]:
			inner = [schema[keyword]]
		elif keyword == "$ref":
			var target := _follow(schema[keyword], file)
			if not target[0] is Dictionary:
				problem = "%s points at %s, which isn't there" % [file, schema[keyword]]
		elif keyword not in NOTES and keyword not in CHECKED:
			problem = "%s uses %s, which the sim can't check" % [file, keyword]
		for part: Variant in inner:
			_look_for_unknown_rules(part, file)


## The schema a $ref points at and the file it's in. Null if it isn't there.
func _follow(ref: String, file: String) -> Array:
	var parts := ref.split("#")
	var target_file := file if parts[0].is_empty() else parts[0]
	var schema: Variant = _schemas.get(target_file)
	if parts.size() > 1:
		for step in parts[1].split("/", false):
			schema = schema.get(step) if schema is Dictionary else null
	return [schema, target_file]


## `at` says which part of the message `value` is.
func _check(value: Variant, schema: Variant, file: String, at: String) -> String:
	if schema is bool:
		return "" if schema else "%s isn't allowed" % at
	for keyword: String in schema:
		var rule: Variant = schema[keyword]
		var wrong := ""
		match keyword:
			"$ref":
				var target := _follow(rule, file)
				wrong = _check(value, target[0], target[1], at)
			"allOf", "anyOf", "oneOf", "not":
				wrong = _check_combined(keyword, value, rule, file, at)
			"if":
				var branch := "then" if _check(value, rule, file, at).is_empty() else "else"
				wrong = _check(value, schema.get(branch, true), file, at)
			_:
				if not _follows_simple_rule(keyword, value, rule):
					wrong = "%s breaks %s: %s" % [at, keyword, JSON.stringify(rule)]
				elif value is Dictionary:
					wrong = _check_fields(keyword, value, schema, file, at)
				elif value is Array and keyword == "items":
					wrong = _check_items(value, rule, file, at)
		if not wrong.is_empty():
			return wrong
	return ""


func _check_combined(
	keyword: String, value: Variant, rule: Variant, file: String, at: String
) -> String:
	var options: Array = [rule] if keyword == "not" else rule
	var passed := 0
	var first_wrong := ""
	for option: Variant in options:
		var wrong := _check(value, option, file, at)
		if wrong.is_empty():
			passed += 1
		elif first_wrong.is_empty():
			first_wrong = wrong
	var is_ok := {
		"allOf": passed == options.size(),
		"anyOf": passed > 0,
		"oneOf": passed == 1,
		"not": passed == 0,
	}
	if is_ok[keyword]:
		return ""
	return first_wrong if keyword == "allOf" else "%s breaks %s" % [at, keyword]


func _check_fields(
	keyword: String, value: Dictionary, schema: Dictionary, file: String, at: String
) -> String:
	var known: Dictionary = schema.get("properties", {})
	for field: String in value:
		var wrong := ""
		var where := "%s.%s" % [at, field.left(40).c_escape()]
		if keyword == "properties" and field in known:
			wrong = _check(value[field], known[field], file, where)
		elif keyword == "additionalProperties" and field not in known:
			wrong = _check(value[field], schema[keyword], file, where)
		if not wrong.is_empty():
			return wrong
	return ""


func _check_items(value: Array, rule: Variant, file: String, at: String) -> String:
	for i in value.size():
		var wrong := _check(value[i], rule, file, "%s[%d]" % [at, i])
		if not wrong.is_empty():
			return wrong
	return ""


## The rules that don't look at other schemas. True for those that do, and for
## rules about another type of value, as JSON Schema says.
static func _follows_simple_rule(keyword: String, value: Variant, rule: Variant) -> bool:
	var is_ok := true
	if keyword == "type":
		is_ok = _is_type(value, rule)
	elif keyword == "const":
		is_ok = [rule].has(value)
	elif keyword == "enum":
		is_ok = rule.has(value)
	elif value is float or value is int:
		is_ok = _is_number_ok(keyword, value, rule)
	elif value is String:
		is_ok = _is_text_ok(keyword, value, rule)
	elif value is Array:
		is_ok = _is_list_ok(keyword, value, rule)
	elif value is Dictionary and keyword == "required":
		is_ok = value.has_all(rule)
	elif value is Dictionary and keyword == "minProperties":
		is_ok = value.size() >= rule
	elif value is Dictionary and keyword == "maxProperties":
		is_ok = value.size() <= rule
	return is_ok


static func _is_type(value: Variant, type: String) -> bool:
	var is_number := value is float or value is int
	var is_type := {
		"object": value is Dictionary,
		"array": value is Array,
		"string": value is String,
		"boolean": value is bool,
		"null": value == null,
		"number": is_number,
		"integer": is_number and is_finite(value) and floorf(value) == value,
	}
	return is_type[type]


static func _is_number_ok(keyword: String, value: float, rule: Variant) -> bool:
	match keyword:
		"minimum":
			return value >= rule
		"maximum":
			return value <= rule
		"exclusiveMinimum":
			return value > rule
	return true


static func _is_text_ok(keyword: String, value: String, rule: Variant) -> bool:
	match keyword:
		"minLength":
			return value.length() >= rule
		"maxLength":
			return value.length() <= rule
		"pattern":
			return RegEx.create_from_string(rule).search(value) != null
	return true


static func _is_list_ok(keyword: String, value: Array, rule: Variant) -> bool:
	match keyword:
		"minItems":
			return value.size() >= rule
		"maxItems":
			return value.size() <= rule
		"uniqueItems":
			for i in value.size():
				if rule and value.find(value[i]) != i:
					return false
	return true
