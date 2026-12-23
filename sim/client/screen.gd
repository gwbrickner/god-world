extends RefCounted
## The app's window (#454): it fills the screen without a border, F11 switches to a window and
## back, and next time it opens the way it was left, on the same screen.

const SECTION := "window"
const FILLS := "fills_screen"
const SCREEN := "screen"
const RECT := "rect"
const MAXIMIZED := "maximized"

## All windows fit in this, also with the biggest text.
const SMALLEST := Vector2i(1280, 720)
## A window that was never set by hand takes this much of the screen.
const SHARE := 0.75
## The windows in it are made for this height, and larger in a higher one, in these steps. At 1080
## that's about as large as in the artist's picture (art/look_test/shots/windows.jpg).
const MADE_FOR := 864.0
const SCALE_STEP := 0.25
## Side by side they need this width, so an upright screen makes them no larger than fits.
const NEEDS_WIDTH := 1080.0
## Whoever starts it with one of these wants that and not what's remembered.
const ARGUMENTS: Array[String] = ["--resolution", "--windowed", "-w", "--fullscreen", "-f"]


static func is_chosen_by(arguments: PackedStringArray) -> bool:
	return ARGUMENTS.any(func(one: String) -> bool: return one in arguments)


## How the window should be: {fills_screen, screen, rect, maximized}. `screens` is the room of
## each one. What's saved for a screen that isn't there anymore goes to the first one.
static func plan(settings: ConfigFile, screens: Array[Rect2i]) -> Dictionary:
	var screen := int(settings.get_value(SECTION, SCREEN, 0))
	if screen < 0 or screen >= screens.size():
		screen = 0
	var room := screens[screen]
	var rect: Rect2i = settings.get_value(SECTION, RECT, Rect2i())
	if rect.size.x < SMALLEST.x or rect.size.y < SMALLEST.y or not room.intersects(rect):
		rect.size = Vector2i((Vector2(room.size) * SHARE).round())
		rect.position = room.position + (room.size - rect.size) / 2
	return {
		FILLS: bool(settings.get_value(SECTION, FILLS, true)),
		SCREEN: screen,
		RECT: rect,
		MAXIMIZED: bool(settings.get_value(SECTION, MAXIMIZED, false)),
	}


static func scale_for(size: Vector2i) -> float:
	var by_width := floorf(size.x / NEEDS_WIDTH / SCALE_STEP) * SCALE_STEP
	return maxf(minf(snappedf(size.y / MADE_FOR, SCALE_STEP), by_width), 1.0)


## In a window as high as a screen everything is as large as on it, and smaller in a small one.
static func fit(window: Window) -> void:
	window.content_scale_factor = scale_for(window.size)


## Opens the window the way it was left.
static func open(window: Window, settings_path: String) -> void:
	var screens: Array[Rect2i] = []
	for i in DisplayServer.get_screen_count():
		screens.append(DisplayServer.screen_get_usable_rect(i))
	var how := plan(_read(settings_path), screens)
	window.min_size = SMALLEST
	window.current_screen = how[SCREEN]
	if not window.size_changed.is_connected(fit.bind(window)):
		window.size_changed.connect(fit.bind(window))
	_put(window, how)
	fit(window)


## F11: from the whole screen to a window, or back.
static func switch(window: Window, settings_path: String) -> void:
	remember(window, settings_path)
	var settings := _read(settings_path)
	settings.set_value(SECTION, FILLS, not settings.get_value(SECTION, FILLS, true))
	settings.save(settings_path)
	open(window, settings_path)


## Writes down how the window is now.
static func remember(window: Window, settings_path: String) -> void:
	if window.mode == Window.MODE_MINIMIZED:
		return
	var settings := _read(settings_path)
	var fills := window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	settings.set_value(SECTION, FILLS, fills)
	settings.set_value(SECTION, SCREEN, window.current_screen)
	if not fills:
		settings.set_value(SECTION, MAXIMIZED, window.mode == Window.MODE_MAXIMIZED)
	if window.mode == Window.MODE_WINDOWED:
		settings.set_value(SECTION, RECT, Rect2i(window.position, window.size))
	settings.save(settings_path)


static func _put(window: Window, how: Dictionary) -> void:
	if how[FILLS]:
		window.mode = Window.MODE_FULLSCREEN  # without a border, and other windows can be over it
	else:
		window.mode = Window.MODE_WINDOWED
		window.position = how[RECT].position
		window.size = how[RECT].size
		if how[MAXIMIZED]:
			window.mode = Window.MODE_MAXIMIZED


static func _read(settings_path: String) -> ConfigFile:
	var settings := ConfigFile.new()
	settings.load(settings_path)  # there's no file the first time
	return settings
