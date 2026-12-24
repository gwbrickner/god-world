extends RefCounted
## How a building site is going, in plain words and as a bar. Graeson: "i dont like how the
## percentages are its confusing" (#726), so there's no number.

const Names := preload("res://client/names.gd")

const SIZE := Vector2i(120, 14)
const STEPS := 24
const BACK := Color("3b2f25")
const EMPTY := Color("e7d7b2")
const FULL := Color("6f9554")
## So far under the middle of the name, in pixels.
const BELOW := -46.0

static var _pictures := {}  # step -> its picture


## `counts` says also how much is missing.
static func of(project: Dictionary, counts := false) -> String:
	var builders: Array = project.get("builders", [])
	var missing: Dictionary = project.get("missing", {})
	if not builders.is_empty():
		return "being built"
	if missing.is_empty():
		return "nobody is working on it"
	var items := PackedStringArray()
	for item: String in missing:
		var words := item.replace("_", " ")
		items.append("%d %s" % [missing[item], words] if counts else words)
	return "waiting for %s" % (", ".join(items) if counts else items[0])


## Under a name in the 3D world, and as small as that however far away.
static func bar() -> Sprite3D:
	var made := Sprite3D.new()
	made.name = "Bar"
	made.pixel_size = Names.PIXEL_SIZE
	made.fixed_size = true
	made.no_depth_test = true
	made.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	made.offset = Vector2(0.0, BELOW)
	made.render_priority = 1
	return made


static func show_bar(made: Sprite3D, share: float) -> void:
	made.texture = _picture(clampi(roundi(share * STEPS), 0, STEPS))


## Round at both ends, with a dark line around it.
static func _picture(step: int) -> Texture2D:
	if step not in _pictures:
		var image := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		var reach := SIZE.y / 2.0
		for i in SIZE.x * SIZE.y:
			var pixel := Vector2(i % SIZE.x + 0.5, i / SIZE.x + 0.5)
			var nearest := Vector2(clampf(pixel.x, reach, SIZE.x - reach), reach)
			var inside := reach - pixel.distance_to(nearest)
			var color := FULL if pixel.x < SIZE.x * step / float(STEPS) else EMPTY
			color = color.lerp(BACK, 1.0 - clampf(inside - 2.0, 0.0, 1.0))
			color.a = clampf(inside, 0.0, 1.0)
			image.set_pixel(i % SIZE.x, i / SIZE.x, color)
		_pictures[step] = ImageTexture.create_from_image(image)
	return _pictures[step]
