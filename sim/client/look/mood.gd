extends Node3D
## Season, weather and time of day. Each combination is a flat list of numbers and
## colours, so any two can be blended, and changing one never snaps. Nothing here swaps
## a model: the same scene is recoloured, relit and dusted with snow.

signal changed(look: Dictionary)

const Palette := preload("res://client/look/palette.gd")
const Lightning := preload("res://client/look/lightning.gd")

const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const WEATHERS: Array[String] = ["clear", "rain", "storm"]
const TIMES: Array[String] = ["noon", "dusk", "night"]
const BLEND_SECONDS := 2.5
## How wide the hole in the clouds is when nothing has gathered yet: the whole sky.
const WIDE_OPEN := 6.0
const CLOUD_SECONDS := 10.0
const OMEN_SECONDS := 8.0

## Height and compass angle of the sun, or of the moon at night. `sun` and `shade` are
## how bright light and shade are, and how far apart they are makes things look round or flat.
## `cool` is how blue the shade is, `sky_tint` how far the sky takes the hour's colour,
## `lamps` how strongly windows glow, and `moonlit` a little light of its own on people.
const BY_TIME := {
	"noon":
	{
		"sun_height": 29.0,
		"sun_turn": 71.0,
		"sun": 1.04,
		"shade": 0.35,
		"cool": 0.18,
		"sky_tint": 0.0,
		"tint": 0.0,
		"stars": 0.0,
		"lamps": 0.0,
		"moonlit": 0.0,
		"shadow": 0.98,
	},
	"dusk":
	{
		"sun_height": 13.0,
		"sun_turn": 58.0,
		"sun": 1.22,
		"shade": 0.35,
		"cool": 0.45,
		"sky_tint": 0.86,
		"tint": 0.06,
		"stars": 0.0,
		"lamps": 0.75,
		"moonlit": 0.12,
		"shadow": 0.97,
	},
	"night":
	{
		"sun_height": 38.0,
		"sun_turn": 28.0,
		"sun": 0.21,
		"shade": 0.165,
		"cool": 0.60,
		"sky_tint": 0.94,
		"tint": 0.30,
		"stars": 1.0,
		"lamps": 1.0,
		"moonlit": 0.32,
		"shadow": 0.94,
	},
}
## `fade` pulls every colour toward the rain's grey blue, and `gloom` dims the light.
const BY_WEATHER := {
	"clear":
	{
		"fade": 0.0,
		"gloom": 0.0,
		"overcast": 0.0,
		"rain": 0.0,
		"wind": 0.25,
		"haze": 0.0,
		"lamps": 0.0
	},
	"rain":
	{
		"fade": 0.30,
		"gloom": 0.34,
		"overcast": 0.8,
		"rain": 0.55,
		"wind": 0.5,
		"haze": 0.45,
		"lamps": 0.35
	},
	"storm":
	{
		"fade": 0.46,
		"gloom": 0.60,
		"overcast": 1.0,
		"rain": 1.0,
		"wind": 1.0,
		"haze": 0.75,
		"lamps": 0.85
	},
}
## `snow` lies on whatever faces up, `bare` drops the second leaf, `flowers` and `tufts`
## are how much of the ground cover shows, and `litter` the leaves lying about.
const BY_SEASON := {
	"spring":
	{"snow": 0.0, "bare": 0.0, "flowers": 1.0, "tufts": 1.0, "litter": 0.0, "drift": 0.35},
	"summer": {"snow": 0.0, "bare": 0.0, "flowers": 0.7, "tufts": 1.0, "litter": 0.0, "drift": 0.0},
	"autumn":
	{"snow": 0.0, "bare": 0.12, "flowers": 0.12, "tufts": 0.8, "litter": 1.0, "drift": 0.5},
	"winter":
	{"snow": 1.0, "bare": 1.0, "flowers": 0.0, "tufts": 0.12, "litter": 0.0, "drift": 1.0},
}

var season := "summer"
var weather := "clear"
var time := "noon"

## Flashes over the hills in a storm, for whoever wants them: `lightning.let(true)`.
var lightning: Lightning

## Only for the choice in #730: "" is as it was, and "a", "b" and "c" are the three versions.
static var version := ""
## For each version and hour, under a clear sky and then under clouds: how high the sun stands, how
## bright it is, how bright the wide light from above is, how bright the shade is where neither
## gets to, and how soft the edge of a shadow is, in degrees of sky.
const TRIED := {
	"a": {
		"noon": [[24.0, 1.32, 0.0, 0.24, 0.0], [34.0, 0.80, 0.0, 0.24, 3.0]],
		"dusk": [[11.0, 1.40, 0.0, 0.25, 0.0], [21.0, 0.92, 0.0, 0.20, 4.0]],
		"night": [[33.0, 0.36, 0.0, 0.11, 0.0], [38.0, 0.22, 0.0, 0.12, 4.0]],
	},
	"b": {
		"noon": [[29.0, 0.96, 0.32, 0.16, 0.0], [58.0, 0.30, 0.42, 0.24, 10.0]],
		"dusk": [[13.0, 1.15, 0.28, 0.18, 0.0], [50.0, 0.24, 0.32, 0.20, 12.0]],
		"night": [[38.0, 0.21, 0.08, 0.10, 0.0], [45.0, 0.10, 0.12, 0.11, 12.0]],
	},
	"c": {
		"noon": [[25.0, 1.30, 0.22, 0.12, 0.0], [42.0, 0.56, 0.24, 0.18, 8.0]],
		"dusk": [[12.0, 1.35, 0.24, 0.14, 0.0], [28.0, 0.64, 0.16, 0.14, 8.0]],
		"night": [[34.0, 0.34, 0.05, 0.08, 0.0], [40.0, 0.18, 0.07, 0.09, 8.0]],
	},
}
## And what doesn't change with the hour: `cool` more blue in the shade, `kept` how much of the
## grey stays away in rain, `form` how fast a side that turns away gets dark, `hills` how much
## steeper the light sees the land, `corners` the reach and strength of the shade in corners, `far`
## where the haze begins and ends and how much there is, `full` how full the colours are, and how
## dark the shadows of clouds are.
const TRIED_ALWAYS := {
	"a": {"cool": 0.18, "kept": 0.4, "form": 0.66, "hills": 1.0, "corner_reach": 1.3,
		"corners": 4.0, "far_from": 45.0, "far_to": 340.0, "far_most": 0.86, "full": 1.06,
		"clouds_dark": 0.80},
	"b": {"cool": 0.05, "kept": 0.5, "form": 0.80, "hills": 2.0, "corner_reach": 2.8,
		"corners": 5.5, "far_from": 50.0, "far_to": 230.0, "far_most": 0.92, "full": 1.0,
		"clouds_dark": 0.45},
	"c": {"cool": 0.25, "kept": 0.75, "form": 0.78, "hills": 2.0, "corner_reach": 2.6,
		"corners": 5.0, "far_from": 50.0, "far_to": 240.0, "far_most": 0.90, "full": 1.14,
		"clouds_dark": 0.80},
}

var _sun := DirectionalLight3D.new()
## The wide light of the sky from above, with a soft shadow under everything, sun or not.
var _over := DirectionalLight3D.new()
var _environment := Environment.new()
var _sky := ShaderMaterial.new()
var _shown := {}
var _constant := Palette.new("summer")
var _blend: Tween
var _omen := 0.0
var _omen_goal := 0.0
## How far the clouds have closed in, from 0 to 1, or -1 when the god isn't moving them.
var _clouds := -1.0
var _clouds_goal := 1.0
## How much of the sun is gone right now, while he gathers a cloud to strike.
var _shaded := 0.0
var _cloud_seconds := CLOUD_SECONDS
var _moment := 0.0


func _init() -> void:
	_sun.light_angular_distance = 0.0
	_sun.shadow_enabled = true
	_sun.shadow_blur = 2.2
	_sun.directional_shadow_max_distance = 170.0
	_sun.shadow_normal_bias = 4.0
	_sun.shadow_bias = 0.2
	_sun.directional_shadow_blend_splits = true
	add_child(_sun)
	_over.shadow_enabled = true
	_over.light_angular_distance = 28.0
	_over.shadow_blur = 1.0
	_over.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_over.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_over.shadow_normal_bias = 2.0
	_over.shadow_bias = 0.1
	_over.visible = false
	add_child(_over)

	_sky.shader = load("res://client/look/shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_environment.ssao_enabled = true
	_environment.ssao_radius = 1.3
	_environment.ssao_intensity = 4.0
	_environment.ssao_power = 1.4
	_environment.ssao_light_affect = 0.4
	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_environment.fog_depth_curve = 0.8
	_environment.fog_sky_affect = 0.0
	# Only lit windows are brighter than white, so only they get a halo.
	_environment.glow_enabled = true
	_environment.glow_hdr_threshold = 1.0
	_environment.glow_intensity = 0.7
	_environment.glow_bloom = 0.0
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	_sky.set_shader_parameter("omen_low", _constant.color("lamplight-light"))
	_sky.set_shader_parameter("omen_middle", _constant.color("clothes_warm-light"))
	_sky.set_shader_parameter("omen_high", _constant.color("clothes_cool-light"))
	var pale := _constant.color("snow").lerp(_constant.color("clothes_cool-light"), 0.38)
	lightning = Lightning.new(_sky, pale)
	add_child(lightning)
	_show_powers()


## Go to another look. It blends there, unless `at_once`.
func change(to_season: String, to_weather: String, to_time: String, at_once := false) -> void:
	season = to_season
	weather = to_weather
	time = to_time
	var target := look(season, weather, time)
	if _blend:
		_blend.kill()
	if at_once or _shown.is_empty():
		_show(target)
		return
	var from := _shown.duplicate()
	_blend = create_tween()
	_blend.tween_method(
		func(t: float) -> void: _show(blended(from, target, t)), 0.0, 1.0, BLEND_SECONDS
	)


## Everything that sets one season, weather and hour apart, as plain numbers and colours.
static func look(of_season: String, of_weather: String, of_time: String) -> Dictionary:
	var palette := Palette.new(of_season)
	var hour: Dictionary = BY_TIME[of_time]
	var sky: Dictionary = BY_WEATHER[of_weather]
	var tried: Dictionary = TRIED_ALWAYS.get(version, {})
	if not tried.is_empty():
		hour = hour.duplicate()
		hour["cool"] = minf(float(hour["cool"]) + float(tried["cool"]), 0.8)
		sky = sky.duplicate()
		sky["fade"] = float(sky["fade"]) * (1.0 - float(tried["kept"]))
	var found: Dictionary = BY_SEASON[of_season].duplicate()
	found.merge(palette.season_colors())
	var light := 1.0 - float(sky["gloom"])
	found["sun_height"] = hour["sun_height"]
	found["sun_turn"] = hour["sun_turn"]
	# Snow throws so much light back that it needs a little less of it.
	var snow_light := 1.0 - 0.14 * float(found["snow"])
	found["sun"] = float(hour["sun"]) * lerpf(1.0, light, 1.15) * snow_light
	# A lid of cloud takes the sun away, but it's bright itself, so light comes from everywhere.
	var from_clouds := 1.0 + 1.0 * float(sky["overcast"])
	found["shade"] = float(hour["shade"]) * lerpf(1.0, light, 0.62) * from_clouds
	# Clouds soften shadows until there are hardly any.
	found["shadow"] = float(hour["shadow"]) * (1.0 - 0.75 * float(sky["overcast"]))
	found["sky_tint"] = hour["sky_tint"]
	# Snow under the moon is pale, not blue paint: less tint, and a little darker.
	var moon_snow := float(hour["stars"]) * float(found["snow"])
	found["tint"] = float(hour["tint"]) * (1.0 - 0.55 * moon_snow)
	found["shade"] = float(found["shade"]) * (1.0 - 0.40 * moon_snow)
	found["sun"] = float(found["sun"]) * (1.0 - 0.22 * moon_snow)
	found["stars_behind"] = hour["stars"]
	found["stars"] = float(hour["stars"]) * (1.0 - float(sky["overcast"]))
	found["lamps"] = maxf(float(hour["lamps"]), float(sky["lamps"]))
	found["moonlit"] = float(hour["moonlit"]) + 0.05 * float(sky["gloom"])
	found["fade"] = sky["fade"]
	found["gloom"] = sky["gloom"]
	found["overcast"] = sky["overcast"]
	found["haze"] = sky["haze"]
	found["wind"] = sky["wind"]
	# In autumn some trees turn later than others.
	found["turning"] = 1.0 if of_season == "autumn" else 0.0
	# In winter it snows instead.
	var cold := float(found["snow"])
	found["rain"] = float(sky["rain"]) * (1.0 - cold)
	found["snowfall"] = float(sky["rain"]) * cold + 0.16 * cold
	found["petals"] = float(found["drift"]) * (1.0 - cold) * (1.0 + float(sky["wind"]))
	for key: String in ["sun", "above", "below", "sky", "tint"]:
		var color := palette.hour_color(of_time, key)
		var grey := color.get_luminance()
		if key != "sky":
			color = color.lerp(Color(grey, grey, grey), 0.45 * moon_snow)
		found["light_" + key] = color
	# Where the sun doesn't reach there's the light of a blue sky.
	var cool: Color = palette.color("clothes_cool").lerp(palette.color("rain"), 0.4)
	for key: String in ["light_above", "light_below"]:
		found[key] = (found[key] as Color).lerp(cool, hour["cool"])
	if of_time == "dusk":
		# On snow the shade is blue grey, not violet, and the last sun is gold.
		var blue := Palette.new(of_season).color("rain").lightened(0.38)
		found["light_above"] = (found["light_above"] as Color).lerp(blue, 0.62 * cold)
		var gold := palette.color("lamplight")
		found["light_sun"] = (found["light_sun"] as Color).lerp(gold, 0.42 * cold)
	if not tried.is_empty():
		_try(found, TRIED[version][of_time], tried, sky, snow_light)
	return found


static func _try(
	found: Dictionary, hour: Array, always: Dictionary, sky: Dictionary, snow_light: float
) -> void:
	found.merge(always)
	var cover: float = 0.0 if sky["overcast"] == 0.0 else 1.0
	var now: Array = []
	for i in 5:
		now.append(lerpf(hour[0][i], hour[1][i], cover))
	# A storm is darker than rain, but light and shade stay as far apart.
	var storm: float = clampf((float(sky["gloom"]) - 0.34) / 0.26, 0.0, 1.0)
	var light := snow_light * (1.0 - 0.30 * storm)
	found["sun_height"] = now[0]
	found["sun"] = now[1] * light
	found["over"] = now[2] * light
	found["shade"] = now[3] * light
	found["soft"] = now[4]
	found["shadow"] = 0.97
	found["far_from"] = lerpf(always["far_from"], float(always["far_from"]) * 0.8, storm)
	found["far_to"] = lerpf(always["far_to"], 0.62 * float(always["far_to"]), sky["haze"])


static func blended(from: Dictionary, to: Dictionary, t: float) -> Dictionary:
	var smooth := smoothstep(0.0, 1.0, t)
	var found := {}
	for key: String in to:
		found[key] = lerp(from[key], to[key], smooth)
	return found


## The first morning of the world: a low warm sun from the side, and the storm's dark clouds
## moving off over the sea.
static func after_the_storm() -> Dictionary:
	var palette := Palette.new("summer")
	var found := look("summer", "clear", "noon")
	var dusk := look("summer", "clear", "dusk")
	for key: String in ["light_sun", "light_above", "light_below"]:
		found[key] = (found[key] as Color).lerp(dusk[key], 0.40 if key == "light_sun" else 0.25)
	found["sun_height"] = 17.0
	found["sun_turn"] = 82.0
	found["sun"] = 1.36
	found["shade"] = 0.46
	# Pale gold where the sky meets the sea, and washed blue higher up.
	found["light_sky"] = palette.color("snow").lerp(palette.color("skin_1"), 0.75)
	found["sky_top"] = palette.color("clothes_cool").lerp(palette.color("snow"), 0.52)
	found["sky_tint"] = 1.0
	found["wind"] = 0.6
	found["lamps"] = 0.5
	found["storm_bank"] = 1.0
	return found


## Shows a look that isn't a season, a weather and an hour.
func show_only(now: Dictionary) -> void:
	if _blend:
		_blend.kill()
	_show(now)


## Strange lights in the sky. They come and go slowly, and need no weather and no hour of their own.
func show_omen(is_there: bool) -> void:
	_omen_goal = 1.0 if is_there else 0.0


## The god brings rain, snow or a storm: clouds close in from the horizon until they meet overhead.
## Call it when the look begins to change to the new weather, which should take about as long.
func gather(seconds := CLOUD_SECONDS) -> void:
	_cloud_seconds = seconds
	_clouds = 0.0
	_clouds_goal = 1.0


## The god clears the sky: the clouds open overhead and draw back to the horizon.
func part(seconds := CLOUD_SECONDS) -> void:
	_cloud_seconds = seconds
	_clouds = 1.0
	_clouds_goal = 0.0


## Holds one moment, for a picture: how much of the omen there is, and how far the clouds have
## closed in. Below 0 there's no hole in them, as in any other weather.
func hold(omen: float, clouds := -1.0) -> void:
	set_process(false)
	_omen = omen
	_clouds = clouds
	_show_powers()


func _process(delta: float) -> void:
	if _over.visible:
		var reach := _sun.directional_shadow_max_distance
		if _over.directional_shadow_max_distance != reach:
			_over.directional_shadow_max_distance = reach
	if _omen == _omen_goal and _clouds < 0.0 and _omen == 0.0:
		return
	_omen = move_toward(_omen, _omen_goal, delta / OMEN_SECONDS)
	if _clouds >= 0.0:
		_clouds = move_toward(_clouds, _clouds_goal, delta / _cloud_seconds)
		if _clouds == _clouds_goal:
			_clouds = -1.0
	_moment += delta
	_show_powers()


func _show_powers() -> void:
	var opening := WIDE_OPEN * pow(1.0 - _clouds, 1.3) if _clouds >= 0.0 else 0.0
	_sky.set_shader_parameter("omen", smoothstep(0.0, 1.0, _omen))
	_sky.set_shader_parameter("opening", opening)
	_sky.set_shader_parameter("moment", _moment)


## Takes a share of the sun away for a moment, from 0 to 1. What comes from the sky stays.
func shade(share: float) -> void:
	_shaded = clampf(share, 0.0, 1.0)
	if not _shown.is_empty():
		_sun.light_energy = _shown["sun"] * (1.0 - _shaded)


func toward_sun() -> Vector3:
	return _sun.basis.z


func _show(now: Dictionary) -> void:
	_shown = now
	var rain_color := _constant.color("rain")
	_sun.rotation_degrees = Vector3(-now["sun_height"], now["sun_turn"], 0.0)
	_sun.light_color = (now["light_sun"] as Color).lerp(
		rain_color.lightened(0.45), now["overcast"] * 0.7
	)
	_sun.light_energy = now["sun"] * (1.0 - _shaded)
	_sun.shadow_opacity = now["shadow"]
	# The moon's shadows are long and lie on open ground, so their edges have to be softer.
	_sun.shadow_blur = lerpf(2.2, 5.5, float(now["stars"]))
	var is_tried := now.has("over")
	_sun.light_angular_distance = now.get("soft", 0.0)
	if is_tried:
		_sun.shadow_blur = lerpf(1.1, 2.6, float(now["stars"]))
		_sun.light_color = (now["light_sun"] as Color).lerp(
			rain_color.lightened(0.55), now["overcast"] * 0.45
		)
	_over.visible = is_tried and now["over"] > 0.01
	_over.light_energy = now.get("over", 0.0)
	# From above, and a little from the brighter side of the sky.
	_over.rotation_degrees = Vector3(-74.0, now["sun_turn"], 0.0)

	var sky: Color = (now["sky"] as Color).lerp(now["light_sky"], now["sky_tint"])
	var dimmed := rain_color * (0.35 + 0.65 * (now["light_sky"] as Color).get_luminance())
	if now["sky_tint"] < 0.01:
		dimmed = rain_color.lightened(0.25)
	dimmed = dimmed.lerp(dimmed * 0.45, now["gloom"])
	sky = sky.lerp(dimmed, now["overcast"] * 0.95)
	# The ground lights things from below: warm earth, or blue snow.
	var below: Color = (now["light_below"] as Color).lerp(now["light_above"], now["snow"] * 0.7)
	var above: Color = (now["light_above"] as Color).lerp(
		rain_color.lightened(0.3), now["overcast"] * 0.45
	)
	_over.light_color = above.lerp(Color.WHITE, 0.25)
	_sky.set_shader_parameter("bright_side", 0.55 if is_tried else 0.0)
	_sky.set_shader_parameter("sky_color", sky)
	# Not when it snows, and rain alone has none.
	lightning.storm = smoothstep(0.35, 0.58, now["gloom"]) * (1.0 - now["snow"])
	# High up, a clear sky is a deeper blue, and violet at dusk.
	var top := sky * Color(0.62, 0.82, 0.95)
	var dusky: float = now["sky_tint"] * (1.0 - now["stars"]) * (1.0 - now["overcast"])
	top = top.lerp(now["light_above"], 0.85 * dusky)
	_sky.set_shader_parameter("top_color", now.get("sky_top", top))
	_sky.set_shader_parameter("top_height", 0.28 if now.has("sky_top") else 0.75)
	_sky.set_shader_parameter("glow_color", now["light_sun"])
	_sky.set_shader_parameter(
		"cloud_color", sky.lerp(now["light_sun"], 0.8 * (1.0 - now["stars"] * 0.85))
	)
	# The sky itself lights the shade, so it's what has to be dimmed: with the light coming from
	# there, Godot doesn't look at ambient_light_energy.
	_sky.set_shader_parameter("shade_strength", now["shade"])
	_sky.set_shader_parameter("shade_from_above", above)
	_sky.set_shader_parameter("shade_from_below", below)
	_sky.set_shader_parameter("sun_direction", _sun.basis.z)
	_sky.set_shader_parameter("overcast", now["overcast"])
	_sky.set_shader_parameter("stars", now["stars"])
	# What stands in a hole in the clouds.
	var open: Color = (now["sky"] as Color).lerp(now["light_sky"], now["sky_tint"])
	_sky.set_shader_parameter("open_sky", open)
	_sky.set_shader_parameter("open_stars", now.get("stars_behind", now["stars"]))
	_sky.set_shader_parameter("open_top", open * Color(0.62, 0.82, 0.95))
	_sky.set_shader_parameter("storm_bank", now.get("storm_bank", 0.0))
	_sky.set_shader_parameter("bank_color", rain_color.darkened(0.30))

	_environment.fog_light_color = sky
	_environment.fog_density = 0.86 + 0.1 * now["haze"]
	_environment.fog_depth_begin = lerpf(25.0, 14.0, now["haze"])
	_environment.fog_depth_end = lerpf(340.0, 170.0, now["haze"])
	_environment.fog_depth_curve = 1.15 if is_tried else 0.8
	if is_tried:
		# From high up everything is equally far away, and one veil over all of it is only grey.
		_environment.fog_depth_begin = now["far_from"]
		_environment.fog_depth_end = now["far_to"]
		_environment.fog_density = now["far_most"]
	_environment.ssao_radius = now.get("corner_reach", 1.3)
	_environment.ssao_intensity = now.get("corners", 4.0)
	_environment.adjustment_enabled = is_tried
	_environment.adjustment_saturation = now.get("full", 1.0)
	RenderingServer.global_shader_parameter_set("light_form", now.get("form", 0.66))
	RenderingServer.global_shader_parameter_set("light_hills", now.get("hills", 1.0))

	var day: Color = (now["light_sun"] as Color) * now["sun"] + above * now["shade"] * 0.5
	if is_tried:
		# What has no light of its own gets as much as the open ground.
		var open_light: float = float(now["over"]) + float(now["shade"]) * 0.5
		day = _sun.light_color * now["sun"] + above * open_light
	RenderingServer.global_shader_parameter_set("day_light", day)
	# What still water mirrors: the sky high up.
	RenderingServer.global_shader_parameter_set("sky_light", now.get("sky_top", top))
	RenderingServer.global_shader_parameter_set("snow_cover", now["snow"])
	RenderingServer.global_shader_parameter_set("snow_color", _constant.color("snow"))
	# The rain's grey and the hour's own colour, as one tint over everything.
	var fade: float = 1.0 - (1.0 - now["fade"]) * (1.0 - now["tint"])
	var rainy: float = now["fade"] / maxf(now["fade"] + now["tint"], 0.001)
	var tint: Color = (now["light_tint"] as Color).lerp(rain_color, rainy)
	RenderingServer.global_shader_parameter_set("weather_color", tint)
	RenderingServer.global_shader_parameter_set("weather_fade", fade)
	RenderingServer.global_shader_parameter_set("wet", now["rain"])
	RenderingServer.global_shader_parameter_set("lamps", now["lamps"])
	RenderingServer.global_shader_parameter_set("moonlit", now["moonlit"])
	RenderingServer.global_shader_parameter_set("bare", now["bare"])
	RenderingServer.global_shader_parameter_set("turning", now["turning"])
	RenderingServer.global_shader_parameter_set("wind", now["wind"])
	changed.emit(now)
