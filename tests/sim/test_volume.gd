extends GutTest
## The sliders for how loud it is (#529).

const Sounds := preload("res://client/sounds.gd")
const Volume := preload("res://client/volume.gd")

const SETTINGS := "user://gut_volume.cfg"


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS)


func after_each() -> void:
	DirAccess.remove_absolute(SETTINGS)
	for bus: String in Volume.NAMES:  # they belong to the whole program
		Sounds.set_volume(bus, 1.0)


func _loud(bus: String) -> float:
	var i := AudioServer.get_bus_index(bus)
	return 0.0 if AudioServer.is_bus_mute(i) else db_to_linear(AudioServer.get_bus_volume_db(i))


func test_each_slider_turns_its_own_part() -> void:
	var volume: Volume = add_child_autofree(Volume.new(SETTINGS))
	for bus: String in Volume.NAMES:
		assert_almost_eq(_loud(bus), 1.0, 0.001, bus)
	volume.sliders[Sounds.NATURE].value = 0.5
	assert_almost_eq(_loud(Sounds.NATURE), 0.5, 0.001)
	assert_almost_eq(_loud(Sounds.VILLAGE), 1.0, 0.001)
	volume.sliders[Sounds.VILLAGE].value = 0.0
	assert_eq(_loud(Sounds.VILLAGE), 0.0, "all the way down is off")


func test_it_is_remembered_next_to_the_other_settings() -> void:
	var settings := ConfigFile.new()
	settings.set_value("text", "bigger", 1.2)
	settings.save(SETTINGS)
	var volume: Volume = add_child_autofree(Volume.new(SETTINGS))
	volume.sliders[Volume.ALL].value = 0.25
	volume.sliders[Volume.ALL].drag_ended.emit(true)
	volume.away.button_pressed = false
	var next: Volume = add_child_autofree(Volume.new(SETTINGS))
	assert_almost_eq(next.sliders[Volume.ALL].value, 0.25, 0.001)
	assert_almost_eq(_loud(Volume.ALL), 0.25, 0.001, "from the start")
	assert_false(next.away.button_pressed)
	settings.load(SETTINGS)
	assert_eq(settings.get_value("text", "bigger"), 1.2)


func test_it_is_quiet_while_another_window_is_in_front() -> void:
	var volume: Volume = add_child_autofree(Volume.new(SETTINGS))
	volume.sliders[Volume.ALL].value = 0.5
	volume.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_eq(_loud(Volume.ALL), 0.0)
	volume.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_almost_eq(_loud(Volume.ALL), 0.5, 0.001)
	volume.away.button_pressed = false
	volume.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_almost_eq(_loud(Volume.ALL), 0.5, 0.001, "if he wants it so")
	volume.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
