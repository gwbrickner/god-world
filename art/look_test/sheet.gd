extends Node3D
## A contact sheet: models side by side with their names, and a villager for scale.
##   godot --path art/look_test res://sheet.tscn -- --sheet=buildings
## saves shots/sheet_buildings.jpg and quits. Without the argument it shows the first one.

const SHEET_ARG := "--sheet="
const LOOK_ARG := "--look="
const PICTURE := Vector2i(1920, 1080)
const WAIT_FRAMES := 16

## Each picture: its size in tiles (across, down), then its tiles. A tile has a title, where
## the camera stands and looks, and its things: model, place, turn, and the parts to show
## (all of them when it's empty). Or it's a villager: who, place and turn, as People has it.
## Last come how steeply the camera looks down, and the level of detail.
const SHEETS := {
	"buildings":
	[
		3,
		[
			["storehouse", 13.0, 1.7, [["storehouse", Vector2.ZERO, 0.0, []]]],
			[
				"workshop",
				13.0,
				1.7,
				[
					["workshop", Vector2.ZERO, 0.0, []],
					["anvil", Vector2(0.10, 0.35), 0.0, []],
					["workbench", Vector2(1.5, -0.95), 0.0, []],
					["grindstone", Vector2(1.45, 1.2), 90.0, []],
				]
			],
			["bakery", 13.6, 1.7, [["bakery", Vector2.ZERO, 0.0, []]]],
			["drying_rack", 7.4, 0.9, [["drying_rack", Vector2.ZERO, 0.0, []]]],
			["clay_jars", 5.6, 0.5, [["clay_jars", Vector2.ZERO, 0.0, []]]],
			["hand_mill", 7.6, 0.9, [["hand_mill", Vector2.ZERO, 0.0, []]], 20.0],
			[
				"cart_shelter",
				8.2,
				0.9,
				[
					["cart_shelter", Vector2.ZERO, 0.0, []],
					["cart", Vector2(0.0, -0.05), -90.0, ["body", "goods_1", "goods_2", "goods_3"]],
				],
				20.0
			],
			["cart_shelter, empty", 8.2, 0.9, [["cart_shelter", Vector2.ZERO, 0.0, []]], 20.0],
			[
				"animal_pen (posts)",
				13.0,
				0.4,
				[["animal_pen", Vector2.ZERO, 0.0, ["ground", "posts"]]]
			],
			[
				"animal_pen",
				13.0,
				0.4,
				[["animal_pen", Vector2.ZERO, 0.0, ["ground", "posts", "fence", "shelter"]]]
			],
			[
				"animal_pen (broken)",
				13.0,
				0.4,
				[["animal_pen", Vector2.ZERO, 0.0, ["ground", "broken", "shelter"]]]
			],
			[
				"anvil, grindstone, workbench",
				5.6,
				0.4,
				[
					["anvil", Vector2(-1.1, 0.0), 0.0, []],
					["grindstone", Vector2(-0.1, 0.0), 40.0, []],
					["workbench", Vector2(1.3, 0.0), 0.0, []],
				]
			],
			["bakery from above", 24.0, 0.5, [["bakery", Vector2.ZERO, 0.0, []]], 48.0],
		]
	],
	"places":
	[
		3,
		[
			["well", 6.6, 1.1, [["well", Vector2.ZERO, 0.0, []]]],
			["well from behind", 6.6, 1.1, [["well", Vector2.ZERO, 180.0, []]]],
			["well from above", 9.0, 0.9, [["well", Vector2.ZERO, 0.0, []]], 48.0],
		]
	],
	"houses":
	[
		4,
		[
			["house", 14.0, 1.8, [["house", Vector2.ZERO, 0.0, []]]],
			["house_02", 14.0, 1.8, [["house_02", Vector2.ZERO, 0.0, []]]],
			["house_03", 14.0, 1.8, [["house_03", Vector2.ZERO, 0.0, []]]],
			["house_04", 14.0, 1.8, [["house_04", Vector2.ZERO, 0.0, []]]],
			["house_05", 14.0, 1.8, [["house_05", Vector2.ZERO, 0.0, []]]],
			["house_06", 14.0, 1.8, [["house_06", Vector2.ZERO, 0.0, []]]],
			["house_07", 14.0, 1.8, [["house_07", Vector2.ZERO, 0.0, []]]],
			["house_08", 14.0, 1.8, [["house_08", Vector2.ZERO, 0.0, []]]],
			["house_02 from above", 24.0, 0.5, [["house_02", Vector2.ZERO, 0.0, []]], 48.0],
			["house_03 from above", 24.0, 0.5, [["house_03", Vector2.ZERO, 0.0, []]], 48.0],
			["house_04 from above", 24.0, 0.5, [["house_04", Vector2.ZERO, 0.0, []]], 48.0],
			["house_04, the dormer", 9.0, 3.0, [["house_04", Vector2.ZERO, -50.0, []]], 24.0],
		]
	],
	"land":
	[
		4,
		[
			[
				"field: cleared ground",
				15.0,
				0.2,
				[["field", Vector2.ZERO, 0.0, ["cleared ground"]]],
				30.0
			],
			[
				"field: planted",
				15.0,
				0.2,
				[["field", Vector2.ZERO, 0.0, ["fence", "turned soil", "planted"]]],
				30.0
			],
			[
				"field: growing",
				15.0,
				0.2,
				[["field", Vector2.ZERO, 0.0, ["fence", "turned soil", "growing"]]],
				30.0
			],
			[
				"field: ripe",
				15.0,
				0.2,
				[["field", Vector2.ZERO, 0.0, ["fence", "turned soil", "ripe"]]],
				30.0
			],
			[
				"house: cleared ground",
				14.0,
				1.5,
				[
					["building_site", Vector2.ZERO, 0.0, ["ground", "materials"]],
				]
			],
			[
				"house: foundation",
				14.0,
				1.5,
				[
					["building_site", Vector2.ZERO, 0.0, ["ground", "materials"]],
					["house_03", Vector2.ZERO, 0.0, ["foundation"]],
				]
			],
			[
				"house: walls",
				14.0,
				1.5,
				[
					["building_site", Vector2.ZERO, 0.0, ["ground", "materials"]],
					["house_03", Vector2.ZERO, 0.0, ["foundation", "walls"]],
				]
			],
			["house: done", 14.0, 1.5, [["house_03", Vector2.ZERO, 0.0, []]]],
		]
	],
}

## More sheets, written the same way.
const FILES: Array[String] = [
	"res://sheet_ages.json",
	"res://sheet_rebuild.json",
	"res://sheet_leaves.json",
	"res://sheet_people.json",
	"res://sheet_places.json",
	"res://sheet_worn_well.json",
	"res://sheet_cloak.json",
	"res://sheet_town.json",
	"res://sheet_finery.json",
	"res://sheet_animals.json",
	"res://sheet_animal_moves.json",
	"res://sheet_scaffold.json",
	"res://sheet_shore.json",
	"res://sheet_items.json",
	"res://sheet_moves.json",
	"res://sheet_gestures.json",
	"res://sheet_fire.json",
	"res://sheet_weather.json",
	"res://sheet_big_days.json",
	"res://sheet_gifts.json",
	"res://sheet_ground.json",
	"res://sheet_homes.json",
	"res://sheet_goods.json",
]

var _sheets := _all_sheets()
var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _models := ModelSet.new(_paints)
var _people := People.new(_models, _palette)
var _animals := Animals.new(_models, _palette)
var _mood := Mood.new()
var _ground := ShaderMaterial.new()
var _stage := Node3D.new()
var _camera := Camera3D.new()


static func _all_sheets() -> Dictionary:
	var all := SHEETS.duplicate()
	for file in FILES:
		all.merge(JSON.parse_string(FileAccess.get_file_as_string(file)))
	return all


func _ready() -> void:
	add_child(_mood)
	_mood.changed.connect(_on_mood_changed)
	add_child(_stage)
	_ground.shader = load("res://shaders/ground.gdshader")
	var nowhere := PackedVector2Array()
	nowhere.resize(24)
	nowhere.fill(Vector2(900.0, 900.0))
	_ground.set_shader_parameter("path_points", nowhere)
	_ground.set_shader_parameter("path_color", _palette.color("path"))
	_ground.set_shader_parameter("house_half", Vector2(-9.0, -9.0))
	var ground := MeshInstance3D.new()
	ground.mesh = Shapes.terrain(330.0, func(_at: Vector2) -> float: return 0.0)
	ground.material_override = _ground
	add_child(ground)
	var look := _argument(LOOK_ARG, "summer,clear,noon").split(",")
	_mood.change(look[0], look[1], look[2], true)
	var wanted := _argument(SHEET_ARG, "")
	if DisplayServer.get_name() == "headless":
		# Without a graphics card it still loads every model on every sheet.
		add_child(_camera)
		for sheet: String in _sheets:
			for tile: Array in _sheets[sheet][1]:
				_show_tile(tile)
		print("sheet: ready")
	elif wanted in _sheets:
		_take(wanted)
	else:
		add_child(_camera)
		_show_tile(_sheets.values()[0][1][0])


func look_is_dark() -> bool:
	return _argument(LOOK_ARG, "").ends_with("night")


func _argument(name_part: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(name_part):
			return argument.trim_prefix(name_part)
	return fallback


func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_paints.recolor()
	for key: String in ["grass", "near_hills", "far_hills"]:
		_ground.set_shader_parameter(key, _palette.color(key))
	_ground.set_shader_parameter("meadow", _palette.color("grass"))


## One moment of a blessing, of a healing, or of a gift that lands.
func _show_effect(thing: Dictionary, spot: Vector3) -> void:
	if thing["effect"] == "landing":
		var gift := _models.place(_stage, thing["model"], spot)
		BigDays.show_only(gift, ["closed"])
		var landing := Landing.new(_palette)
		gift.add_child(landing)
		landing.stop_at(thing["seconds"])
		return
	if thing["effect"] == "healing":
		var healing := Healing.new(_palette, thing["high"])
		_stage.add_child(healing)
		healing.position = spot
		healing.stop_at(thing["seconds"])
		return
	var size: Array = thing["size"]
	if thing["effect"] == "glimmer":
		var glimmer := Glimmer.new(_palette, Vector3(size[0], size[1], size[2]))
		_stage.add_child(glimmer)
		glimmer.position = spot
		glimmer._process(Glimmer.FADES)
		return
	var blessing := Blessing.new(_palette, Vector3(size[0], size[1], size[2]))
	_stage.add_child(blessing)
	blessing.position = spot
	blessing.stop_at(thing["seconds"])


func _show_tile(tile: Array) -> void:
	for old in _stage.get_children():
		_stage.remove_child(old)
		old.free()
	var level := "_lod%d" % (tile[5] if tile.size() > 5 else 0)
	var crowd := false
	for thing: Variant in tile[3]:
		var model: Node3D
		var parts := []
		if thing is Dictionary:
			crowd = not thing.has("scaffold")
			var at: Array = thing.get("at", [0.0, 0.0])
			var spot := Vector3(at[0], thing.get("up", 0.0), at[1])
			if thing.has("scaffold"):
				# Round a model that already stands there.
				var about: Node3D = _stage.get_child(-1)
				model = Scaffolding.put(
					_models, about, _box_of(thing), thing["scaffold"], thing["upper"]
				)
			elif thing.has("pair"):
				model = _pair(thing, spot)
			elif thing.has("string"):
				var string: Array = thing["string"]
				var ends: Array[Vector3] = []
				for end: Array in string.slice(1, 3):
					ends.append(Vector3(end[0], end[1], end[2]))
				model = BigDays.hang(_models, _stage, string[0], ends[0], ends[1], string[3])
			elif thing.has("effect"):
				_show_effect(thing, spot)
				continue
			elif thing.has("garland"):
				crowd = false
				model = _models.place(_stage, thing["garland"][0], spot, thing["turn"])
				WeddingFlags.garland(_models, model, thing["garland"][1])
			elif thing.has("worn_well"):
				model = _models.place(_stage, "well", spot, thing["turn"])
				var worn := WornWell.new(_models, model)
				model.add_child(worn)
				worn.show_years(thing["worn_well"][0])
				var signs := range(int(thing["worn_well"][1]))
				worn.show_signs(
					signs.map(func(i: int) -> String: return "wedding" if i % 5 == 3 else "birth")
				)
			elif thing.has("banner"):
				model = BigDays.banner(_models, _stage, thing["banner"], spot)
			elif thing.has("animal"):
				model = _animals.place(_stage, thing["animal"], spot, thing["turn"])
			else:
				var who: Dictionary = thing["who"]
				if thing.has("for"):
					who = _people.dressed(who, thing["for"][0], thing["for"][1])
				model = _people.place(_stage, who, spot, thing["turn"])
		else:
			var at := Vector2(thing[1][0], thing[1][1])
			# What hangs on a wall says how high.
			var up: float = thing[4] if thing.size() > 4 else 0.0
			model = _models.place(_stage, thing[0], Vector3(at.x, up, at.y), thing[2])
			parts = thing[3]
			if thing[0] in ["open_fire", "campfire"]:
				var fire := Fire.new(_palette, Fire.CAMP if thing[0] == "campfire" else 1.0)
				fire.bright = 2.2 if look_is_dark() else 1.0
				model.add_child(fire)
				fire.show_state(parts[-1])
				parts = []
		for mesh: MeshInstance3D in ModelSet.meshes(model):
			# This one level, however far the camera stands.
			mesh.visibility_range_begin = 0.0
			mesh.visibility_range_end = 0.0
			var part := mesh.name.left(-5)
			var wanted: bool = parts.is_empty() or part in parts
			mesh.visible = mesh.visible and wanted and mesh.name.ends_with(level)
	var far: float = tile[1]
	if not crowd:
		_people.place(_stage, {"trade": "farmer"}, Vector3(-far * 0.21, 0.0, far * 0.245), 20.0)
	var height := deg_to_rad(tile[4] if tile.size() > 4 else 13.0)
	var middle := Vector3(0.0, tile[2], 0.0)
	var out := Vector3(sin(0.42) * cos(height), sin(height), cos(0.42) * cos(height))
	_camera.look_at_from_position(middle + out * far, middle)
	_camera.fov = 34.0


func _take(sheet: String) -> void:
	var across: int = _sheets[sheet][0]
	var tiles: Array = _sheets[sheet][1]
	var down := ceili(float(tiles.size()) / across)
	var small := Vector2i(PICTURE.x / across, PICTURE.x * 10 / 16 / across)
	var viewport := SubViewport.new()
	viewport.size = small * 2
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	viewport.add_child(_camera)
	_camera.make_current()
	var title := Label.new()
	title.position = Vector2(24.0, 12.0)
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_constant_override("outline_size", 14)
	title.add_theme_color_override("font_outline_color", _palette.color("eyes"))
	viewport.add_child(title)
	var page := Image.create_empty(small.x * across, small.y * down, false, Image.FORMAT_RGB8)
	for i in tiles.size():
		_show_tile(tiles[i])
		title.text = tiles[i][0]
		for frame in WAIT_FRAMES:
			await RenderingServer.frame_post_draw
		var picture := viewport.get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		picture.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
		page.blit_rect(
			picture, Rect2i(Vector2i.ZERO, small), Vector2i(i % across, i / across) * small
		)
	page.save_jpg(ProjectSettings.globalize_path("res://shots/sheet_%s.jpg" % sheet), 0.85)
	get_tree().quit()


## Two people who make a gesture together, as far apart as they should be for it.
func _pair(thing: Dictionary, spot: Vector3) -> Node3D:
	var both := Node3D.new()
	_stage.add_child(both)
	both.position = spot
	both.rotation_degrees.y = thing["turn"]
	var models: Array[Node3D] = []
	for i in 2:
		models.append(_people.place(both, thing["pair"][i], Vector3(0.0, 0.0, i * 0.5)))
	var places := _people.gestures.places(thing["gesture"], models[0], models[1])
	for i in 2:
		models[i].position = places[i][0]
		models[i].rotation_degrees.y = places[i][1]
	for i in 2:
		var word: String = thing["gesture"] if i == 0 else thing.get("answers", thing["gesture"])
		var body: String = thing["pair"][i].get("size", "adult")
		_people.gestures.play(models[i], word, body, models[1 - i], thing["gesture_at"])
	return both


## All of a building, also the parts that aren't there yet.
func _box_of(thing: Dictionary) -> AABB:
	var whole := _models.place(self, thing["about"], Vector3.ZERO)
	var box := ModelSet.box(whole)
	whole.free()
	return box
