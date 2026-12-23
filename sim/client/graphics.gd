extends RefCounted
## How much the graphics card has to do. "full" is what project.godot says, and "light" is for
## weaker cards: softer and coarser shadows, less shade in corners, and half the plants.
## `-- --graphics=light` or the button in the corner picks one, and it stays until another is
## picked.

const ARGUMENT := "--graphics="
const FULL := "full"
const LIGHT := "light"
const KEY := "detail"
const SECTION := "graphics"
const PLANTS := {FULL: 1.0, LIGHT: 0.5}
## What's left there of the effects in effects.json that cost the most.
const EFFECTS := {FULL: {}, LIGHT: {"water": 0.5, "life": 0.5, "footprints": 0.5}}
const SHADOW_SIZE := 4096


## The one to use: from the command line, or else from the settings.
static func picked(arguments: PackedStringArray, settings_path: String) -> String:
	var settings := ConfigFile.new()
	settings.load(settings_path)
	for argument in arguments:
		var wanted := argument.trim_prefix(ARGUMENT)
		if argument.begins_with(ARGUMENT) and wanted in PLANTS:
			settings.set_value(SECTION, KEY, wanted)
			settings.save(settings_path)
	var found: String = str(settings.get_value(SECTION, KEY, FULL))
	return found if found in PLANTS else FULL


## Takes the other one, and remembers it.
static func switch(detail: String, settings_path: String) -> String:
	var other := LIGHT if detail == FULL else FULL
	var settings := ConfigFile.new()
	settings.load(settings_path)
	settings.set_value(SECTION, KEY, other)
	settings.save(settings_path)
	return other


## "full" is what project.godot has.
static func use(detail: String) -> void:
	var is_light := detail == LIGHT
	RenderingServer.directional_shadow_atlas_set_size(
		SHADOW_SIZE if is_light else _setting("lights_and_shadows/directional_shadow/size"), true
	)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		(
			RenderingServer.SHADOW_QUALITY_SOFT_LOW
			if is_light
			else _setting("lights_and_shadows/directional_shadow/soft_shadow_filter_quality")
		)
	)
	RenderingServer.environment_set_ssao_quality(
		RenderingServer.ENV_SSAO_QUALITY_LOW if is_light else _setting("environment/ssao/quality"),
		true if is_light else _setting("environment/ssao/half_size"),
		0.5,
		2,
		50.0,
		300.0
	)


static func _setting(name: String) -> Variant:
	return ProjectSettings.get_setting("rendering/" + name)
