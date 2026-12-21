extends Node
## Entry point for both the headless server and the PC client.
##
## Phase 0 only proves the project boots. Run with `-- --smoke-test`
## to print a marker and quit with exit code 0.

const SMOKE_TEST_ARG := "--smoke-test"


func _ready() -> void:
	if SMOKE_TEST_ARG in OS.get_cmdline_user_args():
		print("smoke-test: main scene ready (Godot %s)" % Engine.get_version_info().string)
		get_tree().quit(0)
