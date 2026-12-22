extends Node3D
## Draws what the view model knows: a flat island, a model for each place that has one, a
## simple shape for the others, and a capsule for each villager. The shapes and colors are
## placeholders until there's a model.

const Forest := preload("res://client/forest.gd")
const FlyCamera := preload("res://client/fly_camera.gd")
const Hills := preload("res://client/hills.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const Names := preload("res://client/names.gd")
const People := preload("res://client/people.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const SEA := Color("3b7ea1")
const SKY := Color("a9d3e8")
const GRASS := Color("7fb069")
const HOUSE := Color("c98b5e")
const SITE := Color("d9c7a0")
const OTHER_PLACE := Color("9aa0a6")
const FAMILY_COLORS: Array[Color] = [
	Color("d1495b"), Color("edae49"), Color("30638e"), Color("7b4b94"), Color("2f9c95")
]

const BODY_RADIUS := 0.35
const PLACE_HEIGHT := 3.0
const LOW_PLACE_HEIGHT := 1.0
const SITE_HEIGHT := 0.2  # with nothing built yet
const STONE := Color("b8b8b0")
const GRAVE := Vector3(0.6, ViewModel.GRAVE_HEIGHT, 0.2)

## How long night takes to fall at the most, so that nothing flickers in fast speed.
const DARK_SECONDS := 1.5

## What's drawn, by villager id and place id: a PlacedModel, or a MeshInstance3D without one.
## The first child is always the label.
var bodies: Dictionary[String, MeshInstance3D] = {}
var place_shapes: Dictionary[String, Node3D] = {}
var project_shapes: Dictionary[String, Node3D] = {}
var grave_shapes: Dictionary[String, Node3D] = {}

var _model: ViewModel
var _camera := FlyCamera.new()
var _library := ModelLibrary.new()
var _ground: MeshInstance3D
var _drawn_places := {}  # place id -> its entry in world_static
var _drawn_static_version := 0
var _drawn_snapshot_version := 0
var _drawn_hills_version := 0
var _darkness := -1.0
var _drawn_projects := []
var _drawn_graves := []


func _init(model: ViewModel) -> void:
	_model = model


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(35.0), 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = SKY
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.5
	var sea := PlaneMesh.new()
	sea.size = Vector2(2000.0, 2000.0)
	for node: Node in [sun, sky, _camera, _shape(sea, SEA, Vector3(0.0, Hills.SEA_LEVEL, 0.0))]:
		add_child(node)


func _process(delta: float) -> void:
	var has_new_places := _drawn_static_version != _model.static_version
	if has_new_places:
		_drawn_static_version = _model.static_version
		if _model.hills.is_flat():
			_build_ground()
		_build_places()
		_remove_bodies(func(_id: String) -> bool: return true)
	if _drawn_hills_version != _model.hills.version:
		_drawn_hills_version = _model.hills.version
		_build_ground()
		for shapes: Dictionary in [place_shapes, project_shapes, grave_shapes]:
			for shape: Node3D in shapes.values():
				_stand_on_ground(shape)
	if _drawn_projects != _model.projects:
		_drawn_projects = _model.projects
		_draw_projects()
	if _drawn_graves != _model.graves:
		_drawn_graves = _model.graves
		_draw_graves()
	if _drawn_snapshot_version != _model.snapshot_version or has_new_places:
		_drawn_snapshot_version = _model.snapshot_version
		_show_states()
	var under_camera := _model.hills.height_at(_camera.position.x, _camera.position.z)
	_camera.position.y = maxf(_camera.position.y, under_camera + FlyCamera.MIN_HEIGHT)
	_grow_dark(delta, has_new_places)
	_remove_bodies(func(id: String) -> bool: return id not in _model.villagers)
	for id in _model.villagers:
		if id not in bodies:
			bodies[id] = _body_of(_model.villagers[id])
			add_child(bodies[id])
		var feet := _model.on_ground(_model.position_of(id))
		bodies[id].position = feet + Vector3.UP * ViewModel.HEIGHT / 2.0
		var label: Label3D = bodies[id].get_child(0)
		label.modulate = Color.YELLOW if id == _model.selected else Color.WHITE
	if is_inside_tree():
		var is_on_panel := get_viewport().gui_get_hovered_control() != null
		show_names(Vector2.INF if is_on_panel else get_viewport().get_mouse_position())


## Draws everything again, with the models of another library.
func use_models(library: ModelLibrary) -> void:
	_library = library
	for shapes: Dictionary in [place_shapes, project_shapes, grave_shapes]:
		_remove(shapes, shapes.keys())
	_drawn_places.clear()
	_drawn_static_version = 0
	_drawn_projects = []
	_drawn_graves = []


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


## The room that a drawn shape takes up on the island.
static func box_of(shape: Node3D) -> AABB:
	var mesh := shape as MeshInstance3D
	var own: AABB = shape.size() if mesh == null else mesh.get_aabb()
	return shape.transform * own


## The names of the villagers around the mouse and of whoever is selected, and that of the
## place or grave right under it.
func show_names(mouse: Vector2) -> void:
	var is_over_world := mouse.is_finite()
	var place := place_at(mouse) if is_over_world else ""
	for shapes: Dictionary in [place_shapes, project_shapes]:
		for id: String in shapes:
			shapes[id].get_child(0).visible = id == place
	show_grave_text(grave_at(mouse) if is_over_world else "")
	for id in bodies:
		bodies[id].get_child(0).visible = (
			id == _model.selected
			or is_over_world and Names.is_near(mouse, bodies[id].position, _camera)
		)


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
			shape = _shape(mesh, STONE, Vector3(grave["x"], GRAVE.y / 2.0, grave["z"]))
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
		_ground = _shape(disc, GRASS, Vector3(0.0, -0.5, 0.0))
	else:
		_ground = _shape(_model.hills.mesh(), GRASS, Vector3.ZERO)
	add_child(_ground)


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
			shape.position.y = Hills.SHORE_PLACE


static func _is_on_shore(shape: Node3D) -> bool:
	return shape is PlacedModel and not is_nan((shape as PlacedModel).shore)


## Tells the ground where places want the sea right in front of them.
func _open_bays() -> void:
	var bays: Array[Hills.Bay] = []
	for shape: Node3D in place_shapes.values():
		if _is_on_shore(shape):
			var bay := Hills.Bay.new()
			bay.at = Vector2(shape.position.x, shape.position.z)
			bay.out = -Vector2(sin(shape.rotation.y), cos(shape.rotation.y))
			bay.line = -shape.shore
			bay.half = shape.size().size.x / 2.0
			bay.inland = shape.size().end.z
			bays.append(bay)
	_model.hills.set_bays(bays)


## Places that are still the same stay as they are: this comes with every birth too.
func _build_places() -> void:
	var places := {}
	for place: Dictionary in _model.places:
		places[place["id"]] = place
	var changed := place_shapes.keys().filter(
		func(id: String) -> bool: return _drawn_places[id] != places.get(id)
	)
	_remove(place_shapes, changed)
	var is_new := false
	for id: String in places:
		if id not in place_shapes:
			is_new = true
			var shape: Node3D = _library.of_place(places[id])
			if shape == null:
				shape = _shape_of_place(places[id])
			_add_label(shape, places[id]["label"], 0.5)
			place_shapes[id] = shape
			_stand_on_ground(shape)
			add_child(shape)
	_drawn_places = places
	if not changed.is_empty() or is_new:
		_open_bays()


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
		if id in _model.fields:
			model.show_state(_model.fields[id])
		if id in _model.resources:
			model.show_left(_model.resources[id])
		if id in _model.stores:
			var counts: Array = _model.stores[id].values()
			model.show_part(
				PlacedModel.GOODS, counts.any(func(count: float) -> bool: return count > 0)
			)


## Lamps are only as strong as it's dark, and the dark comes softly.
func _grow_dark(delta: float, has_new_places: bool) -> void:
	var before := _darkness
	var now := _model.darkness()
	_darkness = now if before < 0.0 else move_toward(before, now, delta / DARK_SECONDS)
	if _darkness == before and not has_new_places:
		return
	RenderingServer.global_shader_parameter_set("lamps", _darkness)
	for shape: Node3D in place_shapes.values():
		if shape is PlacedModel:
			(shape as PlacedModel).grow_dark(_darkness)


## Houses are boxes and everything else is round. Both stay inside the circle
## that villagers walk around.
func _shape_of_place(place: Dictionary) -> MeshInstance3D:
	var radius: float = place["radius"]
	var provides: Array = place["provides"]
	var height := LOW_PLACE_HEIGHT if provides.is_empty() else PLACE_HEIGHT
	var is_house := "sleep" in provides
	var mesh: PrimitiveMesh
	if "building" in place:
		height = PLACE_HEIGHT
		mesh = BoxMesh.new()
		mesh.size = Vector3(place["w"], height, place["d"])
	elif is_house:
		mesh = BoxMesh.new()
		mesh.size = Vector3(radius * sqrt(2.0), height, radius * sqrt(2.0))
	else:
		mesh = CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
	var spot := Vector3(place["x"], height / 2.0, place["z"])
	return _shape(mesh, HOUSE if is_house else OTHER_PLACE, spot)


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
		var percent := floori(project["progress"] * 100.0)
		var text := "%s: %s, %d%%" % [project["label"], project["stage_label"], percent]
		(project_shapes[id].get_child(0) as Label3D).text = text


func _shape_of_project(project: Dictionary) -> Node3D:
	var model := _library.of_place(project)
	if model != null:
		return model
	var height := maxf(PLACE_HEIGHT * project["progress"], SITE_HEIGHT)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(project["w"], height, project["d"])
	return _shape(mesh, SITE, Vector3(project["x"], height / 2.0, project["z"]))


func _body_of(villager: ViewModel.Villager) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = BODY_RADIUS
	mesh.height = ViewModel.HEIGHT
	var body := _shape(mesh, _family_color(villager.family), Vector3.ZERO)
	_add_label(body, villager.name, 0.4)
	Names.fade(body.get_child(0))
	return body


func _family_color(family: String) -> Color:
	var families := {}
	for id in _model.villagers:
		families[_model.villagers[id].family] = true
	var names := families.keys()
	names.sort()
	return FAMILY_COLORS[names.find(family) % FAMILY_COLORS.size()]


func _remove_bodies(should_go: Callable) -> void:
	_remove(bodies, bodies.keys().filter(should_go))


func _remove(shapes: Dictionary, ids: Array) -> void:
	for id: String in ids:
		shapes[id].queue_free()
		shapes.erase(id)


func _shape(mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	var shape := MeshInstance3D.new()
	shape.mesh = mesh
	shape.material_override = material
	shape.position = at
	return shape


## `above` is how far over the top of the shape.
func _add_label(shape: Node3D, text: String, above: float) -> void:
	var label := Names.label(text)
	label.position.y = box_of(shape).end.y - shape.position.y + above
	shape.add_child(label)
	shape.move_child(label, 0)
