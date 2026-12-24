class_name Woods
extends RefCounted
## What each kind of tree looks like in every year of its life, and where it was cut. It grows a
## little all the time, and goes from one model to the next at the same height.
##   var now := Woods.look("birch", 0.4)
##   models.place(self, now[0], at, turn, now[1])

const KINDS := ["broad", "oak", "birch", "pine"]
const SEEDLING := 0.28
## Its models by age: which one, how high it is in metres, and the smallest size it's used at.
const AGES := {
	"broad":
	[
		["seedling", 0.38, 0.0],
		["young_tree", 2.8, 0.35],
		["tree", 5.1, 0.6],
		["tall_tree", 7.2, 0.8]
	],
	"oak":
	[["seedling", 0.38, 0.0], ["young_tree", 2.8, 0.35], ["tree", 5.1, 0.6], ["old_oak", 7.5, 0.8]],
	"birch":
	[
		["seedling_02", 0.51, 0.0],
		["young_tree_02", 3.0, 0.35],
		["tree_02", 5.1, 0.6],
		["tall_tree_02", 6.9, 0.8]
	],
	"pine":
	[
		["seedling_03", 0.44, 0.0],
		["young_tree_03", 2.4, 0.35],
		["tree_03", 5.0, 0.55],
		["tall_tree_03", 7.4, 0.8]
	],
}
## Young ones shoot up, and later it goes slower.
const SLOWER := 0.8
## How each one is felled: how high the axe goes through and how thick the trunk is there, how far
## over it leans when its crown lies on the ground, in degrees, and then its stump and its trunk
## without branches, each with a size.
const CUTS := {
	"tree": [0.40, 0.27, 76.0, "stump", 1.0, "felled", 1.0],
	"tall_tree": [0.40, 0.27, 81.0, "stump", 1.0, "felled", 1.3],
	"old_oak": [0.60, 0.43, 75.0, "stump", 1.45, "felled", 1.6],
	"young_tree": [0.13, 0.065, 80.0, "stump", 0.3, "felled", 0.45],
	"tree_02": [0.36, 0.125, 80.0, "birch_stump", 1.0, "felled_02", 1.0],
	"tall_tree_02": [0.36, 0.14, 82.0, "birch_stump", 1.1, "felled_02", 1.35],
	"young_tree_02": [0.14, 0.055, 80.0, "birch_stump", 0.42, "felled_02", 0.5],
	"tree_03": [0.26, 0.17, 82.0, "stump", 0.62, "felled_03", 1.0],
	"tall_tree_03": [0.30, 0.20, 84.0, "stump", 0.72, "felled_03", 1.35],
	"young_tree_03": [0.13, 0.065, 82.0, "stump", 0.3, "felled_03", 0.45],
}


## How high a tree is at this age, from 0, when it comes up, to 1, when it's as big as it gets.
static func height(kind: String, age: float) -> float:
	var highest: float = AGES[kind][-1][1]
	return lerpf(SEEDLING, highest, pow(clampf(age, 0.0, 1.0), SLOWER))


## The model for this age, and at what size: ["young_tree", 0.7].
static func look(kind: String, age: float) -> Array:
	var high := height(kind, age)
	var found := []
	for stage: Array in AGES[kind]:
		if high / stage[1] >= stage[2]:
			found = [stage[0], high / stage[1]]
	return found


## Whether it's big enough to be felled. A seedling is pulled out, or stepped over.
static func can_fall(model: String) -> bool:
	return CUTS.has(model)
