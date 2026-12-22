extends "res://addons/gut/hook_script.gd"
## Runs before the tests (unit.sh). Every new world gets the same id, and so the same luck with
## accidents and the like. Otherwise a test over some days would fail now and then.

const World := preload("res://world.gd")


func run() -> void:
	World.fixed_id = "test"
