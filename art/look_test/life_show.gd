extends Node3D
## Everything small that lives and moves by itself: butterflies over flowers, birds that fly up
## when somebody comes near, prints in the mud, puddles, and a shore with waves and rings.
##   godot --path art/look_test res://life.tscn             # R rain, N next hour, W winter
## Bees are there in the morning, and fish jump in the evening.
## Without a window it checks that birds never jump or go into the ground, that they get away
## from people, and that there are never more than two kinds of small life at once.

const WEATHERS := ["clear", "cloudy", "fog", "rain", "storm", "snow"]
const SEASON_WINTER := "winter"
## Hours to look at: the minute of the day, and the light.
const HOURS := [[720.0, "noon"], [1140.0, "dusk"], [1300.0, "night"], [600.0, "noon"]]
const SEA_LEVEL := -0.6
const BIRD_PLACES: Array[Vector3] = [
	Vector3(1.6, 0.0, 2.0), Vector3(-4.0, 0.0, -2.0), Vector3(4.6, 0.0, -4.0)
]
const FLOWERS: Array[Vector3] = [
	Vector3(-1.8, 0.0, 2.6),
	Vector3(-2.6, 0.0, 1.9),
	Vector3(-1.1, 0.0, 3.3),
	Vector3(-2.3, 0.0, 3.5)
]
## Where fish jump, off the jetty.
const FISH: Array[Vector3] = [Vector3(-7.0, SEA_LEVEL, -19.0), Vector3(6.0, SEA_LEVEL, -20.0)]
const WALK := 3.1
const PACE := 0.6
const STEP := 1.0 / 60.0
## The fastest a bird flies, in metres a second.
const FASTEST := 24.0
const CHECK_SECONDS := 240.0

var _palette := Palette.new("summer")
var _models := ModelSet.new(Paints.new(_palette))
var _people := People.new(_models, _palette)
var _mood := Mood.new()
var _life := SmallLife.new(_models, _palette)
var _water := Water.new(_palette)
var _prints := Footprints.new()
var _flock := Flock.new(_models, BIRD_PLACES)
var _ground := ShaderMaterial.new()
var _walker: Node3D
var _season := "summer"
var _weather := "clear"
var _hour := 0
var _time := 0.0
var _keys := {}


func _ready() -> void:
	add_child(_mood)
	_mood.changed.connect(_on_mood_changed)
	_ground.shader = load("res://shaders/ground.gdshader")
	var land := MeshInstance3D.new()
	land.mesh = Shapes.terrain(330.0, _height)
	land.material_override = _ground
	add_child(land)
	var sea := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * 900.0
	sea.mesh = disc
	sea.position.y = SEA_LEVEL
	sea.material_override = _water.sea()
	add_child(sea)
	var jetty := _models.place(self, "fishing_spot", Vector3(0.0, SEA_LEVEL, -10.2))
	for part: MeshInstance3D in ModelSet.meshes(jetty):
		part.visible = not part.name.begins_with("water")
	add_child(_water.rings_of("fishing_spot", jetty.global_transform, SEA_LEVEL))
	for i in 34:
		var at := (
			FLOWERS[i % FLOWERS.size()] + Vector3(sin(i * 2.4), 0.0, cos(i * 2.4)) * (i % 7) * 0.16
		)
		_models.place(self, ["daisy", "poppy", "buttercup", "grass"][i % 4], at, i * 50.0)
	add_child(_life.butterflies(FLOWERS))
	add_child(_life.bees(FLOWERS))
	add_child(_life.fish(FISH))
	add_child(_life.fireflies(FLOWERS.slice(0, 2)))
	_flock.ground = func(x: float, z: float) -> float: return _height(Vector2(x, z))
	add_child(_flock)
	add_child(_prints)
	var random := RandomNumberGenerator.new()
	random.seed = 4
	var who := _people.someone(random)
	who["body"] = "adult"
	_walker = _people.place(self, who, Vector3.ZERO)
	_people.moves.play(_walker, "walk", "adult")
	var camera := Camera3D.new()
	camera.fov = 42.0
	add_child(camera)
	camera.look_at_from_position(Vector3(0.6, 2.6, 9.0), Vector3(0.2, 0.2, 0.0))
	_change()
	if DisplayServer.get_name() == "headless":
		_check()
		print("life: ready")


func _process(delta: float) -> void:
	_time += delta
	if _was_pressed(KEY_R):
		_weather = "rain" if _weather == "clear" else "clear"
		_change()
	if _was_pressed(KEY_N):
		_hour = (_hour + 1) % HOURS.size()
		_change()
	if _was_pressed(KEY_W):
		_season = SEASON_WINTER if _season == "summer" else "summer"
		_change()
	_walk()
	var out := SmallLife.who(_season, HOURS[_hour][0], _weather)
	_life.show(out, delta)
	_flock.is_out = out["birds"] > 0.0


## Round and round, past the birds.
func _walk() -> void:
	var angle := _time * PACE / WALK
	var at := Vector3(sin(angle) * WALK, 0.0, cos(angle) * WALK)
	_walker.position = at
	_walker.rotation.y = angle + PI / 2.0
	_flock.people = [at]
	_prints.walked("tom", at, 1.0, _season == SEASON_WINTER)


func _change() -> void:
	_mood.change(_season, _weather, HOURS[_hour][1])
	_ground.set_shader_parameter("puddles", 1.0 if _weather == "rain" else 0.0)
	_water.shine(Vector3(0.6, 0.5, -0.6), float(HOURS[_hour][1] != "night" and _weather == "clear"))


func _was_pressed(key: Key) -> bool:
	var is_down := Input.is_physical_key_pressed(key)
	var is_new: bool = is_down and not _keys.get(key, false)
	_keys[key] = is_down
	return is_new


func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_models._paints.recolor()
	_water.recolor()
	for key: String in ["grass", "near_hills", "far_hills"]:
		_ground.set_shader_parameter(key, _palette.color(key))
	_ground.set_shader_parameter("path_color", _palette.color("path"))
	_ground.set_shader_parameter(
		"meadow", _palette.color("grass").lerp(_palette.color("green"), 0.4)
	)


## Flat, and then down into the sea.
func _height(at: Vector2) -> float:
	return -0.2 * clampf(-at.y - 6.5, 0.0, 20.0)


func _check() -> void:
	for season in Mood.SEASONS:
		for weather: String in WEATHERS:
			for minute in range(0, 1440, 15):
				var out := SmallLife.who(season, minute, weather)
				if out.values().count(1.0) > 2:
					push_error("Too much small life: %s %s %d" % [season, weather, minute])
	if SmallLife.who("summer", 720.0, "clear", true).values().max() > 0.0:
		push_error("Small life would flicker in fast time")
	_check_birds()
	_check_prints()


## Two people walk side by side, and only one of them in snow.
func _check_prints() -> void:
	var prints := Footprints.new()
	for i in 400:
		prints.walked("ann", Vector3(i * 0.05, 0.0, 0.0), 1.0, true)
		prints.walked("ben", Vector3(i * 0.05, 0.0, 1.0), 0.0, false)
	var steps := 400 * 0.05 / Footprints.STEP
	if absf(prints.count() - steps) > steps * 0.25:
		push_error("%d prints for %d steps" % [prints.count(), roundi(steps)])
	prints.free()


func _check_birds() -> void:
	var before: Array[Vector3] = []
	for bird in _flock.birds:
		before.append(bird.at)
	var near := 0.0
	var flights := 0
	var last := _flock.place
	for i in roundi(CHECK_SECONDS / STEP):
		_time += STEP
		_walk()
		# Now and then they're gone for a while, as at night.
		_flock.is_out = fmod(_time, 60.0) < 45.0
		_flock.step(STEP)
		flights += int(_flock.place != last)
		last = _flock.place
		for k in before.size():
			var bird := _flock.birds[k]
			if bird.at.distance_to(before[k]) > FASTEST * STEP:
				push_error("A bird jumps %.2f m" % bird.at.distance_to(before[k]))
				return
			if bird.at.y < _height(Vector2(bird.at.x, bird.at.z)) - 0.01:
				push_error("A bird is in the ground")
				return
			before[k] = bird.at
			var is_near := bird.at.distance_to(_walker.position) < 0.5
			near = near + STEP if is_near and not bird.is_flying else near
	if near > 2.0:
		push_error("Birds sit at somebody's feet for %.1f s" % near)
	if flights < 6:
		push_error("Birds flew up only %d times" % flights)
