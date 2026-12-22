extends Node3D
## Draws what the view model knows: a flat island, simple shapes for the places
## and a capsule for each villager. The shapes and colors are placeholders until
## the art phase.

const FlyCamera := preload("res://client/fly_camera.gd")
const People := preload("res://client/people.gd")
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

## What's drawn, by villager id and place id.
var bodies: Dictionary[String, MeshInstance3D] = {}
var place_shapes: Dictionary[String, MeshInstance3D] = {}
var project_shapes: Dictionary[String, MeshInstance3D] = {}
var grave_shapes: Dictionary[String, MeshInstance3D] = {}

var _model: ViewModel
var _camera := FlyCamera.new()
var _island := Node3D.new()  # rebuilt when the places change
var _drawn_static_version := 0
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
	for node: Node in [sun, sky, _camera, _island, _shape(sea, SEA, Vector3(0.0, -0.6, 0.0))]:
		add_child(node)


func _process(_delta: float) -> void:
	if _drawn_static_version != _model.static_version:
		_drawn_static_version = _model.static_version
		_build_island()
		_remove_bodies(func(_id: String) -> bool: return true)
	if _drawn_projects != _model.projects:
		_drawn_projects = _model.projects
		_draw_projects()
	if _drawn_graves != _model.graves:
		_drawn_graves = _model.graves
		_draw_graves()
	_point_at_graves()
	_remove_bodies(func(id: String) -> bool: return id not in _model.villagers)
	for id in _model.villagers:
		if id not in bodies:
			bodies[id] = _body_of(_model.villagers[id])
			add_child(bodies[id])
		var spot := _model.position_of(id)
		bodies[id].position = Vector3(spot.x, ViewModel.HEIGHT / 2.0, spot.y)
		var label: Label3D = bodies[id].get_child(0)
		label.modulate = Color.YELLOW if id == _model.selected else Color.WHITE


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


## The name and years on a grave show while the mouse is on it.
func _point_at_graves() -> void:
	if grave_shapes.is_empty() or not is_inside_tree():
		return
	show_grave_text(grave_at(get_viewport().get_mouse_position()))


func show_grave_text(pointed_at: String) -> void:
	for id in grave_shapes:
		grave_shapes[id].get_child(0).visible = id == pointed_at


func _draw_graves() -> void:
	for id in grave_shapes:
		grave_shapes[id].queue_free()
	grave_shapes.clear()
	for grave: Dictionary in _drawn_graves:
		var mesh := BoxMesh.new()
		mesh.size = GRAVE
		var shape := _shape(mesh, STONE, Vector3(grave["x"], GRAVE.y / 2.0, grave["z"]))
		shape.add_child(_label(People.grave_text(grave, _model), GRAVE.y / 2.0 + 0.7, 64))
		shape.get_child(0).visible = false
		grave_shapes[grave["id"]] = shape
		add_child(shape)


func _build_island() -> void:
	for child in _island.get_children():
		child.queue_free()
	place_shapes.clear()
	var ground := CylinderMesh.new()
	ground.top_radius = _model.island_radius
	ground.bottom_radius = _model.island_radius
	ground.height = 1.0
	ground.radial_segments = 96
	_island.add_child(_shape(ground, GRASS, Vector3(0.0, -0.5, 0.0)))
	for place: Dictionary in _model.places:
		place_shapes[place["id"]] = _shape_of_place(place)
		_island.add_child(place_shapes[place["id"]])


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
	var shape := _shape(mesh, HOUSE if is_house else OTHER_PLACE, spot)
	shape.add_child(_label(place["label"], height / 2.0 + 1.2, 96))
	return shape


## Each one gets taller as the work goes on.
func _draw_projects() -> void:
	for id: String in project_shapes:
		project_shapes[id].queue_free()
	project_shapes.clear()
	for project: Dictionary in _drawn_projects:
		var height := maxf(PLACE_HEIGHT * project["progress"], SITE_HEIGHT)
		var mesh := BoxMesh.new()
		mesh.size = Vector3(project["w"], height, project["d"])
		var shape := _shape(mesh, SITE, Vector3(project["x"], height / 2.0, project["z"]))
		var percent := floori(project["progress"] * 100.0)
		var text := "%s: %s, %d%%" % [project["label"], project["stage_label"], percent]
		shape.add_child(_label(text, height / 2.0 + 1.2, 96))
		project_shapes[project["id"]] = shape
		add_child(shape)


func _body_of(villager: ViewModel.Villager) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = BODY_RADIUS
	mesh.height = ViewModel.HEIGHT
	var body := _shape(mesh, _family_color(villager.family), Vector3.ZERO)
	body.add_child(_label(villager.name, ViewModel.HEIGHT / 2.0 + 0.5, 64))
	return body


func _family_color(family: String) -> Color:
	var families := {}
	for id in _model.villagers:
		families[_model.villagers[id].family] = true
	var names := families.keys()
	names.sort()
	return FAMILY_COLORS[names.find(family) % FAMILY_COLORS.size()]


func _remove_bodies(should_go: Callable) -> void:
	for id: String in bodies.keys():
		if should_go.call(id):
			bodies[id].queue_free()
			bodies.erase(id)


func _shape(mesh: PrimitiveMesh, color: Color, at: Vector3) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material = material
	var shape := MeshInstance3D.new()
	shape.mesh = mesh
	shape.position = at
	return shape


func _label(text: String, height: float, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.outline_size = font_size / 4
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = height
	return label
