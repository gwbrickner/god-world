extends SubViewport
## Takes a small picture of any villager, from their own model, in their own light, so it looks the
## same at night and in a storm. It's round, with a bit of sky and hill behind. Frames.face puts the
## ring round it.
##   var portrait := Portrait.new(palette)
##   add_child(portrait)
##   var model := people.place(portrait.stage, who, Vector3.ZERO)
##   var face: Texture2D = await portrait.take(model, "child")
## A villager from elsewhere may be given too. Either way they're freed afterwards.

const Palette := preload("res://client/look/palette.gd")
const Frames := preload("res://client/look/frames.gd")

const SIZE := 256
## The middle of the picture above the ground and how much of the villager is on it, in metres,
## for each body.
const LOOKS := {
	"adult": [0.96, 0.75],
	"elder": [0.88, 0.75],
	"child": [0.66, 0.62],
	"small_child": [0.49, 0.54],
}
const LENS := 22.0
## Only portraits are on this layer, so painted.gdshaderinc knows one by its camera.
const LAYER := 1 << 19
## From a little to the side and a little above.
const FROM := Vector3(0.30, 0.10, 1.0)

var stage := Node3D.new()

var _camera := Camera3D.new()
var _behind: Image
var _is_busy := false


func _init(palette: Palette) -> void:
	size = Vector2i.ONE * SIZE
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var light := DirectionalLight3D.new()
	light.light_color = palette.hour_color("noon", "sun")
	light.rotation_degrees = Vector3(-38, 34, 0)
	light.light_energy = 0.92
	light.shadow_enabled = true
	light.layers = LAYER
	add_child(light)
	var air := Environment.new()
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = palette.hour_color("noon", "above")
	air.ambient_light_energy = 0.62
	var world := WorldEnvironment.new()
	world.environment = air
	add_child(world)
	_camera.fov = LENS
	_camera.cull_mask = LAYER
	add_child(_camera)
	add_child(stage)


## Several may be asked for at once: they take turns.
func take(model: Node3D, body := "adult") -> Texture2D:
	if DisplayServer.get_name() == "headless":
		# Nothing is ever drawn, so there's nothing to wait for.
		model.free()
		return PlaceholderTexture2D.new()
	model.hide()
	while _is_busy:
		await get_tree().process_frame
	_is_busy = true
	model.show()
	var look: Array = LOOKS.get(body, LOOKS["adult"])
	if model.get_parent() == null:
		stage.add_child(model)
	elif model.get_parent() != stage:
		model.reparent(stage, false)
	model.transform = Transform3D.IDENTITY
	for mesh: VisualInstance3D in model.find_children("*", "VisualInstance3D", true, false):
		mesh.layers = LAYER
	var middle := Vector3(0.0, look[0], 0.0)
	var far: float = look[1] / 2.0 / tan(deg_to_rad(LENS / 2.0))
	_camera.look_at_from_position(middle + FROM.normalized() * far, middle)
	_camera.make_current()
	render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var picture := get_texture().get_image()
	model.free()
	_is_busy = false
	if _behind == null:
		_behind = Frames.part("behind").get_image()
		_behind.convert(Image.FORMAT_RGBA8)
		_behind.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	picture.convert(Image.FORMAT_RGBA8)
	var face := _behind.duplicate() as Image
	face.blend_rect_mask(picture, _behind, Rect2i(0, 0, SIZE, SIZE), Vector2i.ZERO)
	face.generate_mipmaps()
	return ImageTexture.create_from_image(face)
