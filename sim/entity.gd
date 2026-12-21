extends RefCounted
## Base class for everything in the world that is saved: villagers, places...
##
## A subclass says what it saves in `save_state()` and takes it back in
## `load_state()`, and its kind is registered with `World.register_kind()`.
## The save code never needs to know about it.
##
## State is stored as JSON, so loading an identical world has two rules:
## - JSON has one number type. Every number comes back as a float; convert
##   ints back with `int()`.
## - Keep real numbers in 32-bit floats (Vector2, Vector3 and
##   PackedFloat32Array hold them). Godot's JSON parser is off by a hair for
##   about 1 in 10 full 64-bit floats; 32-bit ones come back exactly.

var id := ""
var kind := ""


## Runs one tick. Called by the world only.
func step(_world: RefCounted) -> void:
	pass


func save_state() -> Dictionary:
	return {}


func load_state(_state: Dictionary) -> void:
	pass
