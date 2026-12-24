extends Node3D
## The look test (#323): one small scene that shows what god-world looks like.
##
## Keys 1 to 4 change the view, S the season, W the weather and T the time of day.
## Space steps through all of them. `-- --shots` saves the pictures in shots/ and
## prints the frame times, then quits. `--shots=people,winter` makes only those.

const SHOTS_ARG := "--shots"
## Measures one view in each of these looks, without saving pictures: `--times=village`.
const TIMES_ARG := "--times="
const TIMED_LOOKS: Array[String] = [
	"summer,clear,noon",
	"summer,storm,noon",
	"summer,clear,night",
	"autumn,storm,night",
	"winter,clear,noon",
	"winter,storm,night",
]
## With `--small-village`: everyone comes to the well, with lanterns. The pictures get the
## look's name too, like small_village_people_winter_dusk.
const EVENING_ARG := "--evening"
## The season, weather and time of day to start with, like `--look=winter,storm,night`.
const LOOK_ARG := "--look="
## Which house in models/ to show.
const HOUSE_ARG := "--house="
## Adds the rest of a village, to measure how fast it draws.
const VILLAGE_ARG := "--village"
## A small village round its well, in place of the house and its yard.
const SMALL_ARG := "--small-village"
## A big day in the small village: `--day=wedding`, `small_wedding`, `festival` or `funeral`. Its
## picture has the same name: `--day=festival --shots=festival`. `--day=gifts` is what the god
## sends, `--day=strike` his lightning, `--day=felling` trees that are cut, and `--day=after` the
## days after a wedding.
## `--day=farewell` is somebody old on their last evening, and with `--shots=farewell_page` every
## moment of it on one page.
const DAY_ARG := "--day="
const GIFTS := "res://gifts.json"
## Where he strikes, and which moment of it the picture holds: `--moment=0.6`, in seconds.
const STRUCK := Vector2(3.6, 5.2)
const MOMENT_ARG := "--moment="
## Makes the ground round the well roll, to see that everything still stands on it.
const ROLLING_ARG := "--rolling"
## Everything in one grey, to judge the shapes alone.
const CLAY_ARG := "--clay"
## Without the season, weather and hour in the corner.
const NO_SIGN_ARG := "--no-sign"
const SHOT_SIZE := Vector2i(1920, 1080)
const PATH_POINTS := 24
const FOOTPRINTS := 32
const SMOKE_PUFFS := 14
## Ground cover is drawn in squares this wide.
const COVER_SQUARE := 14.0
const TIMED_FRAMES := 400

## Where the camera stands, what it looks at, and how wide it sees.
const VIEWS := {
	"close": [Vector3(7.3, 2.9, 12.6), Vector3(0.1, 1.95, 0.6), 35.0],
	"above": [Vector3(-15.0, 25.0, 38.0), Vector3(0.0, 0.0, -1.0), 34.0],
	"low": [Vector3(3.9, 0.5, 10.4), Vector3(-0.3, 2.1, 0.0), 47.0],
	"people": [Vector3(1.5, 1.25, 10.6), Vector3(0.05, 0.95, 3.5), 34.0],
	"village": [Vector3(-26.0, 46.0, 46.0), Vector3(0.0, 0.0, -17.0), 46.0],
	"small_village": [Vector3(-8.5, 11.5, 22.5), Vector3(0.2, 0.9, -3.6), 43.0],
	"small_village_people": [Vector3(-3.2, 4.4, 14.2), Vector3(0.9, 0.9, 0.6), 44.0],
	"wedding": [Vector3(2.0, 3.3, 11.6), Vector3(-0.05, 1.15, 3.6), 40.0],
	"small_wedding": [Vector3(1.9, 2.7, 9.6), Vector3(-0.05, 1.1, 3.2), 40.0],
	"after": [Vector3(-10.5, 10.5, 15.5), Vector3(-1.6, 1.0, -4.4), 47.0],
	"garland": [Vector3(-5.2, 1.75, -2.2), Vector3(-6.0, 1.15, -6.6), 34.0],
	"gifts": [Vector3(-2.6, 3.3, 11.4), Vector3(0.35, 1.25, 3.4), 36.0],
	"felling": [Vector3(-5.0, 6.5, 21.0), Vector3(3.0, 1.2, 5.0), 52.0],
	"strike": [Vector3(-9.0, 6.5, 24.0), Vector3(1.5, 6.0, 2.0), 58.0],
	"festival": [Vector3(-5.6, 6.6, 15.4), Vector3(0.1, 0.9, 0.2), 45.0],
	"stars": [Vector3(1.5, 1.4, 11.5), Vector3(0.4, 5.6, 0.0), 58.0],
	"stars_pointed": [Vector3(1.5, 1.4, 11.5), Vector3(0.4, 5.6, 0.0), 58.0],
	"farewell": [Vector3(-9.3, 1.45, 15.6), Vector3(-9.7, 1.0, 11.4), 40.0],
	"farewell_up": [Vector3(-9.2, 1.5, 17.4), Vector3(-9.0, 4.3, 11.2), 66.0],
	"funeral": [Vector3(-7.7, 2.0, 7.7), Vector3(-9.25, 0.62, 12.2), 42.0],
}

## Where a funeral is held: a new grave with room round it, and how it's turned.
const GRAVE := Vector2(-9.4, 11.6)
const GRAVE_TURN := 20.0
const GROWER := Vector2(2.35, 4.5)
const WOODCUTTER := Vector2(-2.35, 4.35)
## The old tree that shades the front of the roof.
const BIG_TREE := Vector2(10.3, 4.9)
const NEAR_TREES: Array[Vector2] = [Vector2(-4.6, 0.6), BIG_TREE]

## Pictures put together on one page: how many across, and each one's view and look.
const SHEETS := {
	"seasons":
	[
		2,
		[
			["close", "spring,clear,noon"],
			["close", "summer,clear,noon"],
			["close", "autumn,clear,noon"],
			["close", "winter,clear,noon"],
		]
	],
	"weather":
	[
		2,
		[
			["close", "summer,rain,noon"],
			["close", "summer,storm,noon"],
			["close", "winter,storm,dusk"],
			["close", "autumn,rain,night"],
		]
	],
	"summer":
	[
		3,
		[
			["close", "summer,clear,noon"],
			["close", "summer,clear,dusk"],
			["close", "summer,clear,night"],
			["above", "summer,clear,noon"],
			["above", "summer,clear,dusk"],
			["above", "summer,clear,night"],
			["low", "summer,clear,noon"],
			["low", "summer,clear,dusk"],
			["low", "summer,clear,night"],
		]
	],
	"winter":
	[
		3,
		[
			["close", "winter,clear,noon"],
			["close", "winter,clear,dusk"],
			["close", "winter,clear,night"],
			["above", "winter,clear,noon"],
			["above", "winter,clear,dusk"],
			["above", "winter,clear,night"],
			["low", "winter,clear,noon"],
			["low", "winter,clear,dusk"],
			["low", "winter,clear,night"],
		]
	],
}

## Who stands in the yard: who, place, height and turn.
const YARD_PEOPLE := [
	[
		{
			"trade": "farmer",
			"pose": "hold",
			"hair": "hair_bun",
			"cut": "dress",
			"skin": 2,
			"hair_colour": "hair_2",
			"top": "clothes_cool",
			"family": "clothes_warm",
		},
		GROWER,
		0.0,
		18.0
	],
	[
		{
			"trade": "woodcutter",
			"with": "load",
			"pose": "carry",
			"skin": 4,
			"hair_colour": "hair_4",
			"beard": true,
			"top": "path",
			"family": "clothes_warm",
		},
		WOODCUTTER,
		0.0,
		30.0
	],
]
## What stands in the yard: model, place, turn and size.
const YARD := [
	["woodpile", Vector2(-3.25, 2.55), 62.0, 1.0],
	["chopping_block", Vector2(-3.55, 4.75), 20.0, 1.0],
	["barrel", Vector2(2.95, 2.55), 0.0, 1.0],
	["bench", Vector2(2.95, -1.0), 90.0, 1.0],
	["vegetables", Vector2(6.35, 0.45), 90.0, 1.25],
	["washing", Vector2(5.9, -4.3), 14.0, 1.0],
	["bush", Vector2(-2.75, 3.5), 0.0, 1.0],
	["bush", Vector2(2.75, -2.9), 80.0, 1.3],
	["bush", Vector2(-6.1, -0.6), 140.0, 1.5],
	["bush", Vector2(-5.6, 2.2), 200.0, 1.1],
	["bush", Vector2(8.7, -2.2), 30.0, 1.4],
]
## The garden's fence: the middle of each two metre piece, and its turn.
const FENCES := [
	[Vector2(5.35, 2.55), 0.0],
	[Vector2(7.35, 2.55), 0.0],
	[Vector2(5.35, -1.65), 180.0],
	[Vector2(7.35, -1.65), 180.0],
	[Vector2(8.35, 1.5), 90.0],
	[Vector2(8.35, -0.6), 90.0],
	[Vector2(4.35, -0.6), 270.0],
]
const BEDS: Array[Rect2] = [Rect2(4.9, -1.1, 2.9, 3.2)]

## The big village has this many homes, from the houses in models/, over and over.
const HOMES := 30
const VILLAGE_MIDDLE := Vector2(0.0, -18.0)
## Half the width and depth of the walls, for the shade at their foot.
const HALF := {
	"house": Vector2(2.3, 2.1),
	"storehouse": Vector2(2.2, 1.8),
	"workshop": Vector2(2.3, 2.3),
	"field": Vector2(4.0, 3.0),
}
const TREES: Array[String] = ["tree", "tree_02", "tree_03"]
## Small woods: the middle, how wide, how many trees, and the kind most of them are.
const WOODS := [
	[Vector2(-15.0, -13.0), 3.6, 6, "tree"],
	[Vector2(15.0, -20.0), 4.2, 7, "tree_03"],
	[Vector2(25.0, -2.0), 2.4, 3, "tree_02"],
	[Vector2(-28.0, 6.0), 4.0, 6, "tree_02"],
	[Vector2(2.0, -38.0), 6.0, 8, "tree_03"],
	[Vector2(-36.0, -28.0), 6.0, 8, "tree"],
	[Vector2(38.0, -32.0), 6.0, 8, "tree"],
	[Vector2(-9.0, 12.5), 1.2, 2, "tree_02"],
	[Vector2(20.0, 13.0), 3.0, 4, "tree"],
]

## What was asked for on the command line. Whoever builds this scene can ask for it instead.
var arguments := OS.get_cmdline_user_args()

var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _mood := Mood.new()
var _fall := WeatherFall.new()
var _ground := ShaderMaterial.new()
## Each kind of ground cover, and which number of the mood says how much of it shows.
var _cover := {}
var _lamps: Array[OmniLight3D] = []
## Who's there: what they look like, where they stand, which way they face, and their model.
var _villagers: Array[Dictionary] = []
var _dressed_for := ""
var _sign := Label.new()
var _smoke: ShaderMaterial
var _puff := SphereMesh.new()
var _models := ModelSet.new(_paints)
var _people := People.new(_models, _palette)
var _animals := Animals.new(_models, _palette)
var _placed: Array[Array] = []
## Every building but the first house: where, its turn, half its size.
var _buildings: Array[Array] = []
var _marks: GroundMap
var _small := false
var _evening := false
var _village := false
var _day := ""
var _farewell: FarewellShow
var _remembered: Remembered
var _name_tag: Label
var _rolling := false
var _camera := Camera3D.new()
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_day = _argument(DAY_ARG, "")
	_small = SMALL_ARG in arguments or _day != ""
	_rolling = ROLLING_ARG in arguments
	_evening = EVENING_ARG in arguments
	_village = VILLAGE_ARG in arguments
	_noise.seed = 7
	_noise.frequency = 0.012
	_noise.fractal_octaves = 2
	_paints.clay = CLAY_ARG in arguments
	_add_ground()
	if _small:
		_add_small_village()
	else:
		_add_yard()
	if _village:
		_add_village()
	if _marks:
		_marks.show_on(_ground)
	_add_cover()
	add_child(_fall)
	add_child(_mood)
	_mood.lightning.let(true)
	_mood.changed.connect(_on_mood_changed)
	var look := _argument(LOOK_ARG, "summer,clear,noon").split(",")
	_mood.change(look[0], look[1], look[2], true)
	add_child(_camera)
	_sign.position = Vector2(24.0, 18.0)
	_sign.add_theme_font_size_override("font_size", 26)
	_sign.add_theme_constant_override("outline_size", 8)
	_sign.add_theme_color_override("font_outline_color", _palette.color("eyes"))
	_sign.visible = NO_SIGN_ARG not in arguments
	add_child(_sign)
	_show_view("small_village" if _small else "close")
	print("look-test: scene ready")
	var wanted := PackedStringArray()
	var asked := false
	for argument in arguments:
		if argument.begins_with(SHOTS_ARG):
			# A village is a picture of its own: its houses stand in the other views' way.
			var all := "small_village,small_village_people" if _small else "village"
			if not (_small or _village):
				var views := VIEWS.keys() + SHEETS.keys()
				all = ",".join(
					views.filter(func(view: String) -> bool: return "village" not in view)
				)
			wanted = _argument(SHOTS_ARG + "=", all).split(",")
			asked = true
		asked = asked or argument.begins_with(TIMES_ARG)
	if asked:
		_take_shots(wanted)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var index := key.keycode - KEY_1
	if not key.pressed or key.echo:
		return
	if index >= 0 and index < VIEWS.size():
		_show_view(VIEWS.keys()[index])
	var season := _mood.season
	var weather := _mood.weather
	var time := _mood.time
	match key.keycode:
		KEY_S:
			season = _after(Mood.SEASONS, season)
		KEY_W:
			weather = _after(Mood.WEATHERS, weather)
		KEY_T:
			time = _after(Mood.TIMES, time)
		KEY_SPACE:
			time = _after(Mood.TIMES, time)
			if time == Mood.TIMES[0]:
				weather = _after(Mood.WEATHERS, weather)
				if weather == Mood.WEATHERS[0]:
					season = _after(Mood.SEASONS, season)
		_:
			return
	_mood.change(season, weather, time)


## Blends to another season, weather and hour.
func change_look(season: String, weather: String, time: String) -> void:
	_mood.change(season, weather, time)


func _after(all: Array[String], one: String) -> String:
	return all[(all.find(one) + 1) % all.size()]


## Recolours what the season changes, and shows the right plants, lamps and weather.
func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_paints.recolor()
	for key: String in ["grass", "near_hills", "far_hills"]:
		_ground.set_shader_parameter(key, _palette.color(key))
	var meadow := _palette.color("grass").lerp(_palette.color("green"), 0.42)
	_ground.set_shader_parameter("meadow", meadow)
	for kind: String in _cover:
		var share: float = (
			{"grass": now["tufts"], "tall_grass": now["tufts"], "fallen_leaf": now["litter"]}
			. get(kind, now["flowers"])
		)
		if kind in ["pebbles", "path_stone", "rock", "rock_02"]:
			share = 1.0
		for many: MultiMesh in _cover[kind]:
			many.visible_instance_count = roundi(many.instance_count * share)
	for lamp in _lamps:
		lamp.light_energy = float(lamp.get_meta("bright")) * float(now["lamps"])
		lamp.visible = lamp.light_energy > 0.01
	if _dressed_for != _mood.season + _mood.weather:
		_dressed_for = _mood.season + _mood.weather
		_villagers.map(_dress)
	_fall.show_look(now, _palette)
	if _remembered:
		_remembered.set_night(now["stars"])
	_sign.text = "%s, %s, %s" % [_mood.season, _mood.weather, _mood.time]


func _show_view(view: String) -> void:
	_camera.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
	_camera.fov = VIEWS[view][2]
	_camera.far = 900.0
	if _remembered:
		_point_at_a_star("pointed" in view)


## Level round the house, rolling farther out, then two rings of hills.
func _height_at(at: Vector2) -> float:
	var r := at.length()
	var level := 21.0 if _small else 9.0
	var roll := (
		_noise.get_noise_2d(at.x * 2.0, at.y * 2.0) * 2.6 * smoothstep(level, level + 25.0, r)
	)
	if _rolling:
		roll += (0.42 * sin(at.x * 0.62 + 0.8) * cos(at.y * 0.55)) * smoothstep(1.4, 4.0, r)
	var bumps := _noise.get_noise_2d(at.x * 9.0, at.y * 9.0) * 0.12 * smoothstep(4.0, 9.0, r)
	var near_lumps := 0.6 + _noise.get_noise_2d(at.x * 1.2 + 400.0, at.y * 1.2) * 1.2
	var far_lumps := 0.7 + _noise.get_noise_2d(at.x * 0.45 - 900.0, at.y * 0.45) * 1.3
	var near := smoothstep(34.0, 90.0, r) * (1.0 - smoothstep(95.0, 160.0, r)) * 10.0
	var far := smoothstep(110.0, 260.0, r) * 30.0
	return roll + bumps + near * near_lumps + far * far_lumps


func _add_yard() -> void:
	_add_house(_argument(HOUSE_ARG, "house"), Vector2.ZERO)
	for tree in NEAR_TREES:
		_place("old_oak" if tree == BIG_TREE else "tree", tree, 40.0)
	for spot: Array in _far_trees():
		_place(spot[0], spot[1], spot[3], spot[2])
	for thing: Array in YARD:
		_place(thing[0], thing[1], thing[2], thing[3])
	for person: Array in YARD_PEOPLE:
		_add_person(person[0], person[1], person[2], person[3])
	for fence: Array in FENCES:
		_only(_place("fence", fence[0], fence[1]), ["whole"])


func _add_ground() -> void:
	_ground.shader = load("res://shaders/ground.gdshader")
	# The small village has no house of its own in the middle, only marks.
	_ground.set_shader_parameter("house_half", Vector2(-9.0, -9.0) if _small else HALF["house"])
	_ground.set_shader_parameter("path_color", _palette.color("path"))
	_ground.set_shader_parameter("path_points", _path())
	if not _small:
		_ground.set_shader_parameter("footprints", _footprints())
	_add(self, Shapes.terrain(330.0, _height_at), _ground, Vector3.ZERO)


## Where the ground gets a soft dark patch: x, z and radius.
func _footprints() -> PackedVector3Array:
	var prints := PackedVector3Array()
	for thing: Array in YARD:
		var at: Vector2 = thing[1]
		if thing[0] not in ["vegetables", "washing"]:
			prints.append(Vector3(at.x, at.y, 0.55 * float(thing[3])))
	for person: Array in YARD_PEOPLE:
		prints.append(Vector3(person[1].x, person[1].y, 0.55))
	for at in NEAR_TREES:
		prints.append(Vector3(at.x, at.y, 1.3))
	prints.resize(FOOTPRINTS)
	return prints


## From the door, past the camera, and away over the first rise.
func _path() -> PackedVector2Array:
	var curve := Curve2D.new()
	if _small:
		# The road that leads out of the village.
		curve.add_point(Vector2(0.6, 2.4), Vector2.ZERO, Vector2(0.6, 2.4))
		curve.add_point(Vector2(5.0, 11.0), Vector2(-2.4, -2.6), Vector2(3.0, 3.4))
		curve.add_point(Vector2(22.0, 19.0), Vector2(-6.0, -1.0), Vector2(9.0, 1.6))
		curve.add_point(Vector2(48.0, 14.0), Vector2(-9.0, 5.0))
		return _sampled(curve)
	curve.add_point(Vector2(0.0, 2.4), Vector2.ZERO, Vector2(0.0, 1.8))
	curve.add_point(Vector2(1.6, 7.6), Vector2(-1.2, -1.6), Vector2(1.4, 1.9))
	curve.add_point(Vector2(0.4, 17.0), Vector2(2.4, -3.4), Vector2(-3.4, 5.0))
	curve.add_point(Vector2(-15.0, 27.0), Vector2(6.0, -1.0), Vector2(-9.0, 1.6))
	curve.add_point(Vector2(-40.0, 22.0), Vector2(9.0, 5.0))
	return _sampled(curve)


func _sampled(curve: Curve2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in PATH_POINTS:
		# Closer together near the house, where it's seen up close.
		var along := pow(float(i) / (PATH_POINTS - 1), 1.4)
		points.append(curve.sample_baked(curve.get_baked_length() * along, true))
	return points


func _place(name_of_model: String, at: Vector2, turn := 0.0, size := 1.0) -> Node3D:
	var spot := Vector3(at.x, _height_at(at), at.y)
	_placed.append([name_of_model, spot])
	return _models.place(self, name_of_model, spot, turn, size)


func _add_person(who: Dictionary, at: Vector2, up := 0.0, turn := 0.0) -> void:
	var spot := Vector3(at.x, _height_at(at) + up, at.y)
	_placed.append(["person", spot])
	_villagers.append({"who": who, "spot": spot, "turn": turn, "on_ground": up == 0.0})
	_dress(_villagers[-1])


## Puts somebody there in clothes for the season and the weather.
func _dress(one: Dictionary) -> void:
	if one.has("model"):
		(one["model"] as Node3D).queue_free()
	var who := _people.dressed(one["who"], _mood.season, _mood.weather)
	one["model"] = _people.place(self, who, one["spot"], one["turn"])
	if one["on_ground"]:
		_people.moves.stand_on(one["model"], _ground_at)


func _ground_at(x: float, z: float) -> float:
	return _height_at(Vector2(x, z))


## A house with smoke from its chimney and light from its lamps and windows.
func _add_house(name_of_model: String, at: Vector2, turn := 0.0) -> Node3D:
	var house := _place(name_of_model, at, turn)
	for spot in ModelSet.spots(house, "smoke"):
		_add_smoke(spot.global_position)
	var lights := ModelSet.spots(house, "light")
	for i in lights.size():
		_add_lamp(lights[i].global_position, 7.0 if i == 0 else 5.0, 1.5 if i == 0 else 1.0)
	return house


## Shows only these parts of a model, or all of them when there are none.
func _only(model: Node3D, parts: Array) -> void:
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		mesh.visible = parts.is_empty() or mesh.name.left(-5) in parts


## A building whose door faces the well, with shade and bare earth at its foot.
func _add_building(name_of_model: String, at: Vector2, well: Vector2, askew := 0.0) -> Node3D:
	var to_well := well - at
	var turn := rad_to_deg(atan2(to_well.x, to_well.y)) + askew
	var kind := name_of_model.rstrip("_0123456789")
	var made := _add_house(name_of_model, at, turn)
	_marks.building(at, turn, HALF[kind])
	_buildings.append([at, turn, HALF[kind]])
	return made


## Where people walk: from a door, along these places, a little crooked.
func _wear(from: Node3D, places: Array[Vector2], strength: float) -> void:
	var door := ModelSet.spots(from, "door")[0].global_position
	var start := Vector2(door.x, door.z)
	var ahead := from.global_basis.z
	var line: Array[Vector2] = [start, start + Vector2(ahead.x, ahead.z) * 1.4]
	line.append_array(places)
	var curve := Curve2D.new()
	for i in line.size():
		var along := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		var side := along.orthogonal().normalized() * sin(start.x * 3.0 + i * 2.1) * 0.5
		var bend := along * 0.17
		curve.add_point(line[i] + (side if i > 1 else Vector2.ZERO), -bend, bend)
	_marks.trail(curve.tessellate(3, 6.0), 1.15, strength)


## Whether a building or a trodden trail is in the way of a plant.
func _taken(at: Vector2) -> bool:
	if _marks == null:
		return false
	for home in _buildings:
		if GroundMap.off(at, home[0], home[1], home[2]) < 0.1:
			return true
	return _marks.worn_at(at) > 0.62


func _add_small_village() -> void:
	_marks = GroundMap.new(Vector2.ZERO, 64.0)
	var well := _add_house("well", Vector2.ZERO, 15.0)
	_marks.circle(Vector2.ZERO, 1.7, 4.2)
	var made: Array[Node3D] = []
	for thing: Array in SmallVillage.BUILDINGS:
		made.append(_add_building(thing[0], thing[1], Vector2.ZERO, thing[2]))
	for i in made.size():
		_wear(made[i], [Vector2.ZERO], 1.0)
		if i > 0:
			# And straight across to the neighbours, less often.
			var door := ModelSet.spots(made[i - 1], "door")[0].global_position
			var at := Vector2(door.x, door.z)
			_wear(made[i], [at * 0.86, at], 0.74)
	_buildings.append([SmallVillage.FIELD, 32.0, HALF["field"]])
	var winter := _argument(LOOK_ARG, "").begins_with("winter")
	for thing: Array in SmallVillage.THINGS:
		var made_thing := _place(thing[0], thing[1], thing[2])
		_only(made_thing, SmallVillage.WINTER.get(thing[0], thing[3]) if winter else thing[3])
		for home in _buildings:
			# What stands under a roof stays dry.
			if GroundMap.off(thing[1], home[0], home[1], home[2]) < 0.1 and thing[0] != "field":
				for mesh: MeshInstance3D in ModelSet.meshes(made_thing):
					mesh.set_instance_shader_parameter("catches_snow", 0.0)
	for at: Vector2 in SmallVillage.LANTERNS if _evening else []:
		var lantern := _place("lantern", at, at.x * 40.0)
		for mesh: MeshInstance3D in ModelSet.meshes(lantern):
			mesh.set_instance_shader_parameter("catches_snow", 0.0)
		# The light itself hangs higher, so it reaches faces and fades out softly.
		var light := ModelSet.spots(lantern, "light")[0].global_position
		_add_lamp(light + Vector3(0.0, 1.1, 0.0), 8.5, 0.62)
	if _day == "gifts":
		_add_gifts()
	if _day == "strike":
		_add_strike()
	if _day == "felling":
		var moment := float(_argument(MOMENT_ARG, "2.2"))
		FellingShow.add(self, _palette, _models, _height_at, moment)
	if _day in ["wedding", "small_wedding", "after"]:
		_add_flags(well, made)
	if _day == "stars":
		_add_stars()
	elif _day == "farewell":
		_add_farewell()
	elif _day not in ["", "gifts", "strike", "felling", "after"]:
		_add_day()
	else:
		for person: Array in SmallVillage.evening() if _evening else SmallVillage.PEOPLE:
			_add_person(person[0], person[1], person[2], person[3])
	for i in SmallVillage.ANIMALS.size() if not _evening else 2:
		var animal: Array = SmallVillage.ANIMALS[i]
		var here: Vector2 = animal[1]
		var spot := Vector3(here.x, _height_at(here), here.y)
		var model := _animals.place(self, animal[0], spot, animal[2])
		_animals.stand_on(model, animal[0]["kind"], _ground_at, animal[2])
	for spot: Array in _far_trees():
		var at: Vector2 = spot[1]
		var clear := at.length() > 14.5 and at.distance_to(SmallVillage.FIELD) > 6.5
		if clear and not (at.y > 9.0 and at.x < 8.0):
			_place(spot[0], at, spot[3], spot[2])


## A village that has lived for a long time, and those it remembers.
func _add_stars() -> void:
	_remembered = Remembered.new(_palette)
	add_child(_remembered)
	_remembered.set_night(1.0 if _mood.time == "night" else 0.0)
	_name_tag = Label.new()
	_name_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_tag.add_theme_font_size_override("font_size", 24)
	_name_tag.add_theme_constant_override("outline_size", 8)
	_name_tag.add_theme_color_override("font_outline_color", _palette.color("eyes"))
	_camera.add_child(_name_tag)
	var trades := Remembered.TRADES.keys() + ["", ""]
	var dead := []
	for i in 44:
		var one := {"id": "villager_%d" % i, "trade": trades[i * 5 % trades.size()], "age": 60}
		if i % 9 == 4:
			one["age"] = 8
		if i % 3 == 1:
			one["partner"] = "villager_%d" % (i - 1)
		one["is_their_day"] = i == 39
		dead.append(one)
	if _day == "farewell":
		dead.append(FarewellShow.star(_remembered))
	_remembered.show_dead(dead)


## An old man on a bench by himself, and two who come by and see it.
func _add_farewell() -> void:
	_place("bench", GRAVE, -14.0)
	_add_stars()
	_farewell = FarewellShow.new(_people, _palette, _camera, _remembered)
	add_child(_farewell)
	_farewell.position = Vector3(GRAVE.x, _height_at(GRAVE), GRAVE.y)


## As the app would do it: the lines of the group under the mouse, and the name below it.
func _point_at_a_star(is_pointing: bool) -> void:
	var whose := _remembered.at(_camera, Vector2(487.0, 320.0)) if is_pointing else ""
	_remembered.point_at(whose)
	_name_tag.visible = whose != ""
	if whose:
		_name_tag.text = "Hanne Fenn, farmer\nspring of year 1 to autumn of year 62"
		_name_tag.reset_size()
		_name_tag.position = (
			_remembered.under(_camera, whose) - Vector2(_name_tag.size.x / 2.0, 0.0)
		)


## Everyone in the village at a wedding, a festival or a funeral.
func _add_day() -> void:
	var days := BigDays.new(_models)
	var at := GRAVE if _day == "funeral" else Vector2.ZERO
	var turn := GRAVE_TURN if _day == "funeral" else 0.0
	var middle := Vector3(at.x, _height_at(at), at.y)
	if _day == "funeral":
		_marks.circle(at, 0.9, 1.7)
	var feast := days.put_up(self, _day, middle, _ground_at, turn)
	for one: Dictionary in days.data[_day]["people"]:
		if one.has("spot"):
			var spot := days.spot(feast, one["spot"][0], one["spot"][1])
			var there: Vector3 = feast.transform * (spot[0] as Vector3)
			var beside := Vector2(there.x, there.z)
			_add_person(one["who"], beside, there.y - _height_at(beside), spot[1] + turn)
		else:
			var there := feast.transform * Vector3(one["at"][0], 0.0, one["at"][1])
			_add_person(one["who"], Vector2(there.x, there.z), 0.0, one["turn"] + turn)
	for lamp: Array in days.data[_day].get("lamps", []):
		_add_lamp(feast.transform * Vector3(lamp[0], lamp[2], lamp[1]), 7.0, 0.7)


## Flags from house to house, and the garlands of couples who've been married for a while.
func _add_flags(well: Node3D, made: Array[Node3D]) -> void:
	var in_the_way: Array[AABB] = []
	for thing: Node3D in made:
		in_the_way.append(thing.global_transform * ModelSet.box(thing))
	var flags := WeddingFlags.new(_models, well, made, in_the_way, _ground_at, ["blue", "yellow"])
	add_child(flags)
	flags.show_share(1.0)
	for i in SmallVillage.MARRIED.size():
		WeddingFlags.garland(_models, made[SmallVillage.MARRIED[i][0]], SmallVillage.MARRIED[i][1])


## Gifts from the god by the well: one open, one just down, one still in the air, and people who
## look up. In a window that's one moment, held.
func _add_gifts() -> void:
	var gifts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GIFTS))
	for one: Dictionary in gifts["gifts"]:
		var at := Vector2(one["at"][0], one["at"][1])
		var gift := _models.place(
			self, one["model"], Vector3(at.x, _height_at(at), at.y), one["turn"]
		)
		BigDays.show_only(gift, one["parts"])
		if one.has("seconds"):
			var landing := Landing.new(_palette)
			gift.add_child(landing)
			landing.stop_at(one["seconds"])
	for one: Dictionary in gifts["people"]:
		_add_person(one["who"], Vector2(one["at"][0], one["at"][1]), 0.0, one["turn"])


## His lightning, right after it has hit, beside the well.
func _add_strike() -> void:
	var bolt := Bolt.new(_palette, _mood, "look test")
	bolt.position = Vector3(STRUCK.x, _height_at(STRUCK), STRUCK.y)
	add_child(bolt)
	bolt.stop_at(Bolt.BEFORE + float(_argument(MOMENT_ARG, "0.1")))


## The value of a `--name=value` argument.
func _argument(name_part: String, fallback: String) -> String:
	for argument in arguments:
		if argument.begins_with(name_part):
			return argument.trim_prefix(name_part)
	return fallback


## Grass, flowers and stones: thousands of small things, drawn a kind and a square of
## ground at a time, so what's far away or behind the camera costs nothing.
func _add_cover() -> void:
	var fences: Array[Vector2] = []
	for fence: Array in FENCES:
		fences.append(fence[0])
	var scatter := Scatter.new(_path(), _height_at, [] as Array[Rect2] if _small else BEDS, _taken)
	if _small:
		scatter.fill([], [], _buildings)
	else:
		scatter.fill(NEAR_TREES, fences, _buildings)
	for kind: String in scatter.spots:
		var mesh := _models.shared_mesh(kind)
		var squares := {}
		for spot: Transform3D in scatter.spots[kind]:
			var square := Vector2i(
				(spot.origin / COVER_SQUARE).floor().x, (spot.origin / COVER_SQUARE).floor().z
			)
			squares.get_or_add(square, []).append(spot)
		_cover[kind] = []
		for square: Vector2i in squares:
			_cover[kind].append(_add_many(kind, mesh, squares[square]))


func _add_many(kind: String, mesh: Mesh, places: Array) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	if kind in ["grass", "clover", "fallen_leaf"]:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visibility_range_end = 70.0
	instance.set_instance_shader_parameter("catches_snow", 0.5 if kind == "path_stone" else 1.0)
	instance.set_instance_shader_parameter("sways", ModelSet.sway(kind))
	instance.set_instance_shader_parameter("late", 0.55 if kind == "bush" else 0.0)
	add_child(instance)
	return many


func _add_lamp(at: Vector3, reach: float, bright: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.2
	lamp.light_color = _palette.color("lamplight").lerp(_palette.color("dusk"), 0.25)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 60.0
	lamp.set_meta("bright", bright)
	add_child(lamp)
	_lamps.append(lamp)


## Soft puffs that rise from a chimney. The shader moves them.
func _add_smoke(at: Vector3) -> void:
	if _smoke == null:
		_smoke = ShaderMaterial.new()
		_smoke.shader = load("res://shaders/smoke.gdshader")
		var grey := _palette.color("snow").lerp(_palette.color("wall_shaded"), 0.24)
		_smoke.set_shader_parameter("smoke_color", grey)
		_puff.radius = 0.2
		_puff.height = 0.36
		_puff.radial_segments = 16
		_puff.rings = 8
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _puff
	many.instance_count = SMOKE_PUFFS
	for i in SMOKE_PUFFS:
		many.set_instance_transform(i, Transform3D.IDENTITY)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	instance.material_override = _smoke
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-7.0, -1.0, -3.0), Vector3(9.0, 6.0, 5.0))
	instance.set_instance_shader_parameter("start", fposmod(at.x * 0.37 + at.z * 0.21, 1.0))
	add_child(instance)


## A village for measuring: thirty homes round a well, thirty people and two hundred trees.
func _add_village() -> void:
	var houses: Array[String] = ["house"]
	while ResourceLoader.exists("res://models/house_%02d.glb" % (houses.size() + 1)):
		houses.append("house_%02d" % (houses.size() + 1))
	print("village: %d different houses" % houses.size())
	var random := RandomNumberGenerator.new()
	random.seed = 4
	_marks = GroundMap.new(VILLAGE_MIDDLE, 90.0)
	_add_house("well", VILLAGE_MIDDLE, 20.0)
	_marks.circle(VILLAGE_MIDDLE, 2.2, 5.6)
	var homes: Array[Vector2] = [Vector2.ZERO]
	for ring: Array in [[12.5, 6], [22.0, 11], [32.0, 18]]:
		for i in int(ring[1]):
			var angle := (
				TAU * (i + random.randf_range(-0.12, 0.12)) / float(ring[1]) + float(ring[0])
			)
			var home := VILLAGE_MIDDLE + Vector2.from_angle(angle) * float(ring[0])
			if home.length() > 10.0 and homes.size() < HOMES:
				homes.append(home)
	for i in range(1, homes.size()):
		var at := homes[i]
		var house := _add_building(
			houses[i % houses.size()], at, VILLAGE_MIDDLE, random.randf_range(-14, 14)
		)
		_wear(house, _way_in(at, homes), 1.0)
		var beside := at + Vector2.from_angle(random.randf() * TAU) * 4.4
		_add_person(_people.someone(random), beside, 0.0, random.randf() * 360.0)
		_place(
			["barrel", "woodpile", "bench"][i % 3],
			at + Vector2.from_angle(random.randf() * TAU) * 3.9
		)
	var planted := 0
	while planted < 230:
		var at := Vector2(random.randf_range(-62.0, 62.0), random.randf_range(-95.0, 14.0))
		var clear := at.distance_to(VILLAGE_MIDDLE) > 8.5
		for home in homes:
			clear = clear and at.distance_to(home) > 6.0
		if clear and absf(at.x) + absf(at.y - 8.0) > 14.0:
			_place(
				TREES[random.randi() % TREES.size()],
				at,
				random.randf() * 360.0,
				random.randf_range(0.7, 1.15)
			)
			planted += 1


## The way to the well from a house: past the side of the next house in, if there's one.
func _way_in(from: Vector2, homes: Array[Vector2]) -> Array[Vector2]:
	var way: Array[Vector2] = [VILLAGE_MIDDLE]
	var best := from.distance_to(VILLAGE_MIDDLE)
	for home in homes:
		var out := home - VILLAGE_MIDDLE
		var nearer := out.length() < from.distance_to(VILLAGE_MIDDLE) - 5.0
		if nearer and home != Vector2.ZERO and from.distance_to(home) < best:
			best = from.distance_to(home)
			var side := out.normalized().orthogonal()
			side *= signf(side.dot(from - home) + 0.001)
			var past: Array[Vector2] = [home + side * 4.2, home * 0.55 + VILLAGE_MIDDLE * 0.45]
			past.append(VILLAGE_MIDDLE)
			way = past
	return way


## Small woods and single trees, in different shapes, sizes and turns: model, place, size.
func _far_trees() -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = 12
	var found := []
	for wood: Array in WOODS:
		for i in int(wood[2]):
			var off := Vector2(random.randfn(), random.randfn()) * float(wood[1])
			var kind: String = (
				wood[3] if random.randf() < 0.6 else TREES[random.randi() % TREES.size()]
			)
			found.append(
				[kind, wood[0] + off, random.randf_range(0.65, 1.15), random.randf() * 360.0]
			)
	return found


func _add(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


## Draws into a viewport of its own, so the pictures are the same size on any screen.
func _take_shots(wanted: PackedStringArray) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := SubViewport.new()
	viewport.size = SHOT_SIZE
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	_camera.reparent(viewport)
	get_viewport().disable_3d = true
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	_camera.make_current()
	var timed := _argument(TIMES_ARG, "")
	if timed:
		for look in TIMED_LOOKS:
			await _shoot(timed, look)
			await _time(viewport, "%s, %s" % [timed, look])
		_count_in_view()
	for view: String in VIEWS:
		if view not in wanted:
			continue
		await _shoot(view, _argument(LOOK_ARG, "summer,clear,noon"))
		var named := view + ("_%s_%s" % [_mood.season, _mood.time] if _evening else "")
		_save(viewport.get_texture().get_image(), named)
		await _time(viewport, view)
	if "farewell_page" in wanted:
		var pictures: Array[Image] = []
		for moment: Array in FarewellShow.MOMENTS:
			await _shoot(moment[0], "summer,clear," + moment[2])
			await _farewell.show_at(moment[1])
			pictures.append(viewport.get_texture().get_image())
		_save(FarewellShow.page(pictures, SHOT_SIZE / 2), "farewell")
	for sheet: String in SHEETS:
		if sheet not in wanted:
			continue
		var columns: int = SHEETS[sheet][0]
		var pictures: Array = SHEETS[sheet][1]
		var small := SHOT_SIZE / 2
		var rows := ceili(float(pictures.size()) / columns)
		var page := Image.create_empty(small.x * columns, small.y * rows, false, Image.FORMAT_RGB8)
		for i in pictures.size():
			await _shoot(pictures[i][0], pictures[i][1])
			var picture := viewport.get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			picture.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
			var place := Vector2i(i % columns, i / columns) * small
			page.blit_rect(picture, Rect2i(Vector2i.ZERO, small), place)
		_save(page, sheet)
	get_tree().quit()


func _shoot(view: String, look: String) -> void:
	var parts := look.split(",")
	_mood.change(parts[0], parts[1], parts[2], true)
	_show_view(view)
	for i in 14:
		await RenderingServer.frame_post_draw


## How many houses, people and trees the camera really sees, by where they stand.
func _count_in_view() -> void:
	var seen := {"houses": 0, "people": 0, "trees": 0}
	for thing in _placed:
		if not _camera.is_position_in_frustum(thing[1]):
			continue
		var kind: String = thing[0]
		if kind.begins_with("house"):
			seen["houses"] += 1
		elif kind == "person":
			seen["people"] += 1
		elif kind.begins_with("tree") or kind == "old_oak":
			seen["trees"] += 1
	print("in view: %s" % seen)


func _save(picture: Image, name_of_file: String) -> void:
	picture.save_jpg(ProjectSettings.globalize_path("res://shots/%s.jpg" % name_of_file), 0.85)


func _time(viewport: SubViewport, view: String) -> void:
	var gpu := 0.0
	var started := Time.get_ticks_usec()
	for i in TIMED_FRAMES:
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport.get_viewport_rid())
	var frame := (Time.get_ticks_usec() - started) / 1000.0 / TIMED_FRAMES
	var triangles := viewport.get_render_info(
		Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	var numbers := [view, frame, gpu / TIMED_FRAMES, triangles / 1000]
	print("%s: %.2f ms a frame, %.2f ms on the GPU, %dk triangles" % numbers)
