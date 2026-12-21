extends SceneTree
## Starts the PC client the way a player does, from the main scene, and quits
## once it shows the villagers and the inspector has one's details. Exit code 1
## if that takes over 20 seconds.
##
##   godot --headless --path sim -s <this file> -- --connect 127.0.0.1:<port>

const GIVE_UP_MSEC := 20_000

var _client: Node


func _initialize() -> void:
	root.add_child(load("res://main.tscn").instantiate())


func _process(_delta: float) -> bool:
	if _client == null:
		_client = root.get_child(-1).get_child(0)
	if _client.model.selected.is_empty() and "ana" in _client.model.villagers:
		_client.select("ana")
	if not _client.model.details.is_empty():
		var count: int = _client.model.villagers.size()
		print("client app: %d villagers, inspecting %s" % [count, _client.model.details["name"]])
		quit(0)
	elif Time.get_ticks_msec() > GIVE_UP_MSEC:
		printerr("ERROR: gave up: %s" % _client.status_text())
		quit(1)
	return false
