extends Node3D
## How a village begins on the beach, as the app shows it (#385, decision 0063). The campfire in
## the middle burns or glows, there's a lantern in the wreck while people sleep in it, and once
## the sim has taken the wreck away, one still sees it come apart over some hours.

const Fire := preload("res://client/look/fire.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const ViewModel := preload("res://client/view_model.gd")

const WRECK := "wreck"
const SLEEP := "sleep"
const WALLS := "walls"
const SETTLED_FROM := 2

## What's left of the wreck, and until so many minutes of the game after it was given up.
## Placeholders.
const STAGES := [["full", 60], ["half", 300], ["low", 600]]

## The fire is let down in the small hours, from the first to the second, and in the rain.
## Placeholders.
const LOW_FROM := 1.0
const LOW_TO := 5.0
const PUTS_IT_DOWN: Array[String] = ["rain", "storm"]
## How much light it gives by day and at night.
const BY_DAY := 1.0
const AT_NIGHT := 2.2
const DARK := 0.3

var _remains: PlacedModel
var _since := 0  # the tick when the wreck was given up
var _visit := 0


## Whether this place is the campfire, which stands where other villages have their well.
static func is_campfire(shape: Node3D) -> bool:
	return shape is PlacedModel and Fire.STATES[0] in (shape as PlacedModel).parts()


## Shipwrecked people have nothing to put around their fire until the second house stands.
static func has_nothing(shapes: Dictionary) -> bool:
	var houses := 0
	for shape: Node3D in shapes.values():
		houses += int(shape is PlacedModel and WALLS in (shape as PlacedModel).parts())
	return houses < SETTLED_FROM and shapes.values().any(is_campfire)


static func light(campfire: PlacedModel, library: ModelLibrary) -> void:
	campfire.add_child(Fire.new(library.materials().palette, Fire.CAMP))


## Takes over the wreck, which isn't a place any more.
func take_apart(wreck: PlacedModel, model: ViewModel) -> void:
	_clear()
	_remains = wreck
	_since = model.tick
	_visit = model.visit
	wreck.get_child(0).visible = false  # its name
	wreck.show_lamp(false)
	wreck.show_part(PlacedModel.GOODS, false)
	wreck.reparent(self, false)


## Once for every snapshot, and when the light changes. `dark` is from 0 to 1.
func show_all(model: ViewModel, shapes: Dictionary, dark: float) -> void:
	for shape: Node3D in shapes.values():
		if is_campfire(shape):
			_tend(shape.get_node("Fire") as Fire, model, dark)
	if WRECK in shapes and shapes[WRECK] is PlacedModel:
		var sleeps := model.villagers.values().any(
			func(one: ViewModel.Villager) -> bool: return one.place == WRECK and one.doing == SLEEP
		)
		(shapes[WRECK] as PlacedModel).show_lamp(sleeps and dark > DARK)
	if _remains != null:
		_show_remains(model)


static func _tend(fire: Fire, model: ViewModel, dark: float) -> void:
	var state := "burning"
	var hour := model.hour()
	if model.villagers.is_empty():
		state = "cold"
	elif hour >= LOW_FROM and hour < LOW_TO or model.weather.get("kind", "") in PUTS_IT_DOWN:
		state = "glowing"
	fire.bright = lerpf(BY_DAY, AT_NIGHT, dark)
	if fire.state != state:
		fire.show_state(state)


## Nobody who connects later sees it: they get the beach as it is.
func _show_remains(model: ViewModel) -> void:
	for stage: Array in STAGES:
		if _visit == model.visit and model.tick - _since < stage[1]:
			_remains.show_state(stage[0])
			return
	_clear()


func _clear() -> void:
	if _remains != null:
		_remains.queue_free()
		_remains = null
