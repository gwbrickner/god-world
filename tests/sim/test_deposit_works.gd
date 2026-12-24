extends GutTest
## What moves at the crane, the clay mill and the mine (#727).

const DepositWorks := preload("res://client/look/deposit_works.gd")


func _built(name: String) -> Node3D:
	return add_child_autofree(
		(load("res://models/medieval/%s.glb" % name) as PackedScene).instantiate()
	)


func _middle(building: Node3D, part: String) -> Vector3:
	var mesh: MeshInstance3D = building.find_child(part + "_lod0", true, false)
	return mesh.transform * mesh.mesh.get_aabb().get_center()


func _box(building: Node3D, part: String) -> AABB:
	var mesh: MeshInstance3D = building.find_child(part + "_lod0", true, false)
	return mesh.transform * mesh.mesh.get_aabb()


func test_the_wheel_turns_under_whoever_walks_in_it() -> void:
	var crane := _built("quarry_crane")
	var works := DepositWorks.new(crane)
	assert_eq(works.doing(), "walk")
	var tread := works.stand().origin
	var wheel: Node3D = crane.find_child("wheel_lod0", true, false)
	works.go(0.1)
	var moved := wheel.transform * tread - tread
	assert_almost_eq(moved.x, -0.1, 0.01, "the plank goes back as far as they step ahead")
	assert_gt(works.stand().basis.z.x, 0.99, "and they face that way")
	assert_eq(works.stand().origin, tread, "they stay at its foot")


func test_the_crane_takes_a_block_to_the_pile() -> void:
	var crane := _built("quarry_crane")
	var works := DepositWorks.new(crane)
	var from := _middle(crane, "load")
	assert_lt(_box(crane, "load").position.y, 0.06, "it lies in front of the rock")
	works.go(DepositWorks.ROUND * 0.42)
	assert_almost_eq(_middle(crane, "load").y - from.y, DepositWorks.LIFTS, 0.01)
	works.go(DepositWorks.ROUND * 0.40)
	var there := _box(crane, "load")
	assert_almost_eq(there.get_center().x, -1.06, 0.12, "over the first block of the pile")
	assert_almost_eq(there.get_center().z, 1.22, 0.12)
	assert_almost_eq(there.position.y, 0.48, 0.05, "and on it, not in it")
	var sling: Node3D = crane.find_child("sling_lod0", true, false)
	assert_false(sling.visible, "the hook goes back without it")


func test_the_rope_always_reaches_the_hook() -> void:
	var crane := _built("quarry_crane")
	var works := DepositWorks.new(crane)
	for i in 80:
		works.go(DepositWorks.ROUND / 40.0)
		var rope := _box(crane, "rope")
		var hook := _box(crane, "hook")
		assert_between(rope.position.y - hook.end.y, -0.06, 0.03)
		assert_almost_eq(rope.end.y, DepositWorks.TIP, 0.03, "and hangs from the tip")
		assert_almost_eq(rope.get_center().x, hook.get_center().x, 0.06)


## Nothing jumps from one frame to the next, except what's too small to see.
func test_nothing_jumps() -> void:
	for name: String in ["quarry_crane", "clay_works", "mine"]:
		var building := _built(name)
		var works := DepositWorks.new(building)
		var before := {}
		var stood := works.stand().origin
		for i in 900:
			works.go(0.04)
			for mesh: MeshInstance3D in building.find_children(
				"*_lod0", "MeshInstance3D", true, false
			):
				var size := mesh.transform.basis.get_scale().x if mesh.visible else 0.0
				var at := mesh.transform * mesh.mesh.get_aabb().get_center()
				var last: Array = before.get(mesh, [at, size])
				before[mesh] = [at, size]
				if mesh.name.begins_with("sling") or minf(size, last[1]) < 0.3:
					continue
				assert_lt(at.distance_to(last[0]), 0.16, "%s of %s" % [mesh.name, name])
			var now := works.stand().origin
			assert_lt(now.distance_to(stood), 0.7, "whoever moves it at " + name)
			stood = now
			if is_failing():
				return


func test_the_cart_goes_in_empty_and_comes_out_full() -> void:
	var mine := _built("mine")
	var works := DepositWorks.new(mine)
	var ore: Node3D = mine.find_child("ore_lod0", true, false)
	works.go(1.0)
	assert_eq(works.doing(), "grind", "pushed")
	assert_false(ore.visible)
	assert_lt(works.stand().basis.z.z, -0.99, "they look into the mine")
	works.go(DepositWorks.GOES_IN)
	assert_eq(works.doing(), "pull")
	assert_true(ore.visible)
	assert_gt(works.stand().basis.z.z, 0.99, "and out of it")
	var bow := _box(mine, "cart").end.z
	assert_almost_eq(works.stand().origin.z, bow, 0.06, "with their hands on the bow")


func test_the_clay_mill_goes_round_with_them() -> void:
	var clay := _built("clay_works")
	var works := DepositWorks.new(clay)
	assert_eq(works.doing(), "grind")
	var from := works.stand().origin
	works.go(PI * DepositWorks.PUSHES_AT)
	var middle := (clay.find_child("mill", true, false) as Node3D).position
	var across := works.stand().origin - middle + (from - middle)
	assert_lt(
		Vector2(across.x, across.z).length(), 0.01, "half a round, so they're on the other side"
	)
