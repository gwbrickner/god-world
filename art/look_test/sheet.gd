extends Node3D
## A contact sheet: models side by side with their names, and a villager for scale.
##   godot --path art/look_test res://sheet.tscn -- --sheet=buildings
## saves shots/sheet_buildings.jpg and quits. Without the argument it shows the first one.

const SHEET_ARG := "--sheet="
const LOOK_ARG := "--look="
const PICTURE := Vector2i(1920, 1080)
const WAIT_FRAMES := 16

## Each picture: its size in tiles (across, down), then its tiles. A tile has a title, where
## the camera stands and looks, and its things: model, place, turn, and the parts to show
## (all of them when it's empty). Or it's a villager: who, place and turn, as People has it.
## Last come how steeply the camera looks down, and the level of detail.
const SHEETS := {
	"buildings":
	[
		3,
		[
			["storehouse", 13.0, 1.7, [["storehouse", Vector2.ZERO, 0.0, []]]],
			[
				"workshop",
				13.0,
				1.7,
				[
					["workshop", Vector2.ZERO, 0.0, []],
					["anvil", Vector2(0.10, 0.35), 0.0, []],
					["workbench", Vector2(1.5, -0.95), 0.0, []],
					["grindstone", Vector2(1.45, 1.2), 90.0, []],
				]
			],
			["bakery", 13.6, 1.7, [["bakery", Vector2.ZERO, 0.0, []]]],
			["drying_rack", 7.4, 0.9, [["drying_rack", Vector2.ZERO, 0.0, []]]],
			[
				"animal_pen (whole)",
				13.0,
				0.4,
				[["animal_pen", Vector2.ZERO, 0.0, ["ground", "whole", "shelter"]]]
			],
			[
				"animal_pen (broken)",
				13.0,
				0.4,
				[["animal_pen", Vector2.ZERO, 0.0, ["ground", "broken", "shelter"]]]
			],
			[
				"anvil, grindstone, workbench",
				5.6,
				0.4,
				[
					["anvil", Vector2(-1.1, 0.0), 0.0, []],
					["grindstone", Vector2(-0.1, 0.0), 40.0, []],
					["workbench", Vector2(1.3, 0.0), 0.0, []],
				]
			],
			["storehouse from above", 24.0, 0.5, [["storehouse", Vector2.ZERO, 0.0, []]], 48.0],
			["bakery from above", 24.0, 0.5, [["bakery", Vector2.ZERO, 0.0, []]], 48.0],
		]
	],
	"places":
	[
		3,
		[
			["well", 6.6, 1.1, [["well", Vector2.ZERO, 0.0, []]]],
			["well from behind", 6.6, 1.1, [["well", Vector2.ZERO, 180.0, []]]],
			["well from above", 9.0, 0.9, [["well", Vector2.ZERO, 0.0, []]], 48.0],
		]
	],
	"gather":
	[
		3,
		[
			[
				"berry_bushes: full",
				11.0,
				0.7,
				[["berry_bushes", Vector2.ZERO, 0.0, ["bushes", "full"]]],
				26.0
			],
			[
				"berry_bushes: half",
				11.0,
				0.7,
				[["berry_bushes", Vector2.ZERO, 0.0, ["bushes", "half"]]],
				26.0
			],
			[
				"berry_bushes: low",
				11.0,
				0.7,
				[["berry_bushes", Vector2.ZERO, 0.0, ["bushes", "low"]]],
				26.0
			],
			[
				"nut_trees: full",
				12.5,
				0.7,
				[["nut_trees", Vector2.ZERO, 0.0, ["trees", "full"]]],
				26.0
			],
			[
				"nut_trees: half",
				12.5,
				0.7,
				[["nut_trees", Vector2.ZERO, 0.0, ["trees", "half"]]],
				26.0
			],
			[
				"nut_trees: low",
				12.5,
				0.7,
				[["nut_trees", Vector2.ZERO, 0.0, ["trees", "low"]]],
				26.0
			],
			[
				"mushroom_glade: full",
				9.0,
				0.7,
				[["mushroom_glade", Vector2.ZERO, 0.0, ["glade", "full"]]],
				26.0
			],
			[
				"mushroom_glade: half",
				9.0,
				0.7,
				[["mushroom_glade", Vector2.ZERO, 0.0, ["glade", "half"]]],
				26.0
			],
			[
				"mushroom_glade: low",
				9.0,
				0.7,
				[["mushroom_glade", Vector2.ZERO, 0.0, ["glade", "low"]]],
				26.0
			],
			[
				"fishing_spot: full",
				10.0,
				0.7,
				[["fishing_spot", Vector2.ZERO, 0.0, ["jetty", "water", "full"]]],
				26.0
			],
			[
				"fishing_spot: half",
				10.0,
				0.7,
				[["fishing_spot", Vector2.ZERO, 0.0, ["jetty", "water", "half"]]],
				26.0
			],
			[
				"fishing_spot: low",
				10.0,
				0.7,
				[["fishing_spot", Vector2.ZERO, 0.0, ["jetty", "water", "low"]]],
				26.0
			],
			[
				"shell_beach: full",
				10.0,
				0.7,
				[["shell_beach", Vector2.ZERO, 0.0, ["sand", "water", "full"]]],
				26.0
			],
			[
				"shell_beach: half",
				10.0,
				0.7,
				[["shell_beach", Vector2.ZERO, 0.0, ["sand", "water", "half"]]],
				26.0
			],
			[
				"shell_beach: low",
				10.0,
				0.7,
				[["shell_beach", Vector2.ZERO, 0.0, ["sand", "water", "low"]]],
				26.0
			],
		]
	],
	"dig":
	[
		3,
		[
			[
				"reed_bed: full",
				11.5,
				0.7,
				[["reed_bed", Vector2.ZERO, 0.0, ["bank", "water", "full"]]],
				26.0
			],
			[
				"reed_bed: half",
				11.5,
				0.7,
				[["reed_bed", Vector2.ZERO, 0.0, ["bank", "water", "half"]]],
				26.0
			],
			[
				"reed_bed: low",
				11.5,
				0.7,
				[["reed_bed", Vector2.ZERO, 0.0, ["bank", "water", "low"]]],
				26.0
			],
			[
				"clay_pit: full",
				11.5,
				0.7,
				[["clay_pit", Vector2.ZERO, 0.0, ["ground", "full"]]],
				26.0
			],
			[
				"clay_pit: half",
				11.5,
				0.7,
				[["clay_pit", Vector2.ZERO, 0.0, ["ground", "half"]]],
				26.0
			],
			[
				"clay_pit: low",
				11.5,
				0.7,
				[["clay_pit", Vector2.ZERO, 0.0, ["ground", "low"]]],
				26.0
			],
			[
				"quarry_1: full",
				18.0,
				0.7,
				[["quarry_1", Vector2.ZERO, 0.0, ["ground", "full"]]],
				26.0
			],
			[
				"quarry_1: half",
				18.0,
				0.7,
				[["quarry_1", Vector2.ZERO, 0.0, ["ground", "half"]]],
				26.0
			],
			[
				"quarry_1: low",
				18.0,
				0.7,
				[["quarry_1", Vector2.ZERO, 0.0, ["ground", "low"]]],
				26.0
			],
			[
				"ore_outcrop: full",
				9.5,
				0.7,
				[["ore_outcrop", Vector2.ZERO, 0.0, ["rock", "full"]]],
				26.0
			],
			[
				"ore_outcrop: half",
				9.5,
				0.7,
				[["ore_outcrop", Vector2.ZERO, 0.0, ["rock", "half"]]],
				26.0
			],
			[
				"ore_outcrop: low",
				9.5,
				0.7,
				[["ore_outcrop", Vector2.ZERO, 0.0, ["rock", "low"]]],
				26.0
			],
		]
	],
	"memory":
	[
		3,
		[
			["grave", 5.4, 0.5, [["grave", Vector2.ZERO, 0.0, []]], 20.0],
			["grave_02", 5.4, 0.5, [["grave_02", Vector2.ZERO, 0.0, []]], 20.0],
			["grave_03", 5.4, 0.5, [["grave_03", Vector2.ZERO, 0.0, []]], 20.0],
			["monument (1)", 7.4, 0.9, [["monument", Vector2.ZERO, 0.0, []]]],
			["monument_02 (2)", 7.4, 0.9, [["monument_02", Vector2.ZERO, 0.0, []]]],
			[
				"stump, stump_02",
				5.4,
				0.3,
				[["stump", Vector2(-0.6, 0.0), 0.0, []], ["stump_02", Vector2(1.0, 0.0), 0.0, []]]
			],
		]
	],
	"houses":
	[
		4,
		[
			["house", 14.0, 1.8, [["house", Vector2.ZERO, 0.0, []]]],
			["house_02", 14.0, 1.8, [["house_02", Vector2.ZERO, 0.0, []]]],
			["house_03", 14.0, 1.8, [["house_03", Vector2.ZERO, 0.0, []]]],
			["house_04", 14.0, 1.8, [["house_04", Vector2.ZERO, 0.0, []]]],
			["house_05", 14.0, 1.8, [["house_05", Vector2.ZERO, 0.0, []]]],
			["house_06", 14.0, 1.8, [["house_06", Vector2.ZERO, 0.0, []]]],
			["house_07", 14.0, 1.8, [["house_07", Vector2.ZERO, 0.0, []]]],
			["house_08", 14.0, 1.8, [["house_08", Vector2.ZERO, 0.0, []]]],
			["house_02 from above", 24.0, 0.5, [["house_02", Vector2.ZERO, 0.0, []]], 48.0],
			["house_03 from above", 24.0, 0.5, [["house_03", Vector2.ZERO, 0.0, []]], 48.0],
			["house_04 from above", 24.0, 0.5, [["house_04", Vector2.ZERO, 0.0, []]], 48.0],
			["house_04, the dormer", 9.0, 3.0, [["house_04", Vector2.ZERO, -50.0, []]], 24.0],
		]
	],
	"land":
	[
		4,
		[
			[
				"field: cleared ground",
				15.0,
				0.2,
				[["field", Vector2.ZERO, 0.0, ["cleared ground"]]],
				30.0
			],
			[
				"field: planted",
				15.0,
				0.2,
				[["field", Vector2.ZERO, 0.0, ["fence", "turned soil", "planted"]]],
				30.0
			],
			[
				"field: growing",
				15.0,
				0.2,
				[["field", Vector2.ZERO, 0.0, ["fence", "turned soil", "growing"]]],
				30.0
			],
			[
				"field: ripe",
				15.0,
				0.2,
				[["field", Vector2.ZERO, 0.0, ["fence", "turned soil", "ripe"]]],
				30.0
			],
			[
				"house: cleared ground",
				14.0,
				1.5,
				[
					["building_site", Vector2.ZERO, 0.0, ["ground", "materials"]],
				]
			],
			[
				"house: foundation",
				14.0,
				1.5,
				[
					["building_site", Vector2.ZERO, 0.0, ["ground", "materials"]],
					["house_03", Vector2.ZERO, 0.0, ["foundation"]],
				]
			],
			[
				"house: walls",
				14.0,
				1.5,
				[
					["building_site", Vector2.ZERO, 0.0, ["ground", "scaffold", "materials"]],
					["house_03", Vector2.ZERO, 0.0, ["foundation", "walls"]],
				]
			],
			["house: done", 14.0, 1.5, [["house_03", Vector2.ZERO, 0.0, []]]],
		]
	],
	"people":
	[
		4,
		[
			[
				"woodcutter",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "woodcutter",
							"pose": "hold",
							"hair": "hair_short",
							"beard": true,
							"skin": 3,
							"hair_colour": "hair_3",
							"top": "clothes_warm",
							"legs": "timber",
							"family": "clothes_cool"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"stonecutter",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "stonecutter",
							"pose": "hold",
							"hair": "hair_short",
							"skin": 5,
							"hair_colour": "hair_4",
							"top": "stone",
							"legs": "dark_wood",
							"family": "lamplight"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"gatherer",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "gatherer",
							"pose": "basket",
							"hair": "hair_long",
							"cut": "dress",
							"skin": 2,
							"hair_colour": "hair_1",
							"top": "green",
							"family": "clothes_warm"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"fisher",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "fisher",
							"pose": "hold",
							"hair": "hair_long",
							"skin": 4,
							"hair_colour": "hair_4",
							"top": "clothes_cool",
							"legs": "stone",
							"family": "clothes_warm"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"farmer",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "farmer",
							"pose": "hold",
							"hair": "hair_bun",
							"cut": "dress",
							"skin": 1,
							"hair_colour": "hair_2",
							"top": "clothes_cool",
							"family": "green"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"toolmaker",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "toolmaker",
							"pose": "hold",
							"hair": "hair_ring",
							"beard": true,
							"skin": 2,
							"hair_colour": "hair_2",
							"top": "wall_shaded",
							"legs": "dark_wood",
							"family": "clothes_warm"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"builder",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "builder",
							"pose": "hold",
							"hair": "hair_short",
							"skin": 4,
							"hair_colour": "hair_3",
							"top": "path",
							"legs": "timber",
							"family": "clothes_cool"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"scholar",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "scholar",
							"pose": "carry",
							"hair": "hair_long",
							"cut": "robe",
							"skin": 3,
							"hair_colour": "hair_4",
							"top": "hair_3",
							"family": "lamplight",
							"with": "load"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"healer",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "healer",
							"pose": "hold",
							"hair": "hair_long",
							"cut": "robe",
							"skin": 5,
							"hair_colour": "hair_4",
							"top": "wall_lit",
							"family": "green"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"baker",
				2.75,
				0.58,
				[
					{
						"who":
						{
							"trade": "baker",
							"pose": "carry",
							"hair": "hair_bun",
							"cut": "dress",
							"skin": 2,
							"hair_colour": "hair_1",
							"top": "clothes_warm",
							"family": "clothes_cool",
							"with": "load"
						},
						"at": [0, 0],
						"turn": 8
					}
				]
			],
			[
				"children",
				2.75,
				0.42,
				[
					{
						"who":
						{
							"hair": "hair_braids",
							"cut": "dress",
							"skin": 2,
							"hair_colour": "hair_3",
							"top": "clothes_cool",
							"family": "lamplight",
							"size": "child",
							"with": "none"
						},
						"at": [-0.62, 0],
						"turn": 10
					},
					{
						"who":
						{
							"hair": "hair_short",
							"cut": "tunic",
							"skin": 2,
							"hair_colour": "hair_3",
							"top": "path",
							"family": "lamplight",
							"size": "child",
							"hat": "cap",
							"with": "toy",
							"pose": "hold"
						},
						"at": [0.12, 0.05],
						"turn": 0
					},
					{
						"who":
						{
							"hair": "hair_short",
							"cut": "dress",
							"skin": 2,
							"hair_colour": "hair_3",
							"top": "wall_shaded",
							"family": "lamplight",
							"size": "small_child",
							"pose": "wave",
							"with": "none"
						},
						"at": [0.72, 0.1],
						"turn": -5
					}
				]
			],
			[
				"elders",
				2.75,
				0.5,
				[
					{
						"who":
						{
							"size": "elder",
							"hair": "hair_bun",
							"cut": "dress",
							"wears": ["shawl"],
							"skin": 1,
							"top": "wall_shaded",
							"family": "clothes_cool",
							"with": "stick",
							"pose": "hold"
						},
						"at": [-0.45, 0],
						"turn": 10
					},
					{
						"who":
						{
							"size": "elder",
							"hair": "hair_ring",
							"beard": true,
							"cut": "robe",
							"skin": 4,
							"top": "hair_3",
							"family": "clothes_warm",
							"with": "stick",
							"pose": "hold"
						},
						"at": [0.45, 0],
						"turn": -5
					}
				]
			],
		]
	],
	"people_at_work":
	[
		4,
		[
			[
				"carrying logs",
				2.75,
				0.55,
				[
					{
						"who":
						{
							"trade": "woodcutter",
							"pose": "carry",
							"hair": "hair_short",
							"beard": true,
							"skin": 3,
							"hair_colour": "hair_3",
							"top": "clothes_warm",
							"legs": "timber",
							"family": "clothes_cool",
							"with": "load"
						},
						"at": [0, 0],
						"turn": 10
					}
				]
			],
			[
				"carrying stone",
				2.75,
				0.55,
				[
					{
						"who":
						{
							"trade": "stonecutter",
							"pose": "carry",
							"hair": "hair_short",
							"skin": 5,
							"hair_colour": "hair_4",
							"top": "stone",
							"legs": "dark_wood",
							"family": "lamplight",
							"with": "load"
						},
						"at": [0, 0],
						"turn": 10
					}
				]
			],
			[
				"carrying a plank",
				2.75,
				0.55,
				[
					{
						"who":
						{
							"trade": "builder",
							"pose": "shoulder",
							"hair": "hair_short",
							"skin": 4,
							"hair_colour": "hair_3",
							"top": "path",
							"legs": "timber",
							"family": "clothes_cool",
							"with": "load"
						},
						"at": [0, 0],
						"turn": 40
					}
				]
			],
			[
				"carrying reeds",
				2.75,
				0.55,
				[
					{
						"who":
						{
							"trade": "gatherer",
							"pose": "stand",
							"hair": "hair_long",
							"cut": "dress",
							"skin": 2,
							"hair_colour": "hair_1",
							"top": "green",
							"family": "clothes_warm",
							"with": "load"
						},
						"at": [0, 0],
						"turn": 110
					}
				]
			],
			[
				"chopping",
				2.75,
				0.6,
				[
					{
						"who":
						{
							"trade": "woodcutter",
							"pose": "swing",
							"hair": "hair_short",
							"beard": true,
							"skin": 3,
							"hair_colour": "hair_3",
							"top": "clothes_warm",
							"legs": "timber",
							"family": "clothes_cool"
						},
						"at": [0, 0],
						"turn": 55
					}
				]
			],
			[
				"hoeing",
				2.75,
				0.5,
				[
					{
						"who":
						{
							"trade": "farmer",
							"pose": "bend",
							"hair": "hair_bun",
							"cut": "dress",
							"skin": 1,
							"hair_colour": "hair_2",
							"top": "clothes_cool",
							"family": "green"
						},
						"at": [0, 0],
						"turn": 60
					}
				]
			],
			[
				"hammering",
				2.75,
				0.55,
				[
					{
						"who":
						{
							"trade": "toolmaker",
							"pose": "tap",
							"hair": "hair_ring",
							"beard": true,
							"skin": 2,
							"hair_colour": "hair_2",
							"top": "wall_shaded",
							"legs": "dark_wood",
							"family": "clothes_warm"
						},
						"at": [0, 0],
						"turn": 50
					}
				]
			],
			[
				"talking",
				2.75,
				0.55,
				[
					{
						"who":
						{
							"trade": "healer",
							"pose": "talk",
							"hair": "hair_long",
							"cut": "robe",
							"skin": 5,
							"hair_colour": "hair_4",
							"top": "wall_lit",
							"family": "green",
							"with": "none"
						},
						"at": [-0.42, 0],
						"turn": 75
					},
					{
						"who":
						{
							"trade": "fisher",
							"pose": "wave",
							"hair": "hair_long",
							"skin": 4,
							"hair_colour": "hair_4",
							"top": "clothes_cool",
							"legs": "stone",
							"family": "clothes_warm",
							"with": "none"
						},
						"at": [0.45, 0],
						"turn": -40
					}
				]
			],
			[
				"a family from above",
				6.0,
				0.4,
				[
					{
						"who":
						{
							"hair": "hair_bun",
							"cut": "dress",
							"skin": 2,
							"hair_colour": "hair_3",
							"top": "green",
							"family": "lamplight",
							"with": "none"
						},
						"at": [-0.9, 0],
						"turn": 10
					},
					{
						"who":
						{
							"trade": "fisher",
							"pose": "hold",
							"hair": "hair_long",
							"skin": 4,
							"hair_colour": "hair_4",
							"top": "clothes_cool",
							"legs": "stone",
							"family": "lamplight"
						},
						"at": [-0.2, 0.2],
						"turn": 0
					},
					{
						"who":
						{
							"hair": "hair_braids",
							"cut": "dress",
							"skin": 2,
							"hair_colour": "hair_3",
							"top": "clothes_cool",
							"family": "lamplight",
							"size": "child",
							"with": "none"
						},
						"at": [0.4, 0.4],
						"turn": 0
					},
					{
						"who":
						{
							"hair": "hair_short",
							"cut": "dress",
							"skin": 2,
							"hair_colour": "hair_3",
							"top": "wall_shaded",
							"family": "lamplight",
							"size": "small_child",
							"pose": "wave",
							"with": "none"
						},
						"at": [0.85, 0.6],
						"turn": 0
					},
					{
						"who":
						{
							"size": "elder",
							"hair": "hair_bun",
							"cut": "dress",
							"wears": ["shawl"],
							"skin": 1,
							"top": "wall_shaded",
							"family": "clothes_cool",
							"with": "stick",
							"pose": "hold"
						},
						"at": [1.3, 0],
						"turn": -10
					}
				],
				50.0
			],
			[
				"farther away: level 1",
				2.75,
				0.55,
				[
					{
						"who":
						{
							"trade": "woodcutter",
							"pose": "hold",
							"hair": "hair_short",
							"beard": true,
							"skin": 3,
							"hair_colour": "hair_3",
							"top": "clothes_warm",
							"legs": "timber",
							"family": "clothes_cool"
						},
						"at": [-0.5, 0],
						"turn": 10
					},
					{
						"who":
						{
							"trade": "farmer",
							"pose": "hold",
							"hair": "hair_bun",
							"cut": "dress",
							"skin": 1,
							"hair_colour": "hair_2",
							"top": "clothes_cool",
							"family": "green"
						},
						"at": [0.5, 0],
						"turn": 0
					}
				],
				13.0,
				1
			],
			[
				"far away: level 2",
				2.75,
				0.55,
				[
					{
						"who":
						{
							"trade": "woodcutter",
							"pose": "hold",
							"hair": "hair_short",
							"beard": true,
							"skin": 3,
							"hair_colour": "hair_3",
							"top": "clothes_warm",
							"legs": "timber",
							"family": "clothes_cool"
						},
						"at": [-0.5, 0],
						"turn": 10
					},
					{
						"who":
						{
							"trade": "farmer",
							"pose": "hold",
							"hair": "hair_bun",
							"cut": "dress",
							"skin": 1,
							"hair_colour": "hair_2",
							"top": "clothes_cool",
							"family": "green"
						},
						"at": [0.5, 0],
						"turn": 0
					}
				],
				13.0,
				2
			],
			[
				"sitting",
				2.75,
				0.4,
				[
					["bench", Vector2.ZERO, 0.0, []],
					{
						"who":
						{
							"size": "elder",
							"hair": "hair_ring",
							"beard": true,
							"cut": "robe",
							"skin": 4,
							"top": "hair_3",
							"family": "clothes_warm",
							"with": "none",
							"pose": "sit"
						},
						"at": [-0.4, -0.06],
						"up": 0.42,
						"turn": 0
					}
				]
			],
		]
	],
}

var _palette := Palette.new("summer")
var _paints := Paints.new(_palette)
var _models := ModelSet.new(_paints)
var _people := People.new(_models, _palette)
var _mood := Mood.new()
var _ground := ShaderMaterial.new()
var _stage := Node3D.new()
var _camera := Camera3D.new()


func _ready() -> void:
	add_child(_mood)
	_mood.changed.connect(_on_mood_changed)
	add_child(_stage)
	_ground.shader = load("res://shaders/ground.gdshader")
	var nowhere := PackedVector2Array()
	nowhere.resize(24)
	nowhere.fill(Vector2(900.0, 900.0))
	_ground.set_shader_parameter("path_points", nowhere)
	_ground.set_shader_parameter("path_color", _palette.color("path"))
	_ground.set_shader_parameter("house_half", Vector2(-9.0, -9.0))
	var ground := MeshInstance3D.new()
	ground.mesh = Shapes.terrain(330.0, func(_at: Vector2) -> float: return 0.0)
	ground.material_override = _ground
	add_child(ground)
	var look := _argument(LOOK_ARG, "summer,clear,noon").split(",")
	_mood.change(look[0], look[1], look[2], true)
	var wanted := _argument(SHEET_ARG, "")
	if DisplayServer.get_name() == "headless":
		# Without a graphics card it still loads every model on every sheet.
		add_child(_camera)
		for sheet: String in SHEETS:
			for tile: Array in SHEETS[sheet][1]:
				_show_tile(tile)
		print("sheet: ready")
	elif wanted in SHEETS:
		_take(wanted)
	else:
		add_child(_camera)
		_show_tile(SHEETS.values()[0][1][0])


func _argument(name_part: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(name_part):
			return argument.trim_prefix(name_part)
	return fallback


func _on_mood_changed(now: Dictionary) -> void:
	_palette.use_season(now)
	_paints.recolor()
	for key: String in ["grass", "near_hills", "far_hills"]:
		_ground.set_shader_parameter(key, _palette.color(key))
	_ground.set_shader_parameter("meadow", _palette.color("grass"))


func _show_tile(tile: Array) -> void:
	for old in _stage.get_children():
		_stage.remove_child(old)
		old.free()
	var level := "_lod%d" % (tile[5] if tile.size() > 5 else 0)
	var crowd := false
	for thing: Variant in tile[3]:
		var model: Node3D
		var parts := []
		if thing is Dictionary:
			crowd = true
			var spot := Vector3(thing["at"][0], thing.get("up", 0.0), thing["at"][1])
			model = _people.place(_stage, thing["who"], spot, thing["turn"])
		else:
			var at: Vector2 = thing[1]
			model = _models.place(_stage, thing[0], Vector3(at.x, 0.0, at.y), thing[2])
			parts = thing[3]
		for mesh: MeshInstance3D in ModelSet.meshes(model):
			# This one level, however far the camera stands.
			mesh.visibility_range_begin = 0.0
			mesh.visibility_range_end = 0.0
			var part := mesh.name.left(-5)
			mesh.visible = mesh.name.ends_with(level) and (parts.is_empty() or part in parts)
	var far: float = tile[1]
	if not crowd:
		_people.place(_stage, {"trade": "farmer"}, Vector3(-far * 0.21, 0.0, far * 0.245), 20.0)
	var height := deg_to_rad(tile[4] if tile.size() > 4 else 13.0)
	var middle := Vector3(0.0, tile[2], 0.0)
	var out := Vector3(sin(0.42) * cos(height), sin(height), cos(0.42) * cos(height))
	_camera.look_at_from_position(middle + out * far, middle)
	_camera.fov = 34.0


func _take(sheet: String) -> void:
	var across: int = SHEETS[sheet][0]
	var tiles: Array = SHEETS[sheet][1]
	var down := ceili(float(tiles.size()) / across)
	var small := Vector2i(PICTURE.x / across, PICTURE.x * 10 / 16 / across)
	var viewport := SubViewport.new()
	viewport.size = small * 2
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	viewport.add_child(_camera)
	_camera.make_current()
	var title := Label.new()
	title.position = Vector2(24.0, 12.0)
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_constant_override("outline_size", 14)
	title.add_theme_color_override("font_outline_color", _palette.color("eyes"))
	viewport.add_child(title)
	var page := Image.create_empty(small.x * across, small.y * down, false, Image.FORMAT_RGB8)
	for i in tiles.size():
		_show_tile(tiles[i])
		title.text = tiles[i][0]
		for frame in WAIT_FRAMES:
			await RenderingServer.frame_post_draw
		var picture := viewport.get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		picture.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
		page.blit_rect(
			picture, Rect2i(Vector2i.ZERO, small), Vector2i(i % across, i / across) * small
		)
	page.save_jpg(ProjectSettings.globalize_path("res://shots/sheet_%s.jpg" % sheet), 0.85)
	get_tree().quit()
