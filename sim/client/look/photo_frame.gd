extends Control
## A photo of the village on a torn sheet of parchment: what grows in the season climbs round its
## corners, his line and the date are written under it, and the god's wax seal is on it.
##   var frame := PhotoFrame.new(title_font)
##   frame.show_photo(photo, "autumn")          # `photo` is an Image, of any size
##   frame.write("The first bread", "Autumn, day 4, year 2")
##   var whole: Image = await frame.picture(self)

const Frames := preload("res://client/look/frames.gd")

const PAPER := Color("f3e6c8")
const EDGE := Color("dcc597")
const RIM := Color("a98f62")
const INK := Color("3b2f25")
## All of this is for a photo whose shorter side is 1080, and grows with it.
const FOR := 1080.0
const BORDER := 104.0
const UNDER := 216.0
const TORN := 7.0
const STEP := 24.0
const LINE_SIZE := 74
const SMALLEST := 40
const DATE_SIZE := 44
## Where the photo's corner is in the drawing of what grows round it (PHOTO_CORNER in ui/draw.py).
const CORNER := 76.0
## The line stays this far away from the corner's leaves and from the seal.
const CLEAR := 262.0

var line := ""
var date := ""

var _font: Font
var _photo: Texture2D
# Held here: what's only drawn and not kept is gone before it reaches the screen.
var _grown: Texture2D
var _seal := Frames.part("photo_seal")
var _much := 1.0
var _sheet := PackedVector2Array()
var _inner := PackedVector2Array()


func _init(font: Font) -> void:
	_font = font
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func show_photo(photo: Image, season: String) -> void:
	_photo = ImageTexture.create_from_image(photo)
	_grown = Frames.part("photo_" + season)
	_much = minf(photo.get_width(), photo.get_height()) / FOR
	size = photo.get_size() as Vector2 + Vector2(BORDER * 2.0, BORDER + UNDER) * _much
	custom_minimum_size = size
	# The same photo tears the same way each time it's drawn.
	_sheet = _torn(2.0, 7)
	_inner = _torn(9.0, 11)
	queue_redraw()


func write(his_line: String, the_date: String) -> void:
	line = his_line.strip_edges()
	date = the_date
	queue_redraw()


## Where the photo is on the sheet.
func opening() -> Rect2:
	return Rect2(Vector2.ONE * BORDER * _much, _photo.get_size())


## His line in as many rows as it needs, and how large its letters are: [rows, size].
func fitted() -> Array:
	var room := size.x - 2.0 * CLEAR * _much
	var letters := roundi(LINE_SIZE * _much)
	while letters > SMALLEST * _much and _wide(line, letters) > room:
		letters -= 1
	if _wide(line, letters) <= room:
		return [[line], letters]
	var rows := [""]
	for word in line.split(" ", false):
		var longer: String = (rows[-1] + " " + word).strip_edges()
		if rows[-1] != "" and _wide(longer, letters) > room:
			rows.append(word)
		else:
			rows[-1] = longer
	if rows.size() > 2:
		rows = [rows[0], rows[1] + "…"]
	while _wide(rows[-1], letters) > room and rows[-1].length() > 2:
		rows[-1] = rows[-1].left(-2) + "…"
	return [rows, letters]


## All of it as one picture, see-through round the torn edges. `parent` is any node in the tree.
func picture(parent: Node) -> Image:
	var view := SubViewport.new()
	view.size = size.ceil()
	view.transparent_bg = true
	view.disable_3d = true
	view.msaa_2d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(view)
	var before := get_parent()
	if before:
		before.remove_child(self)
	view.add_child(self)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var made := view.get_texture().get_image()
	view.remove_child(self)
	if before:
		before.add_child(self)
	view.queue_free()
	return made


func _wide(text: String, letters: int) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x


## The edge of a sheet torn along a ruler, `inset` from the edge.
func _torn(inset: float, luck: int) -> PackedVector2Array:
	var draw := RandomNumberGenerator.new()
	draw.seed = luck
	var edge := PackedVector2Array()
	var from := Vector2.ONE * (inset + TORN) * _much
	var to := size - from
	var corners := [from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)]
	var off := 0.0
	for side in 4:
		var start: Vector2 = corners[side]
		var way: Vector2 = corners[(side + 1) % 4] - start
		var out := way.normalized().orthogonal()
		var steps := roundi(way.length() / (STEP * _much))
		for i in steps:
			off = lerpf(off, draw.randf_range(-TORN, TORN), 0.55) * _much
			# Corners are worn round.
			var near := minf(i, steps - i) * STEP
			var worn := 16.0 * maxf(1.0 - near / 44.0, 0.0) ** 2.0 * _much
			edge.append(start + way * i / steps + out * (off - worn))
	return edge


func _draw() -> void:
	if not _photo:
		return
	draw_colored_polygon(_sheet, EDGE)
	draw_colored_polygon(_inner, PAPER)
	_stains()
	var closed := _sheet.duplicate()
	closed.append(_sheet[0])
	draw_polyline(closed, RIM, 2.5 * _much, true)
	var photo := opening()
	# Lines with a pen, a thin one outside a thick one.
	draw_rect(photo.grow(15.0 * _much), Color(INK, 0.55), false, 2.0 * _much)
	draw_rect(photo.grow(5.0 * _much), INK, false, 5.0 * _much)
	draw_texture_rect(_photo, photo, false)
	_corners(photo)
	_words(photo)
	var large := _seal.get_size() * 1.12 * _much
	draw_texture_rect(_seal, Rect2(photo.end - large * Vector2(0.78, 0.27), large), false)


## Old paper isn't the same colour everywhere.
func _stains() -> void:
	var spots := RandomNumberGenerator.new()
	spots.seed = 5
	for i in 14:
		var at := Vector2(spots.randf(), spots.randf_range(0.0, 0.16))
		if i % 3 > 0:
			at.y = 1.0 - at.y * 0.6
		var middle := (at * size).clamp(
			Vector2.ONE * 70.0 * _much, size - Vector2.ONE * 70.0 * _much
		)
		var wide := spots.randf_range(24.0, 56.0) * _much
		for ring in 6:
			draw_circle(middle, wide * (1.0 - ring * 0.14), Color(EDGE, 0.07))


func _corners(photo: Rect2) -> void:
	var ends := [photo.position, Vector2(photo.end.x, photo.position.y)]
	ends.append(Vector2(photo.position.x, photo.end.y))
	for i in 3:
		var turn := Vector2(-1.0 if i == 1 else 1.0, -1.0 if i == 2 else 1.0) * _much
		draw_set_transform(ends[i], 0.0, turn)
		draw_texture(_grown, -Vector2.ONE * CORNER)
	draw_set_transform(Vector2.ZERO)


func _words(photo: Rect2) -> void:
	var rows := fitted()
	var letters: int = rows[1]
	var small := roundi(DATE_SIZE * _much)
	var high := small * 1.1
	if line != "":
		high += rows[0].size() * letters * 1.08
	var room := size.y - photo.end.y - 40.0 * _much
	var y := photo.end.y + 20.0 * _much + (room - high) / 2.0
	if line != "":
		for row: String in rows[0]:
			_centred(row, y + letters * 0.82, letters, INK)
			y += letters * 1.08
	_centred(date, y + small * 0.86, small, Color(INK, 0.8))


func _centred(text: String, y: float, letters: int, paint: Color) -> void:
	draw_string(_font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, letters, paint)
