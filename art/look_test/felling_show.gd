class_name FellingShow
extends RefCounted
## The scene behind `--day=felling`: one tree that falls, others that lie there with less and less
## of their wood, and young ones.

## Trees at the village's edge: which, where, how big, how much of its wood is left, and the way it
## falls. Less than nothing is one that nobody cuts.
const FELLED := [
	["tree", Vector2(1.0, 7.5), 1.0, 1.0, 1.9],
	["tree_02", Vector2(6.5, 9.5), 1.0, 0.99, -0.8],
	["tree_03", Vector2(9.5, 6.0), 1.0, 0.5, 0.2],
	["old_oak", Vector2(-4.0, 9.0), 1.0, 0.25, 1.2],
	["birch_stump", Vector2(3.6, 11.0), 1.0, -1.0, 0.0],
	["young_tree", Vector2(-1.5, 11.5), 1.0, -1.0, 0.0],
	["young_tree_02", Vector2(8.6, 11.0), 0.9, -1.0, 0.0],
	["young_tree_03", Vector2(11.5, 9.0), 1.0, -1.0, 0.0],
	["seedling", Vector2(1.6, 12.4), 1.0, -1.0, 0.0],
	["seedling_02", Vector2(2.6, 13.0), 1.2, -1.0, 0.0],
	["seedling_03", Vector2(0.8, 13.2), 1.0, -1.0, 0.0],
]


## `height_at` is the look test's own, for a Vector2, and `moment` how many seconds they've fallen.
static func add(
	village: Node3D, palette: Palette, models: ModelSet, height_at: Callable, moment: float
) -> void:
	var ground := func(x: float, z: float) -> float: return height_at.call(Vector2(x, z))
	for one: Array in FELLED:
		var at: Vector2 = one[1]
		var stands := Vector3(at.x, ground.call(at.x, at.y), at.y)
		var tree := models.place(village, one[0], stands, at.x * 70.0, one[2])
		if one[3] < 0.0:
			continue
		var felling := Felling.new(palette, models, tree, one[0], one[4], ground)
		village.add_child(felling)
		felling.stop_at(moment)
		if one[3] < 1.0:
			felling.show_left(one[3])
