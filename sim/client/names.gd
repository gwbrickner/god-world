extends RefCounted
## The names in the 3D world: all of them small and one size, however far away. A name is there
## as a whole or not at all, so it's drawn in front of everything.

const PIXEL_SIZE := 0.00072
const FONT_SIZE := 32
const OUTLINE := 8

## People's names fade out from here on, in metres.
const FADES_AT := 70.0
const FADES_OVER := 20.0

## A villager this close to the mouse shows their name: a share of the window's height.
const NEAR_MOUSE := 0.11


static func label(text: String) -> Label3D:
	var made := Label3D.new()
	made.text = capital(text)
	made.font_size = FONT_SIZE
	made.outline_size = OUTLINE
	made.pixel_size = PIXEL_SIZE
	made.fixed_size = true
	made.no_depth_test = true
	made.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	made.visible = false
	return made


static func fade(made: Label3D) -> void:
	made.visibility_range_end = FADES_AT + FADES_OVER
	made.visibility_range_end_margin = FADES_OVER
	made.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## How far from the mouse a spot in the world is drawn, in pixels. INF behind the camera.
static func distance(mouse: Vector2, spot: Vector3, camera: Camera3D) -> float:
	if camera.is_position_behind(spot):
		return INF
	return camera.unproject_position(spot).distance_to(mouse)


## "The storehouse" as it is, and "storehouse" with a big letter.
static func capital(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)
