extends RefCounted
## Puts villagers in a scene: a body of the right size, the parts they wear, their own
## colours and a pose. What a trade wears and how a pose bends the bones is in people.json.
##
## Someone is a dictionary, and everything in it can be left out:
##   {"size": "adult", "trade": "farmer", "pose": "hold", "hair": "hair_bun", "cut": "dress",
##    "skin": 1, "hair_colour": 2, "top": "green", "legs": "timber", "family": "clothes_warm",
##    "with": "tool", "beard": true}
## `with` is what they hold: "tool", "load" or "none". Instead of a pose, `doing` is a word from
## moves.json: then they move, and hold what that work needs unless `with` says otherwise.
## `start` (0 to 1) is where in the movement they begin. Without it, it depends on where they
## stand, so a crowd isn't in step. `gesture` is a word from gestures.json, once on top.
## `seat` is the height of what they sit on, 0 for the ground.
## `cloak` is the one that was handed down to them, for those who wear it now: the colours of the
## patches on it, the first one first.
## `era` is the one whose clothes they wear, and `fine` is for those who are well off in it. With
## `half_cape` they wear that in place of the striped shoulders. dressed() puts all of it on.

const Palette := preload("res://client/look/palette.gd")
const ModelSet := preload("res://client/look/model_set.gd")
const Moves := preload("res://client/look/moves.gd")
const Gestures := preload("res://client/look/gestures.gd")
const Stances := preload("res://client/look/stances.gd")
const Poser := preload("res://client/look/poser.gd")

const FILE := "res://client/look/people.json"
## Where an adult holds things in both arms, and where a wreath sits.
const ARMS := Vector3(0.0, 0.445, 0.275)
const BROW := Vector3(0.0, 0.985, 0.0)
## How many patches there's room for, and what a cloak is worn instead of.
const PATCHES := 4
const UNDER_A_CLOAK: Array[String] = [
	"fur", "cape", "shawl", "straps", "puffs", "ruff", "half_cape"
]
## The line hangs from the rod only while they fish. Whoever carries one has it wound up.
const ROD := "rod"
const ROD_LINE := "rod_line"

var data: Dictionary
var moves: Moves
var gestures: Gestures
var stances: Stances

var _models: ModelSet
var _order: PackedStringArray


func _init(models: ModelSet, palette: Palette) -> void:
	_models = models
	_order = palette.order
	data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	moves = Moves.new(data)
	gestures = Gestures.new(data, moves)
	stances = Stances.new(moves, gestures)


func place(parent: Node3D, who: Dictionary, at: Vector3, turn := 0.0) -> Node3D:
	var body: String = who.get("size", "adult")
	var model := _models.place(parent, body, at, turn, who.get("scale", 1.0))
	var shown := parts(who)
	var own := Vector4i(
		_order.find("skin_%d" % who.get("skin", 2)),
		_order.find(who.get("hair_colour", "hair_elder" if body == "elder" else "hair_2")),
		_order.find(who.get("top", "clothes_cool")),
		_order.find(who.get("legs", "timber"))
	)
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		var part := mesh.name.left(-5)
		# Eyes open and shut, so the lids stay.
		if part not in shown and part != "lids":
			mesh.free()
			continue
		mesh.visible = part in shown
		mesh.set_instance_shader_parameter("person", 1.0)
		mesh.set_instance_shader_parameter("own", own)
		mesh.set_instance_shader_parameter(
			"own_accent", _order.find(who.get("family", "clothes_warm"))
		)
	sew_on(ModelSet.meshes(model), who)
	if who.has("doing"):
		var start: float = who.get("start", fposmod(at.x * 0.37 + at.z * 0.61, 1.0))
		moves.play(model, who["doing"], body, start, who.get("still", false), who.get("seat", 1.0))
	else:
		pose(model, who.get("pose", "stand"), body)
	for held: String in ["item", "wreath"]:
		if who.has(held):
			give(model, held, who[held])
	if who.has("gesture"):
		gestures.play(model, who["gesture"], body, null, who.get("gesture_at", -1.0))
	return model


## Gives the patches among these meshes their colours.
func sew_on(meshes: Array, who: Dictionary) -> void:
	var colours := patches(who)
	for mesh: MeshInstance3D in meshes:
		var part := String(mesh.name).left(-5)
		if colours.has(part):
			mesh.set_instance_shader_parameter("own_accent", _order.find(colours[part]))


## The patches somebody shows on their cloak, and the colour of each. There's room for the last
## four.
static func patches(who: Dictionary) -> Dictionary:
	var colours: Array = who.get("cloak", []).slice(-PATCHES)
	var found := {}
	for i in colours.size():
		found["patch_%d" % (i + 1)] = colours[i]
	return found


## Puts a model from items.py in someone's arms, or a wreath on their head. `parts` are the
## ones to show: `{"item": {"model": "food", "parts": ["basket", "fish"]}}`. Free what it returns
## to take the thing away again.
func give(model: Node3D, held: String, what: Dictionary) -> Node3D:
	var bones: Skeleton3D = skeleton(model)
	var size := bones.get_bone_global_rest(0).origin.y / Poser.ADULT_HIPS
	var bone := bones.find_bone("spine" if held == "item" else "neck")
	var place := ARMS if held == "item" else BROW
	var hook := BoneAttachment3D.new()
	hook.name = held.to_pascal_case()
	hook.bone_name = bones.get_bone_name(bone)
	bones.add_child(hook)
	var thing := _models.place(hook, what["model"], Vector3.ZERO)
	var rest := bones.get_bone_global_rest(bone)
	thing.transform = (
		rest.affine_inverse() * Transform3D(Basis.from_scale(Vector3.ONE * size), place * size)
	)
	for mesh: MeshInstance3D in ModelSet.meshes(thing):
		if what.has("parts") and mesh.name.left(-5) not in what["parts"]:
			mesh.free()
	return hook


## One thing of somebody's alone, like the hat of `who` in its own colours, where it would be if
## they stood there.
func only(parent: Node3D, who: Dictionary, part: String) -> Node3D:
	var model := _models.place(parent, who.get("size", "adult"), Vector3.ZERO)
	var colour := _order.find(who.get("family", "clothes_warm"))
	for mesh: MeshInstance3D in ModelSet.meshes(model):
		mesh.set_instance_shader_parameter("own_accent", colour)
		if mesh.name.left(-5) != part:
			mesh.free()
		else:
			mesh.visible = true
			mesh.set_instance_shader_parameter("person", 0.0)
	return model


## Somebody made up, for filling a village: the same numbers give the same person.
func someone(random: RandomNumberGenerator) -> Dictionary:
	var pick := func(from: Array) -> Variant: return from[random.randi() % from.size()]
	var colours: Dictionary = data["colours"]
	var who := {
		"size": pick.call(["adult", "adult", "adult", "adult", "elder", "child", "small_child"]),
		"skin": random.randi_range(1, 5),
		"hair_colour": pick.call(colours["hair"].slice(0, 4)),
		"top": pick.call(colours["top"]),
		"legs": pick.call(colours["legs"]),
		"family": pick.call(colours["family"]),
		"hair": pick.call(["hair_short", "hair_long", "hair_bun"]),
		"cut": pick.call(["tunic", "tunic", "dress"]),
	}
	match who["size"]:
		"adult":
			who["trade"] = pick.call(data["trades"].keys())
			who["pose"] = "hold"
			who["beard"] = who["cut"] == "tunic" and random.randf() < 0.3
		"elder":
			who["hair_colour"] = "hair_elder"
			who["with"] = "stick"
			who["pose"] = "hold"
			who["cut"] = pick.call(["robe", "dress"])
	return who


## The same person in the clothes of their era, by the table in people.json. The fine ones take the
## place of what a trade wears on top, and of its hat. What they hold still shows the trade.
func of_era(who: Dictionary) -> Dictionary:
	if not data["eras"].has(who.get("era", "")):
		return who
	var clothes: Dictionary = data["eras"][who["era"]][
		"fine" if who.get("fine", false) else "plain"
	]
	var trade: Dictionary = data["trades"].get(who.get("trade", ""), {})
	var found := who.duplicate()
	var cut: String = who.get("cut", "tunic")
	cut = clothes["cuts"].get(cut, cut)
	found["cut"] = cut
	var hat: String = who.get("hat", trade.get("hat", ""))
	if hat and clothes["hats"].has(cut):
		# The round hood is only for grown-ups.
		hat = "beret" if "child" in who.get("size", "adult") else clothes["hats"][cut]
	found["hat"] = hat
	var wears: Array = who.get("wears", trade.get("wears", [])).filter(
		func(part: String) -> bool: return part not in clothes["without"]
	)
	for part: String in clothes["wears"].get(cut, []):
		wears.append("half_cape" if part == "puffs" and who.get("half_cape", false) else part)
	found["wears"] = wears
	# So that nobody is dressed twice.
	found.erase("era")
	return found


## The same person, dressed by the tables in people.json: for their era, then the season, then what
## the weather adds. Snow is rain in winter, and needs nothing more than winter does. A wreath
## stays on, except under a hood.
func dressed(who: Dictionary, season: String, weather := "clear") -> Dictionary:
	# A wreath takes the place of a hat, except one that was asked for.
	var chosen: String = who.get("hat", "")
	who = of_era(who)
	var trade: Dictionary = data["trades"].get(who.get("trade", ""), {})
	var found := who.duplicate()
	var hat: String = who.get("hat", trade.get("hat", ""))
	var wears: Array = who.get("wears", trade.get("wears", [])).duplicate()
	for when: String in [season, "" if season == "winter" else weather]:
		if not data["weather"].has(when):
			continue
		var clothes: Dictionary = data["weather"][when]
		hat = clothes["hats"].get(hat, clothes["hats"].get("*", hat))
		wears = wears.filter(func(part: String) -> bool: return part not in clothes["without"])
		wears.append_array(
			clothes["wears"].filter(func(part: String) -> bool: return part not in wears)
		)
	if who.has("wreath"):
		# Only a hood hides it. Otherwise the wreath stays, in place of a hat.
		if hat == "hood":
			found.erase("wreath")
		else:
			hat = chosen
	found["hat"] = hat
	found["wears"] = wears
	return found


## The parts somebody shows, from their trade and their own looks.
func parts(who: Dictionary) -> Array[String]:
	var trade: Dictionary = data["trades"].get(who.get("trade", ""), {})
	var move := {}
	if who.has("doing"):
		move = moves.data[moves.known(who["doing"], who.get("size", "adult"))]
	var hat: String = who.get("hat", trade.get("hat", ""))
	if move.get("bareheaded", false):
		hat = ""
	var hair: String = who.get("hair", "hair_short")
	if hat in data["covers_hair"]:
		hair = "hair_fringe"
	var shown: Array[String] = ["body", who.get("cut", "tunic"), hair]
	shown.append_array(who.get("wears", trade.get("wears", [])))
	if who.has("cloak"):
		shown = shown.filter(func(part: String) -> bool: return part not in UNDER_A_CLOAK)
		shown.append("cloak")
		shown.append_array(patches(who).keys())
	if hat:
		shown.append(hat)
	elif hair != "hair_ring":
		shown.append("hair_top")
	if who.get("beard", false):
		shown.append("beard")
	var held: String = who.get("with", move.get("with", "tool"))
	if held in ["tool", "load"]:
		held = trade.get(held, "")
	if held not in ["", "none"]:
		shown.append(held)
	if held == ROD and move.get("with", "") == ROD:
		shown.append(ROD_LINE)
	if who.get("eyes_shut", move.get("eyes_shut", false)):
		shown.append("lids")
	return shown


## Puts somebody in a pose from people.json, or lets them do something from moves.json.
func pose(model: Node3D, name: String, body: String) -> void:
	Poser.put(skeleton(model), data["poses"][name], data["bodies"].get(body, {}))


static func skeleton(model: Node3D) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]
