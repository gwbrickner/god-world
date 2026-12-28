extends Node3D
## Draws what the view model knows: a flat island, a model for each place that has one, a
## simple shape for the others, and a capsule for each villager. The shapes and colors are
## placeholders until there's a model.

const Alive := preload("res://client/alive.gd")
const Bench := preload("res://client/bench.gd")
const BigDays := preload("res://client/big_days.gd")
const Creatures := preload("res://client/creatures.gd")
const Crowd := preload("res://client/crowd.gd")
const Daylight := preload("res://client/daylight.gd")
const Fireside := preload("res://client/fireside.gd")
const Forest := preload("res://client/forest.gd")
const FlyCamera := preload("res://client/fly_camera.gd")
const Gifts := preload("res://client/gifts.gd")
const GodLooks := preload("res://client/god_looks.gd")
const Growing := preload("res://client/look/growing.gd")
const Hills := preload("res://client/hills.gd")
const LastEvening := preload("res://client/last_evening.gd")
const HisAnger := preload("res://client/his_anger.gd")
const DepositCrews := preload("res://client/deposit_crews.gd")
const HandMill := preload("res://client/hand_mill.gd")
const HandCart := preload("res://client/hand_cart.gd")
const HouseYears := preload("res://client/house_years.gd")
const Music := preload("res://client/music.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Names := preload("res://client/names.gd")
const OldWell := preload("res://client/old_well.gd")
const People := preload("res://client/people.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const Plants := preload("res://client/plants.gd")
const PowerAim := preload("res://client/power_aim.gd")
const Shipwreck := preload("res://client/shipwreck.gd")
const Sounds := preload("res://client/sounds.gd")
const SiteWords := preload("res://client/site_words.gd")
const SiteWorks := preload("res://client/site_works.gd")
const StandIns := preload("res://client/stand_ins.gd")
const Stars := preload("res://client/stars.gd")
const Stocks := preload("res://client/stocks.gd")
const Surroundings := preload("res://client/surroundings.gd")
const Viewpoint := preload("res://client/viewpoint.gd")
const ViewModel := preload("res://client/view_model.gd")
const Workplaces := preload("res://client/workplaces.gd")
const Water := preload("res://client/look/water.gd")

const STONE := Color("b8b8b0")
## How far he can point, and in what steps it's looked for, in metres.
const POINTS_TO := 500.0
const POINTS_STEP := 0.6
## What's at least this high hides what lies behind it.
const HIDES_FROM := 1.6
const CROWN := 1.6  # half of how wide a tree is
const GRAVE := Vector3(0.6, ViewModel.GRAVE_HEIGHT, 0.2)

## How far away shadows are drawn, in metres, for a camera at these two heights.
const SHADOWS_NEAR := 80.0
const SHADOWS_FAR := 240.0
const LOW_CAMERA := 14.0
const HIGH_CAMERA := 50.0
const PEN := "pen"
const SAND := "sand"

## Whoever stands behind a place is hidden. Its box reaches out as far as the roof, but at the
## wall one can still be seen.
const EAVES := 0.7
## Nothing grows this close to a building site, in front of a door, on a grave, or where the
## ground is more worn than this.
const SITE_ROOM := 0.6
const DOOR_ROOM := Vector2(1.5, 1.6)
const TRUNK := 0.25  # of a single tree, in metres
const WALLS := "walls"
const FLOWER_BOX := "flowers"
const FLOWERS_FROM := 0.06
const GRAVE_ROOM := Vector2(1.3, 2.2)
const WORN_MOST := 0.4
const HEAD := 0.9
const SKY_FROM := 0.15  # how steeply up one looks, as a share of straight up
const HILL_STEPS := 16

## What's drawn, by place id: a PlacedModel, or a MeshInstance3D without one.
## The first child is always the label.
var place_shapes: Dictionary[String, Node3D] = {}
var project_shapes: Dictionary[String, Node3D] = {}
var grave_shapes: Dictionary[String, Node3D] = {}

## Everybody who's drawn, by villager id.
var bodies: Dictionary[String, Node3D]:
	get:
		return _crowd.bodies

## For the god's powers: what he points at, and what he gave.
var aim := PowerAim.new()
## Nobody has a name over their head in a picture.
var is_being_photographed := false
var gifts := Gifts.new()

var viewpoint: Viewpoint

var _god_looks := GodLooks.new()
var _music := Music.new()
var _big_days := BigDays.new()
var _house_years := HouseYears.new()
var _stocks := Stocks.new()
var _creatures := Creatures.new()
var _sounds := Sounds.new(place_shapes, [_creatures.beasts, _creatures.roamers.beasts])

var _crowd: Crowd
var _daylight: Daylight
var _plants: Plants
var _planted := []  # what the plants were told last
var _planted_world := []
var _model: ViewModel
var _camera := FlyCamera.new()
var _library := ModelLibrary.new()
var _ground: MeshInstance3D
var _shipwreck := Shipwreck.new()
var _bench := Bench.new()
var _anger := HisAnger.new()
var _knows_solids := false
var _mill := HandMill.new()
var _deposit_crews := DepositCrews.new()
var _cart := HandCart.new()
var _fireside := Fireside.new()
var _last_evening := LastEvening.new()
var _old_well := OldWell.new()
var _stars := Stars.new()
var _surroundings: Surroundings
var _land: ImageTexture  # the heights, for the shaders
var _alive: Alive
var _drawn_places := {}  # place id -> its entry in world_static
var _drawn_landings := []
var _drawn_static_version := 0
var _built_visit := -1
var _drawn_snapshot_version := 0
var _drawn_hills_version := 0
var _drawn_settled := 0
var _drawn_worn_version := -1
var _drawn_projects := []
var _drawn_graves := []


func _init(model: ViewModel) -> void:
	_model = model
	_crowd = Crowd.new(model, _library)
	_surroundings = Surroundings.new(model, _library, place_shapes)
	_daylight = Daylight.new(model)
	_daylight.use_materials(_library.materials())
	_daylight.changed.connect(_on_light_changed)
	_alive = Alive.new(model.hills)
	_alive.use_library(_library)
	_god_looks.use_library(_library)
	_big_days.use_library(_library)
	_stars.use_library(_library)
	_last_evening.use_library(_library)
	_creatures.use_library(_library)
	_plants = Plants.new(model.hills)
	_plants.settled.connect(func() -> void: _alive.settle(_plants))
	_plants.trees_changed.connect(func() -> void: _drawn_worn_version = -1)
	_plants.trees_changed.connect(func() -> void: _knows_solids = false)


func _ready() -> void:
	gifts.fell.connect(react_to)
	_camera.ground = _model.hills.height_at
	_big_days.in_the_way = _boxes_for_flags
	_camera.under = _under
	viewpoint = Viewpoint.new(_camera, _model, _high_boxes, _all_trees, _plants.trees_at)
	for node: Node in [
		aim,
		gifts,
		_shipwreck,
		_stars,
		_god_looks,
		_big_days,
		_last_evening,
		_surroundings,
		_creatures,
		_daylight,
		_plants,
		_camera,
		_crowd,
		_alive,
		_anger,
		_sounds,
		_music,
		_cart
	]:
		add_child(node)


func _process(delta: float) -> void:
	var has_new_places := _drawn_static_version != _model.static_version
	if has_new_places:
		_drawn_static_version = _model.static_version
		if _model.hills.is_flat():
			_build_ground()
		_build_places()
	if _drawn_projects != _model.projects:
		_drawn_projects = _model.projects
		_draw_projects()
		_lay_floors()
	elif has_new_places:
		_lay_floors()  # before the land is drawn, so that it's only drawn once
	if _drawn_hills_version != _model.hills.version:
		_drawn_hills_version = _model.hills.version
		_build_ground()
		for shapes: Dictionary in [place_shapes, project_shapes, grave_shapes]:
			for shape: Node3D in shapes.values():
				_stand_on_ground(shape)
	elif _model.hills.go(delta) or _drawn_settled != _model.hills.settled:  # at once in fast speed
		_follow_land()
	if _drawn_worn_version != _model.worn.version or has_new_places:
		_mark_ground()
	var graves := People.graves_with_a_stone(_model)
	if _drawn_graves != graves:
		_drawn_graves = graves
		_draw_graves()
	if _drawn_snapshot_version != _model.snapshot_version or has_new_places:
		_drawn_snapshot_version = _model.snapshot_version
		_show_states()
		_show_flower_boxes()
	gifts.show_gifts(_model, _library)
	_god_looks.show_all(_model, _shape_of, box_of)
	_plant()
	viewpoint.arrive()
	_camera.stay_inside()
	_plants.follow(_camera)
	_plants.go_wild(_model, _camera, bodies, place_shapes, _alive.tide.drop())
	fit_shadows(_daylight.sun(), _camera.position.y)
	_old_well.go(_model, place_shapes, _library)
	_big_days.sea_is_down = _alive.tide.drop()
	_crowd.sea_is_down = _alive.tide.drop()
	_big_days.go(_model, _crowd, place_shapes)
	_surroundings.make_room(_big_days.covers)
	_last_evening.go(delta, _model, _crowd, place_shapes, _surroundings.square, _stars, _camera)
	var campfire := _campfire()
	_bench.is_needed = _last_evening.needs_the_bench() or campfire != null
	_bench.go(_model, _crowd, _surroundings.square)
	var around: Variant = _fireside.go(_model, campfire)
	if around != null:
		_crowd.sit_down(around)
	_anger.go(delta, _model, _crowd, _daylight, _library, _sounds, _camera, place_shapes)
	_tell_solids()
	_mill.go(delta, _model, _crowd, place_shapes)
	_deposit_crews.go(delta, _model, _crowd, place_shapes)
	_crowd.draw(delta, _camera, place_shapes.merged(project_shapes), _model.graves)
	_cart.go(delta, _model, place_shapes, bodies, _library)
	_stocks.go(_model, place_shapes, _library, _crowd.awaits)
	_alive.puddles = _daylight.puddles
	var people := _crowd.seen_at()
	_creatures.bodies = bodies
	_creatures.go(delta, _model, _camera, place_shapes, people)
	_alive.go(delta, _model, _daylight.look, people, _crowd.sizes())
	_music.go(delta, _model)
	_sounds.go(delta, _model, _daylight.look, _camera.position, bodies, _plants.trees_at)
	if is_inside_tree():
		var is_on_panel := get_viewport().gui_get_hovered_control() != null
		var mouse := (
			Vector2.INF
			if is_on_panel or is_being_photographed
			else get_viewport().get_mouse_position()
		)
		show_names(mouse)
		gifts.show_names(mouse, _camera)
		_stars.go(_model, _camera, mouse if _is_sky_at(mouse) else Vector2.INF)


## What people walk around: the well, what stands on the square, and every trunk.
func _tell_solids() -> void:
	if _knows_solids:
		return
	_knows_solids = true
	var found := _surroundings.solids()
	for shape: Node3D in place_shapes.values():
		if shape is Forest:
			var trees := (shape as Forest).trees()
			for number in trees:
				found.append([trees[number], (shape as Forest).trunk(number)])
	for tree in _plants.trees_at():
		found.append([tree, TRUNK])
	_crowd.solids.set_all(found)


func _high_boxes() -> Array[AABB]:
	var found: Array[AABB] = []
	for shape: Node3D in place_shapes.values() + project_shapes.values():
		if shape is not Forest and box_of(shape).size.y > HIDES_FROM:
			found.append(box_of(shape))
	return found


## What a string of flags has to go around: everything high, and the trees with their crowns.
func _boxes_for_flags() -> Array[AABB]:
	var found := _high_boxes()
	for tree: Vector2 in _all_trees():
		var foot := _model.on_ground(tree)
		found.append(AABB(foot - Vector3(CROWN, 0.0, CROWN), Vector3(CROWN, 3.0, CROWN) * 2.0))
	return found


func _all_trees() -> Array:
	var found: Array = _plants.trees_at()
	for shape: Node3D in place_shapes.values():
		if shape is Forest:
			found.append_array((shape as Forest).trees().values())
	return found


## What's under a point on the screen, for the wheel: a building, the ground, or Vector3.INF.
func _under(screen_position: Vector2) -> Vector3:
	var from := _camera.project_ray_origin(screen_position)
	var way := _camera.project_ray_normal(screen_position)
	var place := place_at(screen_position)
	var ground := _ground_on(from, way)
	if not place.is_empty():
		var hit: Vector3 = (
			box_of(place_shapes.get(place, project_shapes.get(place))).intersects_ray(from, way)
		)
		if not ground.is_finite() or from.distance_to(hit) < from.distance_to(ground):
			return hit
	return ground


## Close by, shadows have to reach people's feet, so they're drawn for a small part of the
## island. From high up they reach far, and nobody sees how fine they are. It goes in steps, or
## they'd crawl while the camera rises.
static func fit_shadows(sun: DirectionalLight3D, height: float) -> void:
	var share := snappedf(
		clampf((height - LOW_CAMERA) / (HIGH_CAMERA - LOW_CAMERA), 0.0, 1.0), 0.25
	)
	sun.directional_shadow_max_distance = lerpf(SHADOWS_NEAR, SHADOWS_FAR, share)
	sun.shadow_normal_bias = lerpf(1.0, 2.5, share)
	sun.shadow_bias = lerpf(0.05, 0.15, share)


## Draws everything again, with the models of another library.
func use_models(library: ModelLibrary) -> void:
	library.materials().thin(_library.materials().less)
	_library = library
	_surroundings.use_library(library)
	_crowd.use_models(library)
	_big_days.use_library(library)
	_stars.use_library(library)
	_last_evening.use_library(library)
	_creatures.use_library(library)
	_daylight.use_materials(library.materials())
	_alive.use_library(library)
	_god_looks.use_library(library)
	_drawn_hills_version = -1  # the ground has the paint of the old one
	_planted_world = []
	for shapes: Dictionary in [place_shapes, project_shapes, grave_shapes]:
		_remove(shapes, shapes.keys())
	_drawn_places.clear()
	_drawn_static_version = 0
	_drawn_projects = []
	_drawn_graves = []


## For portraits: the kit that people are made from, or null, and the colours.
func kit() -> ModelLibrary.People:
	return _library.people()


func palette() -> ModelLibrary.Materials.Palette:
	return _library.materials().palette


## The villager drawn at a point on the screen, or "".
func villager_at(screen_position: Vector2) -> String:
	return _model.villager_on_line(
		_camera.project_ray_origin(screen_position), _camera.project_ray_normal(screen_position)
	)


## The dead villager whose grave is drawn at a point on the screen, or "".
func grave_at(screen_position: Vector2) -> String:
	var grave := _model.grave_on_line(
		_camera.project_ray_origin(screen_position), _camera.project_ray_normal(screen_position)
	)
	return grave.get("id", "")


## The place drawn at a point on the screen, or "". A place is as big as its model.
func place_at(screen_position: Vector2) -> String:
	var from := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	var hit := ""
	var hit_distance := INF
	var shapes := place_shapes.merged(project_shapes)
	for id: String in shapes:
		var at: Variant = box_of(shapes[id]).intersects_ray(from, direction)
		if at != null and from.distance_to(at) < hit_distance:
			hit = id
			hit_distance = from.distance_to(at)
	return hit


## The ground drawn at a point on the screen, or Vector3.INF where a gift can't lie: in the
## sky, in the sea, in a building or hidden behind one.
func ground_at(screen_position: Vector2) -> Vector3:
	var from := _camera.project_ray_origin(screen_position)
	var way := _camera.project_ray_normal(screen_position)
	var at := _ground_on(from, way)
	var is_seen := at.is_finite() and _is_free_ground(at) and not _is_behind_a_house(from, way, at)
	return at if is_seen else Vector3.INF


## Where a line meets the ground, or Vector3.INF.
func _ground_on(from: Vector3, way: Vector3) -> Vector3:
	var at := from
	for i in int(POINTS_TO / POINTS_STEP):
		var next := at + way * POINTS_STEP
		if next.y < _model.hills.height_at(next.x, next.z):
			for n in 8:  # closer and closer to where it goes in
				var half := (at + next) / 2.0
				if half.y < _model.hills.height_at(half.x, half.z):
					next = half
				else:
					at = half
			return at
		at = next
	return Vector3.INF


## Behind anything high, with walls or only a roof. There's plenty of open ground in the box of a
## quarry, so what people gather at hides nothing.
func _is_behind_a_house(from: Vector3, way: Vector3, at: Vector3) -> bool:
	var shapes := place_shapes.merged(project_shapes)
	for id: String in shapes:
		var model := shapes[id] as PlacedModel
		if model == null or id in _model.resources or model.size().size.y < HIDES_FROM:
			continue
		var hit: Variant = box_of(model).intersects_ray(from, way)
		if hit != null and from.distance_to(hit) < from.distance_to(at):
			return true
	return false


func _is_free_ground(at: Vector3) -> bool:
	if Vector2(at.x, at.z).length() > _model.island_radius:
		return false
	for shape: Node3D in place_shapes.values():
		var model := shape as PlacedModel
		if model != null and WALLS in model.parts():
			if _ground_of(model.transform * model.walls()).has_point(Vector2(at.x, at.z)):
				return false
	return true


## Who a power would be for: whoever a click finds there, or else whose name shows. The name alone
## isn't enough, because it hides behind the whole box of a quarry.
func villager_for(screen_position: Vector2) -> String:
	var hit := villager_at(screen_position)
	return _closest_to(screen_position) if hit.is_empty() else hit


## Where somebody or a place is, and how much room they take, for a light around them. Whoever
## is indoors is where their house is.
func room_of(id: String) -> AABB:
	var shape := _shape_of(id)
	if shape == null:
		return AABB()
	if shape in bodies.values():
		return AABB(shape.position, Gifts.PERSON)
	var box := box_of(shape)
	var middle := box.get_center()
	return AABB(_model.on_ground(Vector2(middle.x, middle.z)), box.size)


## Somebody gets well. For somebody in bed indoors, the light falls on the house.
func heal(id: String) -> void:
	var shape := _shape_of(id)
	if shape == null or _model.is_fast():
		return
	if shape == bodies.get(id):
		_god_looks.heal(shape)
	else:
		_god_looks.bless(shape, box_of(shape))


## He did something there, and those who feel a lot about him show it.
func react_to(spot: Vector3) -> void:
	if spot.is_finite() and not _model.is_fast():
		_crowd.react_to(spot)


## The god has just used a power over the sky: the weather that comes now is his.
func expect_his_weather() -> void:
	_daylight.expect_his_weather()


func _shape_of(id: String) -> Node3D:
	var place := id
	if id in bodies:
		if bodies[id].visible:
			return bodies[id]
		place = _model.villagers[id].place
	return place_shapes.get(place, project_shapes.get(place))


## The room that a drawn shape takes up on the island.
static func box_of(shape: Node3D) -> AABB:
	var mesh := shape as MeshInstance3D
	var own: AABB = shape.size() if mesh == null else mesh.get_aabb()
	return shape.transform * own


## One name at a time: that of the villager closest to the mouse, or else of the grave or place
## right under it, or else of whoever is selected. Nobody's shows while they're hidden.
func show_names(mouse: Vector2) -> void:
	var is_over_world := mouse.is_finite()
	var villager := _closest_to(mouse) if is_over_world else ""
	if _creatures.roamers.show_names(mouse if villager.is_empty() else Vector2.INF, _camera):
		is_over_world = false  # it's a dog that he points at
	var grave := grave_at(mouse) if is_over_world and villager.is_empty() else ""
	var is_free := is_over_world and villager.is_empty() and grave.is_empty()
	var place := place_at(mouse) if is_free else ""
	if villager.is_empty() and grave.is_empty() and place.is_empty():
		var is_shown := _can_be_seen(_model.selected) and not is_being_photographed
		villager = _model.selected if is_shown else ""
	for shapes: Dictionary in [place_shapes, project_shapes]:
		for id: String in shapes:
			shapes[id].get_child(0).visible = id == place
	_read_the_well(place, mouse)
	var is_wild := is_free and place.is_empty() and not is_being_photographed
	_plants.wild_things.point_at(mouse if is_wild else Vector2.INF, _camera)
	show_grave_text(grave)
	for id in bodies:
		bodies[id].get_child(0).visible = id == villager


## With the mouse on one of the signs, its name says who that was.
func _read_the_well(place: String, mouse: Vector2) -> void:
	var well := _old_well.shape()
	if well == null or place.is_empty() or place_shapes.get(place) != well:
		return
	var from := _camera.project_ray_origin(mouse)
	var words := _old_well.sign_on_line(from, _camera.project_ray_normal(mouse))
	var label: Label3D = well.get_child(0)
	var text := Names.capital(words if not words.is_empty() else _drawn_places[place]["label"])
	if label.text != text:  # setting it draws the text again
		label.text = text


## Whether he points at the sky at night, where the stars are: over the hills, and past every
## house and person.
func _is_sky_at(mouse: Vector2) -> bool:
	if not mouse.is_finite() or not _stars.are_out():
		return false
	if _camera.project_ray_normal(mouse).y < SKY_FROM:
		return false
	return _closest_to(mouse).is_empty() and place_at(mouse).is_empty()


func _closest_to(mouse: Vector2) -> String:
	var closest := ""
	var shortest := get_viewport().get_visible_rect().size.y * Names.NEAR_MOUSE
	for id in bodies:
		var distance := Names.distance(mouse, bodies[id].position, _camera)
		if distance < shortest and _can_be_seen(id):
			closest = id
			shortest = distance
	return closest


## Whether no place and no hill is between the camera and a villager's head.
func _can_be_seen(id: String) -> bool:
	if id not in bodies or not bodies[id].visible:
		return false
	var from := _camera.global_position
	var head := _model.drawn_at(id) + Vector3.UP * HEAD
	for shape: Node3D in place_shapes.values() + project_shapes.values():
		var box := box_of(shape)
		var room := minf(box.size.x, box.size.z) / 2.0
		var eaves := Vector3(minf(EAVES, room), 0.0, minf(EAVES, room))
		if AABB(box.position + eaves, box.size - eaves * 2.0).intersects_segment(from, head):
			return false
	for i in range(1, HILL_STEPS):
		var at := from.lerp(head, float(i) / HILL_STEPS)
		if at.y < _model.hills.height_at(at.x, at.z):
			return false
	return true


func show_grave_text(pointed_at: String) -> void:
	for id in grave_shapes:
		grave_shapes[id].get_child(0).visible = id == pointed_at


func _draw_graves() -> void:
	_remove(grave_shapes, grave_shapes.keys())
	for grave: Dictionary in _drawn_graves:
		var shape: Node3D = _library.of_grave(grave)
		if shape == null:
			var mesh := BoxMesh.new()
			mesh.size = GRAVE
			shape = StandIns.shape(mesh, STONE, Vector3(grave["x"], GRAVE.y / 2.0, grave["z"]))
		_add_label(shape, People.grave_text(grave, _model), 0.4)
		grave_shapes[grave["id"]] = shape
		_stand_on_ground(shape)
		add_child(shape)


## Hills once the sim has sent them, and a flat island before.
func _build_ground() -> void:
	if _ground != null:
		_ground.queue_free()
	if _model.hills.is_flat():
		var disc := CylinderMesh.new()
		disc.top_radius = _model.island_radius
		disc.bottom_radius = _model.island_radius
		disc.height = 1.0
		disc.radial_segments = 96
		_ground = StandIns.shape(disc, StandIns.GRASS, Vector3(0.0, -0.5, 0.0))
	else:
		_ground = StandIns.shape(_model.hills.mesh(), StandIns.GRASS, Vector3.ZERO)
		_ground.material_override = _library.materials().ground()
		_ground.extra_cull_margin = Forest.LAND_MOVES
	add_child(_ground)
	_show_land()
	_ring_jetties()


## Gives the heights to every shader that stands something on the land.
func _show_land() -> void:
	var hills := _model.hills
	var heights := hills.picture()
	var points := heights.get_width()
	_land = ImageTexture.create_from_image(heights)
	_library.materials().show_land(_land, points, maxf(hills.reach(), 1.0))
	RenderingServer.global_shader_parameter_set("land_map", _land)
	var size := Vector2.ZERO if hills.is_flat() else Vector2(hills.reach(), points)
	RenderingServer.global_shader_parameter_set("land_size", size)
	if not hills.is_flat():
		_alive.follow_coast(_land, points, hills.reach())


## The land has moved a little. Its picture is all that the ground, the plants, the sea and the
## prints need. Only what's a model of its own there has to be put on it again.
func _follow_land() -> void:
	var hills := _model.hills
	_drawn_settled = hills.settled
	_land.update(hills.picture())
	var area := hills.moving if hills.moving.has_area() else hills.settled_at
	for shapes: Dictionary in [place_shapes, project_shapes, grave_shapes]:
		for shape: Node3D in shapes.values():
			if area.has_point(Vector2(shape.position.x, shape.position.z)):
				_stand_on_ground(shape)
	gifts.stand(_model)
	if hills.moving.has_area():
		return
	_find_beaches()
	if _plants.look_for_water(area):
		_planted = []
	if _alive.is_at(area):
		_alive.settle(_plants)


## From 0 to 1, for weaker graphics cards.
func thin_plants(share: float) -> void:
	_plants.thickness = share
	if not _daylight.look.is_empty():
		_plants.show_season(_daylight.look)


## By the names in effects.json, for weaker graphics cards.
func thin_effects(less: Dictionary) -> void:
	_library.materials().thin(less)
	_alive.use_library(_library)
	_planted = []  # birds need their places again
	_show_land()
	_ring_jetties()
	_alive.settle(_plants)
	if not _daylight.look.is_empty():
		_alive.show_light(_daylight.look, _daylight.sun().basis.z)


## Paths where people walk, and shade beside the walls.
func _mark_ground() -> void:
	var walls: Array[Rect2] = []
	for shape: Node3D in place_shapes.values():
		var model := shape as PlacedModel
		if model != null and WALLS in model.parts():
			walls.append(_ground_of(model.transform * model.walls()))
	var trees := _plants.trees_at()
	for shape: Node3D in place_shapes.values():
		if shape is Forest:
			trees.append_array((shape as Forest).trees().values())
	_model.worn.set_buildings(walls)
	_model.worn.set_trees(trees)
	_drawn_worn_version = _model.worn.version
	_library.materials().mark_ground(_model.worn.texture(), _model.worn.reach())


## Every shape is made for flat ground, and then lifted.
func _stand_on_ground(shape: Node3D) -> void:
	var up: float = shape.get_meta("up", shape.position.y)
	shape.set_meta("up", up)
	shape.position.y = up + _model.hills.height_at(shape.position.x, shape.position.z)
	# A place on the shore is made for the level of the sea, and has water of its own only for
	# an island without a shore.
	if _is_on_shore(shape):
		shape.show_part(PlacedModel.WATER, _model.hills.is_flat())
		if not _model.hills.is_flat():
			var has_sand := (shape as PlacedModel).is_showing(SAND)
			shape.position.y = (
				Hills.SEA_LEVEL + (Hills.SAND_PLACE if has_sand else Hills.SHORE_PLACE)
			)


static func _is_on_shore(shape: Node3D) -> bool:
	return shape is PlacedModel and not is_nan((shape as PlacedModel).shore)


## Level ground under every building and every site, however it's turned.
func _lay_floors() -> void:
	var floors: Array[Rect2] = []
	for thing: Dictionary in _model.places + _model.projects:
		var shape: Node3D = place_shapes.get(thing["id"], project_shapes.get(thing["id"]))
		var model := shape as PlacedModel
		if model == null or _is_on_shore(model):
			continue
		var at := Vector2(model.position.x, model.position.z)
		if "w" in thing:
			var size := Vector2(thing["w"], thing["d"])
			if absf(sin(model.rotation.y)) > 0.5:
				size = Vector2(size.y, size.x)
			floors.append(Rect2(at - size / 2.0, size))
		elif WALLS in model.parts():  # a home from the first day
			floors.append(_ground_of(model.transform * model.walls()))
	_model.hills.set_floors(floors, _drawn_hills_version == _model.hills.version)


## Tells the ground where places want the sea right in front of them.
func _open_bays() -> void:
	var bays: Array[Hills.Bay] = []
	for id in place_shapes:
		if _is_on_shore(place_shapes[id]):
			bays.append(_bay_of(place_shapes[id] as PlacedModel))
			bays[-1].is_deep = id in Water.POSTS
	for landing: Dictionary in _model.landings:
		# The beach stays as the ship made it, also for somebody who never saw the ship.
		var ship := _library.of_place(landing.merged({"looks_like": Shipwreck.WRECK}, true))
		if ship is PlacedModel:
			bays.append(_bay_of(ship as PlacedModel))
		if ship != null:
			ship.free()
	# Always in the same order, so the ground is only made again when a bay is another one.
	bays.sort_custom(func(one: Hills.Bay, other: Hills.Bay) -> bool: return one.at < other.at)
	_model.hills.set_bays(bays)


static func _bay_of(shape: PlacedModel) -> Hills.Bay:
	var bay := Hills.Bay.new()
	bay.at = Vector2(shape.position.x, shape.position.z)
	bay.out = -Vector2(sin(shape.rotation.y), cos(shape.rotation.y))
	bay.line = -shape.shore
	bay.half = shape.size().size.x / 2.0
	bay.inland = shape.size().end.z
	return bay


## The sea goes around the posts of whatever stands in it.
func _ring_jetties() -> void:
	var jetties := []
	for id in place_shapes:
		if not _model.hills.is_flat() and _is_on_shore(place_shapes[id]):
			jetties.append([id, place_shapes[id].transform])
	_alive.set_jetties(jetties)
	_find_beaches()


func _find_beaches() -> void:
	var beaches: Array[Vector2] = []
	if Workplaces.BEACH in place_shapes:
		var at: Vector3 = place_shapes[Workplaces.BEACH].position
		beaches.append(Vector2(at.x, at.z))
	_alive.set_beaches(beaches)


## Places that are still the same stay as they are: this comes with every birth too.
func _build_places() -> void:
	var places := {}
	for place: Dictionary in _model.places:
		places[place["id"]] = place
	var changed := place_shapes.keys().filter(
		func(id: String) -> bool: return _drawn_places[id] != places.get(id)
	)
	var wreck := place_shapes.get(Shipwreck.WRECK) as PlacedModel
	if wreck != null and Shipwreck.WRECK not in places and _built_visit == _model.visit:
		_shipwreck.take_apart(wreck, _model)
		place_shapes.erase(Shipwreck.WRECK)
		changed.erase(Shipwreck.WRECK)
	_remove(place_shapes, changed)
	var is_new := false
	for id: String in places:
		if id not in place_shapes:
			is_new = true
			var shape: Node3D = _library.of_place(places[id])
			if shape == null:
				shape = StandIns.of_place(places[id])
			_add_label(shape, places[id]["label"], 0.5)
			place_shapes[id] = shape
			_stand_on_ground(shape)
			add_child(shape)
			if Shipwreck.is_campfire(shape):
				Shipwreck.light(shape, _library)
			# Only one that turns up now. The others were there before anybody looked.
			if shape is Forest and _built_visit == _model.visit and not _model.is_fast():
				shape.add_child(Growing.new(_library.materials().palette, shape.plants()))
	_built_visit = _model.visit
	_drawn_places = places
	for shape: Node3D in place_shapes.values():
		if shape is PlacedModel and not _daylight.look.is_empty():
			(shape as PlacedModel).grow_dark(_daylight.look["lamps"])
	if not changed.is_empty() or is_new or _drawn_landings != _model.landings:
		_drawn_landings = _model.landings
		_open_bays()
		_ring_jetties()


## The one that stands where other villages have their well, or null.
func _campfire() -> PlacedModel:
	var shape: Node3D = place_shapes.get(Bench.WELL)
	return shape as PlacedModel if Shipwreck.is_campfire(shape) else null


static func _is_growing(shape: Node3D) -> bool:
	return shape.get_children().any(func(child: Node) -> bool: return child is Growing)


func _growing() -> int:
	return (
		place_shapes
		. values()
		. filter(func(shape: Node3D) -> bool: return shape is Forest and _is_growing(shape))
		. size()
	)


## Lets every model look the way its place is right now. What an older sim doesn't send stays
## as it is without it: no smoke, no lamps, and enough left to gather.
func _show_states() -> void:
	for id in place_shapes:
		if place_shapes[id] is Forest and id in _model.resources:
			place_shapes[id].show_left(_model.resources[id])
		var model := place_shapes[id] as PlacedModel
		if model == null:
			continue
		var home: Dictionary = _model.homes.get(id, {})
		model.show_hearth(home.get("hearth", false))
		model.show_lamp(home.get("lamp", false))
		if _drawn_places[id].get("building") == PEN:
			model.show_state("broken" if "loose" in _model.pens.get(id, {}) else "fence")
		if id in _model.fields:
			model.show_state(_model.fields[id])
		if id in _model.resources:
			model.show_left(_model.resources[id])
	_shipwreck.show_all(_model, place_shapes, _daylight.look.get("lamps", 0.0))
	_house_years.show(_model, place_shapes, _library)
	_surroundings.show_washing()


## Lamplight is only as strong as it's dark.
func _on_light_changed(look: Dictionary) -> void:
	_plants.show_season(look)
	_alive.show_light(look, _daylight.sun().basis.z)
	_stars.set_night(look["stars"])
	_show_flower_boxes()
	for shape: Node3D in place_shapes.values():
		if shape is PlacedModel:
			(shape as PlacedModel).grow_dark(look["lamps"])
	_shipwreck.show_all(_model, place_shapes, look["lamps"])


## Empty in winter, like the meadows.
func _show_flower_boxes() -> void:
	var has_flowers: bool = _daylight.look.get("flowers", 1.0) > FLOWERS_FROM
	for id in place_shapes:
		var shape := place_shapes[id] as PlacedModel
		if shape != null:
			shape.show_part(FLOWER_BOX, has_flowers and not _house_years.is_empty(id))


## Tells the plants what's in their way, when that has changed.
func _plant() -> void:
	var world := [_model.world_id, _model.island_radius, _library]
	if _planted_world != world:
		_planted_world = world
		_planted = []
		_plants.start(_library, _model.world_id, _model.island_radius)
	var now := [
		_model.static_version,
		_model.hills.version,
		_model.worn.version,
		_growing(),
		project_shapes.keys(),
		_model.graves.map(func(grave: Dictionary) -> String: return grave["id"]),
		_anger.lightning.scorched,
		_surroundings.things(),
		_model.hills.stream_cells.keys()
	]
	if _planted == now:
		return
	_planted = now
	_knows_solids = false
	var walls := {}
	var fences := {}
	var woods := {}
	var busy := _model.worn.cells_above(WORN_MOST)
	var trodden := busy.duplicate()
	for id in place_shapes:
		if place_shapes[id] is Forest and not _is_growing(place_shapes[id]):  # roots come last
			woods[id] = (place_shapes[id] as Forest).spots()
		var model := place_shapes[id] as PlacedModel
		if model == null:
			continue
		var door := model.door()
		if door == null:
			busy.append(_ground_of(box_of(model)))
			if id in _model.fields:
				fences[id] = busy[-1]
			continue
		walls[id] = _ground_of(model.transform * model.walls())
		if _drawn_places[id].get("building") == PEN:
			fences[id] = walls[id]
		var step := model.transform * (door.position + Vector3(0.0, 0.0, DOOR_ROOM.y / 2.0))
		busy.append(Rect2(Vector2(step.x, step.z) - DOOR_ROOM / 2.0, DOOR_ROOM))
	for shape: Node3D in project_shapes.values():
		busy.append(_ground_of(box_of(shape)).grow(SITE_ROOM))
	for grave: Dictionary in _model.graves:  # also the open one, which has no stone yet
		busy.append(Rect2(Vector2(grave["x"], grave["z"]) - GRAVE_ROOM / 2.0, GRAVE_ROOM))
	busy.append_array(_surroundings.set_out_yards(busy, walls.values(), now[-2]))
	_big_days.built = busy.slice(trodden.size())
	_big_days.built.append_array(walls.values())
	_big_days.knows_what_is_built = true
	busy.append_array(_surroundings.furnish_square(busy.slice(trodden.size()), walls.values()))
	var bare := busy + _anger.lightning.scorched
	_plants.grow(walls, bare, fences, woods)
	var built: Array[Rect2] = busy.slice(trodden.size())
	for area: Rect2 in walls.values():
		built.append(area)
	_alive.set_ground(_model.world_id, trodden, built)


static func _ground_of(box: AABB) -> Rect2:
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## A model goes up stage by stage. A box gets taller as the work goes on.
func _draw_projects() -> void:
	var projects := {}
	for project: Dictionary in _drawn_projects:
		projects[project["id"]] = project
	var gone := project_shapes.keys().filter(
		func(id: String) -> bool: return id not in projects or not project_shapes[id] is PlacedModel
	)
	_remove(project_shapes, gone)
	for id: String in projects:
		var project: Dictionary = projects[id]
		if id not in project_shapes:
			project_shapes[id] = _shape_of_project(project)
			_add_label(project_shapes[id], "", 0.5)
			_stand_on_ground(project_shapes[id])
			add_child(project_shapes[id])
		if project_shapes[id] is PlacedModel:
			project_shapes[id].show_stage(project["stage"], project["progress"])
			(project_shapes[id].get_node("Works") as SiteWorks).show_works(project)
		var label := project_shapes[id].get_child(0) as Label3D
		label.text = "%s\n%s" % [Names.capital(project["label"]), SiteWords.of(project)]
		if label.get_child_count() == 0:
			label.add_child(SiteWords.bar())
		SiteWords.show_bar(label.get_child(0), project["progress"])


func _shape_of_project(project: Dictionary) -> Node3D:
	var model := _library.of_place(project) as PlacedModel
	if model != null:
		var works := _library.works_for(model)
		works.name = "Works"
		model.add_child(works)
		return model
	var height := maxf(StandIns.PLACE_HEIGHT * project["progress"], StandIns.SITE_HEIGHT)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(project["w"], height, project["d"])
	return StandIns.shape(mesh, StandIns.SITE, Vector3(project["x"], height / 2.0, project["z"]))


func _remove(shapes: Dictionary, ids: Array) -> void:
	for id: String in ids:
		shapes[id].queue_free()
		shapes.erase(id)


## `above` is how far over the top of the shape.
func _add_label(shape: Node3D, text: String, above: float) -> void:
	var label := Names.label(text)
	label.position.y = box_of(shape).end.y - shape.position.y + above
	shape.add_child(label)
	shape.move_child(label, 0)
