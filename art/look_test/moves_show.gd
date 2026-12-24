extends Node3D
## Everything villagers do, all at once: one of them for each movement in moves.json, and
## some who walk round the others, and the animals. moves.cmd starts it, Esc ends it, A goes
## closer to the animals, and G shows the gestures.
##   godot --path art/look_test res://moves.tscn -- --shots
## saves shots/moves.jpg and quits, and says how long a frame takes with and without movement.
## With --gestures as well it does the same for the gestures.

const SHOTS_ARG := "--shots"
const ANIMALS_ARG := "--animals"
const GESTURES_ARG := "--gestures"
const SHEET := "res://sheet_moves.json"
const BODIES: Array[String] = ["adult", "elder", "child", "small_child"]
const ACROSS := 10
const APART := Vector2(2.3, 2.9)
## What stands by them: model, place, turn and the parts to show. It's as far ahead as the
## movement says, and what's here comes on top.
const THINGS := {
	"chop": [["chopping_block", Vector2(0.0, -0.18), 0.0, []]],
	"dig": [["rock", Vector2(0.1, 0.0), 30.0, []]],
	"gather": [["bush", Vector2(-0.35, 0.0), 0.0, []]],
	"craft": [["anvil", Vector2(0.0, 0.0), 90.0, []]],
	"plant": [["vegetables", Vector2(0.0, 0.0), 0.0, []]],
	"harvest": [["vegetables", Vector2(0.0, 0.0), 0.0, []]],
	"sit": [["bench", Vector2(0.0, 0.0), 0.0, []]],
	"drift_off": [["bench", Vector2(0.0, 0.0), 0.0, []]],
	"eat": [["bench", Vector2(0.0, 0.0), 0.0, []]],
	"mourn": [["grave", Vector2(0.0, 0.0), 180.0, []]],
	"fetch_water": [["well", Vector2(0.0, 0.0), 180.0, []]],
	"grind": [["hand_mill", Vector2(0.80, 0.0), 180.0, ["block", "stones", "stone"]]],
	"pull": [["cart", Vector2(0.0, -1.14), -90.0, []]],
	"warm_up": [["open_fire", Vector2(0.0, 0.0), 0.0, []]],
	"row": [["boat", Vector2(0.0, 0.0), 90.0, ["boat"]]],
}
## The animals by them: kind, place, turn and what they do. Who leads one has it on a rope.
const FRIENDS := {
	"feed":
	[
		["chicken", Vector2(-0.45, 0.75), 170.0, "eat"],
		["goose", Vector2(0.25, 0.95), 200.0, "eat"],
		["chicken", Vector2(-0.10, 1.15), 150.0, "eat"],
	],
	"lead_animal": [["sheep", Vector2(-0.2, -1.05), 0.0, "walk"]],
}
const SEATS := {"sit": 0.42, "drift_off": 0.42, "eat": 0.42, "row": 0.467}
## What's big stands farther in front, turned so that it doesn't hide who's at it.
const BIG := {"fetch_water": 75.0, "row": 0.0}
const FORWARD := 1.0
## The boat's seat isn't in its middle.
const BOAT_SEAT := 0.271
## Who walks round the others: what they do, and who does it on the sheet.
const WALKERS := [
	["walk", "fish", "adult"],
	["carry", "build", "adult"],
	["walk_cane", "sit", "elder"],
	["walk", "gather", "adult"],
	["carry", "carry", "adult"],
	["walk", "talk", "adult"],
	["walk", "play", "small_child"],
	["limp", "limp", "adult"],
	["walk_tired", "walk_tired", "adult"],
	["walk_grumpy", "walk_grumpy", "adult"],
	["run", "run", "child"],
	["run", "play", "small_child"],
]
const ROUND := Vector2(13.4, 8.6)
## In front, one of each animal goes through everything it can do.
const ANIMALS_AT := Vector3(-6.6, 0.0, 11.4)
const ANIMALS_APART := 2.2
const NEXT_AFTER := 4.0
## The animals that go round farther out: kind, coat and what they do.
const RUNNERS := [
	["dog", 1, "run"],
	["sheep", 1, "walk"],
	["goose", 1, "walk"],
	["goose", 2, "walk"],
	["cat", 2, "walk"],
	["chicken", 1, "run"],
	["sheep", 2, "walk"],
	["rat", 1, "run"],
]
const FARTHER := 1.3
const FRAMES := 300
const PICTURE := Vector2i(1920, 1080)

var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _models := ModelSet.new(_paints)
var _people := People.new(_models, _palette)
var _animals := Animals.new(_models, _palette)
var _mood := Mood.new()
var _camera := Camera3D.new()
var _walkers: Array[Node3D] = []
var _speeds: Array[float] = []
var _ways: Array[float] = []
var _rounds: Array[Vector2] = []
var _actors: Array[Node3D] = []
var _gestures: GestureShow
var _close := ANIMALS_ARG in OS.get_cmdline_user_args()
var _time := 0.0


func _ready() -> void:
	add_child(_mood)
	_mood.changed.connect(_on_mood_changed)
	var ground := MeshInstance3D.new()
	ground.mesh = Shapes.terrain(330.0, func(_at: Vector2) -> float: return 0.0)
	var grass := StandardMaterial3D.new()
	grass.albedo_color = _palette.color("grass")
	grass.roughness = 1.0
	ground.material_override = grass
	add_child(ground)
	add_child(_camera)
	_mood.change("summer", "clear", "noon", true)
	var who := _who()
	var place := 0
	for doing: String in _people.moves.data:
		_show(doing, who[doing], place)
		place += 1
	for i in WALKERS.size():
		_send(WALKERS[i], who, float(i) / WALKERS.size())
	for kind: String in _animals.data:
		_show_animal(kind)
	for i in RUNNERS.size():
		_send_animal(RUNNERS[i], float(i) / RUNNERS.size())
	if GESTURES_ARG in OS.get_cmdline_user_args():
		_show_gestures()
	_look()
	if DisplayServer.get_name() == "headless":
		_check()
		AnimalChecks.new(_animals).run(self)
		GestureChecks.new(_people).run(self, BODIES)
		StanceChecks.new(_people).run(self)
		print("moves: ready")
	elif SHOTS_ARG in OS.get_cmdline_user_args():
		_take()


func _process(delta: float) -> void:
	_time += delta
	_next_words()
	for i in _walkers.size():
		var way := _ways[i]
		# An even pace on an oval: the farther round a stretch is, the longer it takes.
		var stretch := Vector2(-sin(way), cos(way)) * _rounds[i]
		_ways[i] = way + _speeds[i] * delta / stretch.length()
		_walkers[i].position = Vector3(cos(way) * _rounds[i].x, 0.0, sin(way) * _rounds[i].y)
		_walkers[i].rotation.y = atan2(stretch.x, stretch.y)
	_look()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key.keycode == KEY_ESCAPE:
		get_tree().quit()
	elif key.keycode == KEY_A and key.pressed and not key.echo:
		_close = not _close
	elif key.keycode == KEY_G and key.pressed and not key.echo:
		_show_gestures()


func _show_gestures() -> void:
	if _gestures == null:
		_gestures = GestureShow.new(_people, _models, _name)
		add_child(_gestures)
	else:
		_gestures.visible = not _gestures.visible


func _look() -> void:
	var turn := sin(_time * 0.12) * 0.35
	var middle := Vector3(0.0, 0.2, 2.4)
	_camera.fov = 38.0
	if _gestures != null and _gestures.visible:
		_gestures.look(_camera, turn)
		return
	if _close:
		middle = ANIMALS_AT + Vector3((_actors.size() - 1) * ANIMALS_APART * 0.5, 0.3, 0.0)
		_camera.look_at_from_position(middle + Vector3(turn * 3.0, 3.2, 11.5), middle)
		return
	_camera.look_at_from_position(
		middle + Vector3(sin(turn) * 21.5, 12.5, cos(turn) * 21.5), middle
	)


func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_paints.recolor()


## Who does what, from the contact sheet.
func _who() -> Dictionary:
	var found := {}
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHEET))
	for page: Array in sheet.values():
		for tile: Array in page[1]:
			if tile[0] in _people.moves.data:
				found[tile[0]] = tile[3][0]["who"].duplicate()
				found[tile[0]].erase("still")
	return found


func _show(doing: String, who: Dictionary, place: int) -> void:
	var rows := ceili(float(_people.moves.data.size()) / ACROSS)
	# The last row has the big things, so it has fewer of them.
	var last := place / ACROSS == rows - 1
	var across := (_people.moves.data.size() - 1) % ACROSS + 1 if last else ACROSS
	var at := Vector3(
		(place % ACROSS - (across - 1) * 0.5) * APART.x * (float(ACROSS) / across if last else 1.0),
		0.0,
		(place / ACROSS - (rows - 1) * 0.5) * APART.y
	)
	var spot := Node3D.new()
	add_child(spot)
	spot.position = at
	if doing in BIG:
		spot.position.z += FORWARD
		spot.rotation_degrees.y = BIG[doing]
	var ahead := BOAT_SEAT if doing == "row" else 0.0
	var one := _people.place(spot, who, Vector3(0.0, SEATS.get(doing, 0.0), -ahead))
	for friend: Array in FRIENDS.get(doing, []):
		var animal := {"kind": friend[0], "doing": friend[3]}
		var beside := Vector3(friend[1].x, 0.0, friend[1].y)
		var model := _animals.place(spot, animal, beside, friend[2])
		if doing == "lead_animal":
			Lead.tie(_models, one, model)
	for thing: Array in THINGS.get(doing, []):
		var away: float = _people.moves.data[doing].get("away", 0.0) + thing[1].y
		var model := _models.place(spot, thing[0], Vector3(thing[1].x, 0.0, away), thing[2])
		for mesh: MeshInstance3D in ModelSet.meshes(model):
			if thing[3] and mesh.name.left(-5) not in thing[3]:
				mesh.free()
		if thing[0] == "open_fire":
			model.add_child(Fire.new(_palette))
	_name(spot, doing, 1.35)


func _name(spot: Node3D, text: String, up: float) -> void:
	var name_tag := Label3D.new()
	name_tag.name = "Name"
	name_tag.text = text
	name_tag.font_size = 44
	name_tag.outline_size = 14
	name_tag.outline_modulate = _palette.color("eyes")
	name_tag.pixel_size = 0.004
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.position = Vector3(0.0, up, 0.0)
	spot.add_child(name_tag)


func _show_animal(kind: String) -> void:
	var spot := Node3D.new()
	add_child(spot)
	spot.position = ANIMALS_AT + Vector3(_actors.size() * ANIMALS_APART, 0.0, 0.0)
	_actors.append(_animals.place(spot, {"kind": kind}, Vector3.ZERO, 35.0))
	_name(spot, kind, 0.95)


func _next_words() -> void:
	for i in _actors.size():
		var kind: String = _actors[i].get_meta("kind")
		var words := _animals.moves.words(kind)
		# Not all of them at the same moment.
		var word := words[int(_time / NEXT_AFTER + i * 0.37) % words.size()]
		_animals.moves.play(_actors[i], kind, word)
		(_actors[i].get_node("../Name") as Label3D).text = "%s: %s" % [kind, word]


func _send_animal(runner: Array, begins: float) -> void:
	var one := {"kind": runner[0], "coat": runner[1], "doing": runner[2], "start": begins}
	var model := _animals.place(self, one, Vector3.ZERO)
	var ahead := _animals.moves.metres(model, runner[0], runner[2])
	_walkers.append(model)
	_ways.append(begins * TAU)
	_rounds.append(ROUND + Vector2.ONE * FARTHER)
	_speeds.append(ahead / float(_animals.moves.move(runner[0], runner[2])["seconds"]))


func _send(walker: Array, who: Dictionary, begins: float) -> void:
	var one: Dictionary = who[walker[1]].duplicate()
	one.merge({"doing": walker[0], "size": walker[2], "start": begins}, true)
	var model := _people.place(self, one, Vector3.ZERO)
	var ahead := _people.moves.metres(model, walker[0], walker[2])
	_walkers.append(model)
	_ways.append(begins * TAU)
	# Whoever runs has their own way round, outside the animals.
	_rounds.append(ROUND + Vector2.ONE * (FARTHER * 2.0 if walker[0] == "run" else 0.0))
	_speeds.append(ahead / float(_people.moves.data[walker[0]]["seconds"]))


## Every movement for every size of body, and what's wrong with it.
func _check() -> void:
	if _people.moves.known("juggle") != Moves.QUIET:
		push_error("an unknown word has to be a quiet stand")
	_check_lead()
	_check_fire()
	_check_gifts()
	for problem in BigDayChecks.problems(self, _models):
		push_error(problem)
	for body in BODIES:
		var model := _people.place(self, {"size": body, "doing": "hold_baby"}, Vector3.ZERO)
		var holds: bool = _people.gestures.holds(model) == "both"
		if holds == ("child" in body):
			push_error("%s: only adults and elders hold a baby" % body)
		for doing: String in _people.moves.data:
			for problem in _people.moves.problems(model, doing, body):
				push_error("%s, %s: %s" % [doing, body, problem])
		for doing: String in Gestures.WALKS:
			var speed: float = (
				_people.moves.metres(model, doing, body) / _people.moves.data[doing]["seconds"]
			)
			print("moves: %s %s goes %.2f metres a second" % [body, doing, speed])
		_check_changes(model, body)
		_check_slopes(model, body)
		model.free()


## A rope goes from the hand to the neck, whatever the sizes, and only one at a time.
func _check_lead() -> void:
	for kind: String in ["sheep", "goose"]:
		var who := _people.place(self, {"size": "child", "doing": "lead_animal"}, Vector3.ZERO)
		var animal := _animals.place(self, {"kind": kind}, Vector3(0.4, 0.0, -1.0))
		Lead.tie(_models, who, animal)
		var rope := Lead.tie(_models, who, animal)
		var hand := People.skeleton(who)
		var neck := People.skeleton(animal)
		var from := hand.to_global(hand.get_bone_global_pose(hand.find_bone("wrist_right")).origin)
		var to := neck.to_global(neck.get_bone_global_pose(neck.find_bone("neck")).origin)
		var near := rope.to_global(Vector3.ZERO).distance_to(from)
		var far := rope.to_global(Vector3.BACK).distance_to(to)
		if near > 0.01 or far > 0.04:
			push_error("the rope misses the hand by %.2f and the %s by %.2f" % [near, kind, far])
		if _people.gestures.holds(who) != "right":
			push_error("whoever leads a %s has a hand full" % kind)
		Lead.untie(who)
		if _people.gestures.holds(who) != "none":
			push_error("the rope is still there")
		who.free()
		animal.free()


## A fire shows one state at a time, and what moves goes with it.
func _check_fire() -> void:
	var model := _models.place(self, "open_fire", Vector3.ZERO)
	var fire := Fire.new(_palette)
	model.add_child(fire)
	for state: String in Fire.STATES + ["burning"]:
		fire.show_state(state)
		for mesh: MeshInstance3D in ModelSet.meshes(model):
			if mesh.visible != (mesh.name.left(-5) in ["stones", state]):
				push_error("a %s fire doesn't go with %s" % [state, mesh.name])
		var light: OmniLight3D = fire.find_children("*", "OmniLight3D", true, false)[0]
		if light.visible == (state == "cold"):
			push_error("the light of a %s fire is wrong" % state)
	model.free()


## Trees that grow begin as nothing, only ever get bigger, and are whole at the end.
func _check_growing() -> void:
	var wood := Node3D.new()
	add_child(wood)
	var plants: Array[Node3D] = []
	for i in 6:
		plants.append(_models.place(wood, "tree" if i % 2 else "bush", Vector3(i * 2.0, 0.0, 0.0)))
	var growing := Growing.new(_palette, plants)
	wood.add_child(growing)
	var before := {}
	for step in ceili(Growing.SECONDS / 0.1) + 1:
		for mesh in wood.find_children("*", "MeshInstance3D", true, false) as Array[Node]:
			var grown: float = mesh.get_instance_shader_parameter("grown")
			if grown < before.get(mesh, 0.0) or (step == 0 and grown > 0.0):
				push_error("a tree has to grow from nothing, and never shrinks")
			before[mesh] = grown
		growing._process(0.1)
	if before.values().any(func(grown: float) -> bool: return grown < 1.0):
		push_error("a tree isn't whole at the end")
	if not growing.is_queued_for_deletion():
		push_error("growing has to end")
	wood.free()


## A gift ends up where it was put, and nothing is left of the light and the dust.
func _check_gifts() -> void:
	for kind: String in ["gift_crate", "gift_sack", "gift_bundle"]:
		var gift := _models.place(self, kind, Vector3(1.0, 0.4, -2.0), 30.0)
		var stands := gift.transform
		var landing := Landing.new(_palette)
		gift.add_child(landing)
		if gift.position.y < stands.origin.y + 1.0:
			push_error("%s doesn't come from above" % kind)
		for i in 40:
			landing._process(0.1)
			if gift.position.y < stands.origin.y - 0.001:
				push_error("%s goes into the ground" % kind)
		if not gift.transform.is_equal_approx(stands) or not landing.is_queued_for_deletion():
			push_error("%s isn't still where it was put" % kind)
		gift.free()
	_check_growing()
	var blessing := Blessing.new(_palette, Vector3(0.7, 1.2, 0.7))
	add_child(blessing)
	blessing._process(Blessing.SECONDS + 0.1)
	if not blessing.is_queued_for_deletion():
		push_error("a blessing has to end")
	var healing := Healing.new(_palette, 1.1)
	add_child(healing)
	var ray: Ray = healing.find_children("*", "MeshInstance3D", true, false)[0]
	var brightest := 0.0
	var last := ray.strong
	while not healing.is_queued_for_deletion():
		healing._process(0.05)
		brightest = maxf(brightest, ray.strong)
		if absf(ray.strong - last) > 0.15:
			push_error("the light of a healing flashes")
		last = ray.strong
	if brightest < 0.9 or last > 0.05:
		push_error("the light of a healing has to come and to go")
	# What stays on a blessed field, until the blessing is over.
	var glimmer := Glimmer.new(_palette, Vector3(7.0, 0.8, 6.0))
	add_child(glimmer)
	for i in 100:
		glimmer._process(0.1)
	if glimmer.is_queued_for_deletion():
		push_error("a blessed field has to go on glimmering")
	glimmer.end()
	for i in 100:
		glimmer._process(0.1)
	if not glimmer.is_queued_for_deletion():
		push_error("the lights on a field have to go when the blessing is over")


## Somebody is told to do something else, twice in each movement, for every pair there is. Their
## feet have to stay out of the ground on the way.
func _check_changes(model: Node3D, body: String) -> void:
	_people.moves.play(model, Moves.QUIET, body)
	var player: AnimationPlayer = model.get_node(Moves.PLAYER)
	var bones := People.skeleton(model)
	var feet: Feet = bones.get_node(Feet.NAME)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	bones.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var worst := 0.0
	var without := 0.0
	var pair := ""
	for from: String in _people.moves.data:
		for to: String in _people.moves.data:
			if from == to or "sit" in [_based(from), _based(to)]:
				continue
			for start: float in [0.3, 0.75]:
				_people.moves.play(model, from, body, start)
				player.advance(1.0)
				_people.moves.play(model, to, body)
				for step in 5:
					player.advance(0.1)
					bones.advance(0.1)
					# Otherwise it waits for the end of the frame.
					bones.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
					without = minf(without, feet.before)
					if feet.after < worst:
						worst = feet.after
						pair = "%s to %s" % [from, to]
	print("moves: %s changes, feet at %.3f, %.3f without help %s" % [body, worst, without, pair])
	if worst < -0.02:
		push_error("%s: a foot is %.2f under the ground from %s" % [body, -worst, pair])


## Everything that's done on the feet, on a slope of 20 degrees and across a step of 10
## centimetres, facing every way.
func _check_slopes(model: Node3D, body: String) -> void:
	var bones := People.skeleton(model)
	var feet: Feet = bones.get_node(Feet.NAME)
	feet.checks = true
	var grounds := {
		"a slope": func(x: float, _z: float) -> float: return x * tan(deg_to_rad(20.0)),
		"a step": func(x: float, _z: float) -> float: return 0.1 if x > 0.02 else 0.0,
	}
	for on: String in grounds:
		var worst := 0.0
		var who := ""
		_people.moves.stand_on(model, grounds[on])
		for doing: String in _people.moves.data:
			var move: Dictionary = _people.moves.data[doing]
			# Nobody kneels across a step: a bed, a sick person or a shore is on one level.
			var kneels: bool = on == "a step" and doing in ["plant", "tend", "watch_boats"]
			if kneels or not move.get("stands", true):
				continue
			_people.moves.play(model, doing, body)
			for i in 24:
				model.rotation_degrees.y = 45.0 * (i % 8)
				(model.get_node(Moves.PLAYER) as AnimationPlayer).advance(0.23)
				bones.advance(0.23)
				bones.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
				if feet.off > worst:
					worst = feet.off
					who = doing
		print("moves: %s on %s, a foot is off by %.3f (%s)" % [body, on, worst, who])
		if worst > 0.03:
			push_error("%s, %s: a foot is off by %.2f on %s" % [body, who, worst, on])


func _based(doing: String) -> String:
	return _people.moves.data[doing]["based"]


func _take() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var moving := await _frame_time()
	var players := find_children(Moves.PLAYER, "AnimationPlayer", true, false)
	for player: AnimationPlayer in players:
		player.pause()
	var still := await _frame_time()
	for player: AnimationPlayer in players:
		player.play()
	print(
		(
			"moves: %d people and animals, %.2f ms a frame, %.2f when they stand still"
			% [players.size(), moving, still]
		)
	)
	var viewport := SubViewport.new()
	viewport.size = PICTURE
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	_camera.reparent(viewport)
	_camera.make_current()
	for frame in 30:
		await RenderingServer.frame_post_draw
	var picture := viewport.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	var name := "moves" if _gestures == null else "gestures"
	picture.save_jpg(ProjectSettings.globalize_path("res://shots/%s.jpg" % name), 0.85)
	get_tree().quit()


func _frame_time() -> float:
	for frame in 60:
		await get_tree().process_frame
	var began := Time.get_ticks_usec()
	for frame in FRAMES:
		await get_tree().process_frame
	return (Time.get_ticks_usec() - began) / 1000.0 / FRAMES
