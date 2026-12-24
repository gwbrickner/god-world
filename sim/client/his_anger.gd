extends Node3D
## What one sees when he punishes somebody (#725): his lightning, a warning, hail on a field, a tool
## that breaks, a roof that's torn open, and a home that he has turned away from. The sim says what
## and where, with `look` on the news and two words on a home.

const Crowd := preload("res://client/crowd.gd")
const Daylight := preload("res://client/daylight.gd")
const FlyingBits := preload("res://client/flying_bits.gd")
const HisLightning := preload("res://client/his_lightning.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Ray := preload("res://client/look/ray.gd")
const Sounds := preload("res://client/sounds.gd")
const TornRoof := preload("res://client/look/torn_roof.gd")
const ViewModel := preload("res://client/view_model.gd")
const Yard := preload("res://client/yard.gd")

const WARNING := "warning"
const HAIL := "hail"
const BROKEN_TOOL := "broken_tool"
const TORN_ROOF := "torn_roof"
## What happened so many game minutes ago isn't shown happening any more.
const LATE := 3
const SAME_SPOT := 0.6

## Whoever stands so near looks up when somebody is warned, for so many seconds.
const HEARS := 9.0
const LOOKS_UP := 4.0
const LIGHT := 5.0
const LIGHT_WIDE := 1.5
## How many grains, how long they come down, from how high, how fast, and how long they lie there,
## in game minutes.
const GRAINS := 320
const HAIL_FALLS := 7.0
const CLOUD := 11.0
const HAIL_SPEED := 9.0
const GRAIN := 0.045
const MELTS_IN := 90
const HOPS := 0.4  # so far on when they bounce, in metres
## The broken tool lies there so long, in game minutes, and so far in front of their feet.
const LIES := 60
const AHEAD := 0.55
const FLINCH_NEAR := 5.0
## A gust takes so much straw off a roof.
const STRAW := 46
const STRAW_FLIES := 6.0
## They pull a cloth over the hole after so many game minutes.
const COVERED_AFTER := 240
const TILES_FROM := "renaissance"
## He turns away slowly: all of it shows after so many game minutes, and it goes as slowly. Then
## lamps have so much less light, the house is so much darker, and flowers stand so high.
const TURNS_IN := 720.0
const LESS_LAMP := 0.55
const DARKER := 0.17
const HANGING := 0.55
const FLOWER_BOX := "flowers"

var lightning := HisLightning.new()

var _heard := 0
var _visit := -1
var _world := ""
var _tick := -1
var _known := {}  # what's been shown, as "look tick x z"
var _rays: Array[Array] = []  # [Ray, who, seconds]
var _lying: Array[Array] = []  # [what lies there, since when, for how long]
var _torn: Dictionary[String, Node3D] = {}  # house -> the hole in its roof
var _torn_at: Dictionary[String, int] = {}  # house -> when, if the app heard of it
var _away: Dictionary[String, float] = {}  # home -> how much one sees of it, from 0 to 1
var _model: ViewModel
var _crowd: Crowd
var _library: ModelLibrary


func _init() -> void:
	add_child(lightning)


## Once a frame, before the crowd.
func go(
	delta: float,
	model: ViewModel,
	crowd: Crowd,
	daylight: Daylight,
	library: ModelLibrary,
	sounds: Sounds,
	camera: Camera3D,
	shapes: Dictionary
) -> void:
	lightning.go(delta, model, crowd, daylight, library.materials(), sounds, camera)
	if library.people() == null:
		return  # without the models there's nothing to show
	_model = model
	_crowd = crowd
	_library = library
	var is_new := _visit != model.visit
	if is_new:
		_visit = model.visit
		_heard = 0
	if _world != model.world_id:
		_world = model.world_id
		_forget()
	for entry: Dictionary in model.happenings.slice(_heard):
		if "x" in entry:
			_show(entry, sounds, shapes)
	_heard = model.happenings.size()
	_go_on(delta)
	if _tick != model.tick or is_new:
		_show_roofs(shapes)
		_turn_away(shapes, is_new or model.is_fast())
		_tick = model.tick


func _forget() -> void:
	for one: Array in _rays + _lying:
		one[0].queue_free()
	_rays.clear()
	_lying.clear()
	_known.clear()
	_torn.clear()  # they're gone with the houses
	_torn_at.clear()
	_away.clear()


func _show(entry: Dictionary, sounds: Sounds, shapes: Dictionary) -> void:
	var look: String = entry.get("look", "")
	var tick := int(entry["tick"])
	var key := "%s %d %s %s" % [look, tick, entry["x"], entry["z"]]
	if key in _known:
		return
	_known[key] = true
	var since := _model.tick - tick
	var is_now := since <= LATE and not _model.is_fast()
	var at := Vector2(entry["x"], entry["z"])
	var spot := _model.on_ground(at)
	var who: String = "" if not entry.get("villager_ids") else entry["villager_ids"][0]
	if who in _crowd.bodies and look in [WARNING, BROKEN_TOOL]:
		spot = _crowd.bodies[who].position  # the app may have them a step farther on
	var place := _place_at(at)
	var shape := shapes.get(place.get("id", "")) as Node3D
	if look == WARNING and is_now:
		_warn(spot, who)
	elif look == HAIL and since < MELTS_IN and shape != null:
		_hail(tick, place, shape, is_now)
		if is_now:
			sounds.play_at("hail", spot)
	elif look == BROKEN_TOOL and since < LIES:
		_break_tool(spot, who, tick)
		if is_now:
			_crowd.flinch_at(spot, FLINCH_NEAR)
			sounds.play_at("tool_breaks", spot)
	elif look == TORN_ROOF and shape != null:
		_torn_at[place["id"]] = tick
		if is_now:
			_blow_straw(shape)
			sounds.play_at("gust", spot)


func _place_at(at: Vector2) -> Dictionary:
	for place: Dictionary in _model.places:
		if Vector2(place["x"], place["z"]).distance_to(at) < SAME_SPOT:
			return place
	return {}


## They hear his voice: soft light falls on them, and they look up.
func _warn(spot: Vector3, who: String) -> void:
	var ray := Ray.new(_library.materials().palette, LIGHT_WIDE)
	ray.position = spot
	add_child(ray)
	_rays.append([ray, who, 0.0])
	_crowd.look_up_at(spot, HEARS, LOOKS_UP)


func _hail(tick: int, field: Dictionary, shape: Node3D, is_falling: bool) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([tick, field["id"]])
	var room := Vector2(field.get("w", 6), field.get("d", 6)) / 2.0 - Vector2.ONE * HOPS
	var bits: Array[FlyingBits.Bit] = []
	for i in GRAINS:
		var bit := FlyingBits.Bit.new()
		var x := luck.randf_range(-room.x, room.x)
		var off := Vector3(x, 0.0, luck.randf_range(-room.y, room.y))
		var lands := shape.position + off.rotated(Vector3.UP, shape.rotation.y)
		bit.ground = _model.hills.height_at(lands.x, lands.z) + GRAIN
		bit.push = Vector3(luck.randf_range(-1.0, -0.4), -HAIL_SPEED, luck.randf_range(-0.2, 0.2))
		# It comes from the side where the wind does, so that it falls on the field.
		bit.from = Vector3(lands.x - bit.push.x, bit.ground + CLOUD, lands.z - bit.push.z)
		bit.starts = luck.randf_range(0.0, HAIL_FALLS)
		bit.size = luck.randf_range(0.6, 1.3)
		bits.append(bit)
	var grain := SphereMesh.new()
	grain.radius = GRAIN
	grain.height = GRAIN * 1.7
	grain.radial_segments = 6
	grain.rings = 3
	var white := _library.materials().palette.color("snow")
	var hail := FlyingBits.new(grain, _painted(white, white), bits, HAIL_FALLS + 3.0)
	hail.bounces = 0.18
	add_child(hail)
	if not is_falling:
		hail.skip()
	_lying.append([hail, tick, MELTS_IN])


func _break_tool(spot: Vector3, who: String, tick: int) -> void:
	var turn: float = _crowd.bodies[who].rotation.y if who in _crowd.bodies else 0.0
	var at := spot + Vector3(sin(turn), 0.0, cos(turn)) * AHEAD
	at.y = _model.hills.height_at(at.x, at.z)
	var tool := _library.model_set().place(self, BROKEN_TOOL, at, rad_to_deg(turn) + 35.0)
	for mesh: MeshInstance3D in ModelSet.meshes(tool):
		mesh.set_instance_shader_parameter("follows_land", 1.0)
	_lying.append([tool, tick, LIES])


func _blow_straw(house: Node3D) -> void:
	var hole := TornRoof.place_on(house)
	if hole == TornRoof.NONE:
		return
	var from := (house.transform * hole).origin
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(from)
	var bits: Array[FlyingBits.Bit] = []
	for i in STRAW:
		var bit := FlyingBits.Bit.new()
		bit.from = from + Vector3(luck.randf_range(-0.5, 0.5), 0.1, luck.randf_range(-0.5, 0.5))
		bit.push = Vector3(luck.randf_range(-7.0, -2.5), luck.randf_range(1.0, 3.0), 0.0)
		bit.push.z = luck.randf_range(-2.0, 2.0)
		bit.ground = _model.hills.height_at(from.x - 3.0, from.z) + 0.02
		bit.starts = luck.randf_range(0.0, 0.7)
		bits.append(bit)
	var stalk := BoxMesh.new()
	stalk.size = Vector3(0.34, 0.014, 0.022)
	var palette := _library.materials().palette
	var paint := _painted(palette.color("path"), palette.color("path-light"))
	var straw := FlyingBits.new(stalk, paint, bits, STRAW_FLIES)
	straw.slows = 1.3
	straw.falls = 2.2
	add_child(straw)
	_lying.append([straw, _model.tick, LATE])


static func _painted(one: Color, other: Color) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://client/look/shaders/wood_face.gdshader")
	paint.set_shader_parameter("wood", one)
	paint.set_shader_parameter("heart", other)
	return paint


## The light follows whoever it's for, hail melts, and somebody clears the tool away.
func _go_on(delta: float) -> void:
	for one: Array in _rays.duplicate():
		one[2] += delta
		var share: float = one[2] / LIGHT
		one[0].strong = smoothstep(0.0, 0.2, share) * (1.0 - smoothstep(0.6, 1.0, share))
		if one[1] in _crowd.bodies:
			one[0].position = _crowd.bodies[one[1]].position
		if share >= 1.0 or _model.is_fast():
			one[0].queue_free()
			_rays.erase(one)
	for one: Array in _lying.duplicate():
		var share: float = 1.0 - (_model.tick - one[1]) / float(one[2])
		var bits := one[0] as FlyingBits
		var is_flying := bits != null and not bits.is_over() and not _model.is_fast()
		if share <= 0.0 and not is_flying:
			one[0].queue_free()
			_lying.erase(one)
		elif bits != null and one[2] == MELTS_IN:
			bits.show_share(minf(share * 1.6, 1.0))


## A hole for as long as the sim says so, and a cloth over it after some hours, or right away if
## the app didn't hear when it was torn.
func _show_roofs(shapes: Dictionary) -> void:
	for id: String in _torn.keys():
		if not is_instance_valid(_torn[id]) or _torn[id].is_queued_for_deletion():
			_torn.erase(id)  # the house itself was drawn anew
		elif not _model.homes.get(id, {}).get("torn", false):
			_torn[id].queue_free()
			_torn.erase(id)
			_torn_at.erase(id)
	for id: String in _model.homes:
		var house := shapes.get(id) as PlacedModel
		if house == null or not _model.homes[id].get("torn", false):
			continue
		var is_tiled := _is_tiled(id)
		if id not in _torn:
			var hole := TornRoof.put_on(_library.model_set(), house, is_tiled)
			if hole == null:
				continue
			_torn[id] = hole
		var is_covered: bool = _model.tick - _torn_at.get(id, -COVERED_AFTER) >= COVERED_AFTER
		TornRoof.show(_torn[id], is_tiled, is_covered)


func _is_tiled(id: String) -> bool:
	return _model.places.any(
		func(place: Dictionary) -> bool:
			return place["id"] == id and place.get("era", "") == TILES_FROM
	)


func _turn_away(shapes: Dictionary, at_once: bool) -> void:
	var step := 1.0 if at_once else maxf(_model.tick - _tick, 0.0) / TURNS_IN
	for id: String in _model.homes:
		var goal := float(_model.homes[id].get("turned_away", false))
		if goal == 0.0 and id not in _away:
			continue
		_away[id] = move_toward(_away.get(id, 0.0), goal, step)
		var house := shapes.get(id) as PlacedModel
		if house != null:
			_shade(house, _away[id])
		if _away[id] == 0.0:
			_away.erase(id)


## No cloud and no sign: a little less light, a lower lamp, and flowers that hang their heads.
static func _shade(house: PlacedModel, share: float) -> void:
	house.lamp_share = 1.0 - LESS_LAMP * share
	var high := lerpf(1.0, HANGING, share)
	for mesh: MeshInstance3D in ModelSet.meshes(house):
		mesh.set_instance_shader_parameter("shaded", DARKER * share)
		if mesh.name.begins_with(FLOWER_BOX):
			mesh.scale.y = high
			mesh.position.y = mesh.get_aabb().position.y * (1.0 - high)
	var yard := house.get_node_or_null(Yard.YARD)
	for thing: Node3D in yard.get_children() if yard != null else []:
		if thing.has_meta(Yard.FLOWER):
			thing.scale.y = thing.scale.x * high
