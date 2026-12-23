class_name SmallVillage
extends RefCounted
## What stands in the look test's small village, and who lives there.

## The small village: model, place, and how far its door is turned away from the well,
## which stands in the middle.
const BUILDINGS := [
	["house_02", Vector2(-10.6, 0.4), -6.0],
	["house_04", Vector2(-6.6, -8.6), 4.0],
	["storehouse", Vector2(1.6, -11.4), 5.0],
	["house_07", Vector2(9.0, -7.8), 8.0],
	["workshop", Vector2(11.2, 1.0), 40.0],
]
## Which of them have a couple, and for how many years.
const MARRIED := [[1, 0], [0, 4], [3, 10]]
const FIELD := Vector2(-15.6, -13.6)
## What else stands there: model, place, turn, and the parts to show.
const THINGS := [
	["field", FIELD, 32.0, ["fence", "turned soil", "ripe"]],
	["drying_rack", Vector2(6.0, -14.6), -24.0, []],
	["anvil", Vector2(11.1, 1.2), -55.0, []],
	["workbench", Vector2(12.7, 1.6), -55.0, []],
	["barrel", Vector2(-3.4, -8.0), 0.0, []],
	["bench", Vector2(-3.4, 1.9), 118.0, []],
	["woodpile", Vector2(11.0, 5.2), 35.0, []],
	["chopping_block", Vector2(8.6, 5.5), 20.0, []],
	["vegetables", Vector2(-11.8, -5.0), 20.0, []],
	["washing", Vector2(-15.2, -5.6), 60.0, []],
	["bush", Vector2(-16.6, 3.6), 0.0, []],
	["berry_bushes", Vector2(-6.4, 8.6), 15.0, ["bushes", "full"]],
	["monument", Vector2(4.3, -5.0), -28.0, []],
	["grave", Vector2(-13.2, 6.1), 24.0, []],
	["grave_02", Vector2(-11.4, 6.8), 14.0, []],
	["grave_03", Vector2(-14.7, 4.9), 32.0, []],
	["stump", Vector2(13.6, 6.6), 0.0, []],
	["stump_02", Vector2(12.4, 8.6), 60.0, []],
	["bush", Vector2(4.9, -10.2), 70.0, []],
	["bush", Vector2(-9.6, -10.4), 170.0, []],
	["bush", Vector2(13.0, -6.2), 220.0, []],
]
## What's different in winter: the field lies bare, nobody dries clothes outside, and only a
## few berries are left.
const WINTER := {
	"field": ["fence", "turned soil"],
	"washing": ["none"],
	"berry_bushes": ["bushes", "low"],
}
const BENCH_SEAT := Vector2(-3.24, 2.28)
## Everyone who lives there, each busy with something: who, place, height and turn.
const PEOPLE := [
	# Chops wood.
	[
		{
			"trade": "woodcutter",
			"doing": "chop",
			"skin": 3,
			"hair_colour": "hair_3",
			"beard": true,
			"top": "clothes_warm",
			"legs": "timber",
			"family": "clothes_cool",
		},
		Vector2(7.98, 5.27),
		0.0,
		70.0
	],
	# Works at the anvil.
	[
		{
			"trade": "toolmaker",
			"doing": "craft",
			"hair": "hair_ring",
			"beard": true,
			"skin": 2,
			"hair_colour": "hair_2",
			"top": "wall_lit",
			"legs": "dark_wood",
			"family": "clothes_warm",
		},
		Vector2(10.62, 1.62),
		0.0,
		130.0
	],
	# Brings planks to the workshop.
	[
		{
			"trade": "builder",
			"with": "load",
			"pose": "shoulder",
			"skin": 4,
			"hair_colour": "hair_4",
			"top": "path",
			"legs": "stone",
			"family": "lamplight",
		},
		Vector2(5.6, 0.6),
		0.0,
		88.0
	],
	# Brings stone from the road.
	[
		{
			"trade": "stonecutter",
			"with": "load",
			"pose": "carry",
			"skin": 5,
			"hair_colour": "hair_4",
			"top": "stone",
			"legs": "dark_wood",
			"family": "clay",
		},
		Vector2(3.3, 6.2),
		0.0,
		215.0
	],
	# Cuts the vegetables.
	[
		{
			"trade": "farmer",
			"doing": "harvest",
			"hair": "hair_bun",
			"cut": "dress",
			"skin": 1,
			"hair_colour": "hair_2",
			"top": "clothes_cool",
			"family": "green",
		},
		Vector2(-10.2, -5.2),
		0.0,
		-80.0
	],
	# Comes home with a full basket.
	[
		{
			"trade": "gatherer",
			"pose": "basket",
			"hair": "hair_long",
			"cut": "dress",
			"skin": 2,
			"hair_colour": "hair_1",
			"top": "green",
			"family": "clothes_warm",
		},
		Vector2(-5.3, 1.7),
		0.0,
		60.0
	],
	# Goes out to fish.
	[
		{
			"trade": "fisher",
			"pose": "hold",
			"hair": "hair_long",
			"skin": 4,
			"hair_colour": "hair_4",
			"top": "clothes_cool",
			"legs": "stone",
			"family": "clothes_warm",
		},
		Vector2(6.3, 10.6),
		0.0,
		62.0
	],
	# Carries bread from door to door.
	[
		{
			"trade": "baker",
			"with": "load",
			"pose": "carry",
			"hair": "hair_bun",
			"cut": "dress",
			"skin": 3,
			"hair_colour": "hair_3",
			"top": "clothes_warm",
			"family": "clothes_cool",
		},
		Vector2(-2.6, -4.4),
		0.0,
		35.0
	],
	# Reads to a child by the well.
	[
		{
			"trade": "scholar",
			"with": "load",
			"pose": "carry",
			"hair": "hair_long",
			"cut": "robe",
			"skin": 3,
			"hair_colour": "hair_4",
			"top": "hair_3",
			"family": "lamplight",
		},
		Vector2(2.7, 1.7),
		0.0,
		-20.0
	],
	# Listens.
	[
		{
			"size": "small_child",
			"hair": "hair_short",
			"cut": "dress",
			"skin": 3,
			"hair_colour": "hair_4",
			"top": "wall_lit",
			"family": "lamplight",
			"pose": "wave",
			"with": "none",
		},
		Vector2(2.35, 3.0),
		0.0,
		160.0
	],
	# Rests on the bench.
	[
		{
			"size": "elder",
			"hair": "hair_ring",
			"beard": true,
			"cut": "robe",
			"skin": 4,
			"top": "hair_3",
			"family": "clothes_warm",
			"with": "none",
			"doing": "sit",
		},
		BENCH_SEAT,
		0.42,
		118.0
	],
	# Looks after the old one.
	[
		{
			"trade": "healer",
			"with": "herbs",
			"doing": "talk",
			"cut": "robe",
			"skin": 5,
			"hair_colour": "hair_4",
			"top": "wall_lit",
			"family": "green",
		},
		Vector2(-2.3, 2.95),
		0.0,
		-85.0
	],
	# Fetches water.
	[
		{
			"size": "elder",
			"hair": "hair_bun",
			"cut": "dress",
			"wears": ["shawl"],
			"skin": 1,
			"top": "wall_shaded",
			"family": "clothes_cool",
			"with": "stick",
			"pose": "hold",
		},
		Vector2(-1.95, -0.3),
		0.0,
		80.0
	],
	# Rides a wooden horse.
	[
		{
			"size": "child",
			"trade": "",
			"hat": "cap",
			"with": "toy",
			"doing": "play",
			"skin": 2,
			"hair_colour": "hair_1",
			"top": "path",
			"family": "clothes_cool",
		},
		Vector2(0.5, 4.6),
		0.0,
		-40.0
	],
	# Runs after.
	[
		{
			"size": "child",
			"hair": "hair_braids",
			"cut": "dress",
			"with": "none",
			"pose": "wave",
			"skin": 5,
			"hair_colour": "hair_4",
			"top": "clothes_warm",
			"family": "green",
		},
		Vector2(1.5, 5.3),
		0.0,
		-50.0
	],
]
## In the evening everyone comes to the well: which one of PEOPLE, place, turn away from the
## well, and what's different.
const EVENING := [
	[0, Vector2(3.1, 0.6), 8.0, {"doing": "talk"}],
	[1, Vector2(3.5, -0.7), -25.0, {"pose": "stand", "with": "none"}],
	[2, Vector2(2.4, 2.5), 0.0, {"pose": "wave", "with": "none"}],
	[3, Vector2(2.4, -2.5), 0.0, {"pose": "stand", "with": "none"}],
	[4, Vector2(1.1, -3.2), 20.0, {"doing": "talk"}],
	[5, Vector2(-3.4, -0.6), 0.0, {}],
	[6, Vector2(-0.5, -3.0), -15.0, {"pose": "wave", "with": "none"}],
	[7, Vector2(-2.5, -2.1), 0.0, {}],
	[8, Vector2(1.0, 3.9), 150.0, {}],
	[9, Vector2(0.3, 5.0), 0.0, {"pose": "stand"}],
	[11, Vector2(-2.3, 2.95), 0.0, {"with": "none", "pose": "stand"}],
	[12, Vector2(-2.9, 0.75), 0.0, {}],
	[13, Vector2(1.5, 5.5), 0.0, {}],
	[14, Vector2(2.3, 4.6), 20.0, {"pose": "stand"}],
]
## The animals: which, place and turn. In the evening only the dog and the cat are about.
const ANIMALS := [
	[{"kind": "dog", "doing": "wag", "coat": 1}, Vector2(2.75, 6.15), -55.0],
	[{"kind": "cat", "doing": "sit"}, Vector2(-3.95, 3.15), 60.0],
	[{"kind": "chicken", "doing": "eat", "coat": 1}, Vector2(-4.9, 5.0), 40.0],
	[{"kind": "chicken", "doing": "scratch", "coat": 3}, Vector2(-5.7, 4.3), 75.0],
	[{"kind": "chicken", "part": "rooster", "coat": 2}, Vector2(-6.5, 5.0), 60.0],
	[{"kind": "chick"}, Vector2(-5.25, 5.45), 10.0],
	[{"kind": "chick", "doing": "eat"}, Vector2(-4.95, 5.6), -70.0],
	[{"kind": "chick"}, Vector2(-5.5, 5.75), 120.0],
	[{"kind": "goose", "doing": "eat"}, Vector2(4.3, 9.4), 70.0],
	[{"kind": "goose", "doing": "stretch", "coat": 1}, Vector2(3.4, 9.7), 65.0],
	[{"kind": "sheep", "doing": "eat"}, Vector2(9.0, 12.0), -40.0],
	[{"kind": "sheep", "coat": 1}, Vector2(10.7, 11.1), -65.0],
	[{"kind": "sheep", "doing": "lie", "coat": 2}, Vector2(10.9, 13.0), -100.0],
]
## Lanterns that somebody put down for the evening.
const LANTERNS: Array[Vector2] = [
	Vector2(-1.5, 2.2), Vector2(2.2, 1.35), Vector2(-1.9, -1.7), Vector2(1.55, 4.0)
]


## Who's where in the evening, written like PEOPLE. The old one stays on the bench.
static func evening() -> Array:
	var all := [PEOPLE[10]]
	for moved: Array in EVENING:
		var who: Dictionary = PEOPLE[moved[0]][0].duplicate()
		who.erase("doing")
		who.merge(moved[3], true)
		var at: Vector2 = moved[1]
		all.append([who, at, 0.0, rad_to_deg(atan2(-at.x, -at.y)) + float(moved[2])])
	return all
