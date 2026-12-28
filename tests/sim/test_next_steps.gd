extends "board_test.gd"
## Nobody asks for what the game has, and every idea is the next step from something that's there
## (#710, decision 0066).

const IdeaBook := preload("res://idea_book.gd")
const IdeaWords := preload("res://idea_words.gd")
const Ideas := preload("res://ideas.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const Techs := preload("res://techs.gd")

## What was on Graeson's board on 23 December, all of it Mira's, and what it's about.
const HIS_BOARD := [
	["Shared workshop area", "We need a place where all our crafting can happen close together."],
	["Shared communal oven", "It would save time and fuel if we could all bake together."],
	[
		"Elevated food racks",
		"We need a way to keep the stored food dry and safe from the damp ground."
	],
	["Animal pen expansion", "We need more space for the sheep so they don't crowd the fields."],
	[
		"Stone grinder for grain",
		"It would ease the toil of grinding the harvested grain into flour."
	],
	["Clay storage jars for drying", "The food spoils; we need vessels to preserve our bounty."],
	[
		"Raised Clay Storage",
		"We need something to keep the stored food dry and away from the damp."
	],
	["A covered cart path", "We need a way to move the food from the store to the houses."],
]
const ABOUT := [
	"workshop",
	"baking",
	"drying_rack",
	"animal_husbandry",
	"hand_mill",
	"clay_jars",
	"clay_jars",
	"cart_shelter"
]

var _ideas: Ideas


func before_each() -> void:
	super()
	_ideas = Ideas.new(_world, Thoughts.new(_brain, Content.load_object("config", "world")))


func _think(idea: Dictionary, on := "well") -> void:
	var steps := [{"id": "well", "label": "the well"}, {"id": "field", "label": "field"}]
	var body := {"status": "ok", "reason": "Hm.", "idea": idea.merged({"builds_on": on})}
	_ideas._on_answer(_world, body, "mira", steps)


func _idea(title: String, reason := "It would help us.") -> Dictionary:
	return {"title": title, "reason": reason}


func test_the_eight_ideas_from_his_board() -> void:
	for i in ABOUT.size():
		var title: String = HIS_BOARD[i][0]
		var building := IdeaWords.building_for(title, HIS_BOARD[i][1])
		var found := (
			building if not building.is_empty() else IdeaWords.tech_for(title, HIS_BOARD[i][1])
		)
		assert_eq(found, ABOUT[i], title)


func test_what_the_real_model_thought_of_since() -> void:
	for row: Array in [
		["a grain press", "It feeds nobody if we can't turn it into powder.", "hand_mill"],
		["Food drying shed", "The harvest gets wet.", "drying_rack"],
		["Shelves for food", "Rats get into everything.", "drying_rack"],
		["Small shelf inside houses", "A shelf would keep our few things from falling.", ""],
		["Firewood drying shed", "We need to keep the wood dry so it burns well.", ""],
		["simple press for crushing", "We need a way to press the harder fruits and roots.", ""],
	]:
		assert_eq(IdeaWords.building_for(row[0], row[1]), row[2], row[0])


func test_what_they_can_build_becomes_their_next_building() -> void:
	_world.self_build.is_on = true
	_think(_idea(HIS_BOARD[2][0], HIS_BOARD[2][1]))
	assert_eq(_world.self_build.wanted, ["drying_rack"] as Array[String])
	assert_eq(_open(), [], "nobody has to be asked")


func test_what_is_too_big_for_them_is_asked_for_as_a_building() -> void:
	_think(_idea("A workshop", "We need a place to work."))
	var open := _open()
	assert_eq([open.size(), open[0]["kind"], open[0]["building"]], [1, "building", "workshop"])
	assert_eq(open[0]["reason"], "We need a place to work.")


func test_what_they_have_or_have_to_learn_first_is_not_on_the_board() -> void:
	var before: Dictionary = _world.techs.progress.duplicate()
	_think(_idea("A cottage for us"))
	assert_eq([_open(), _world.self_build.wanted.size()], [[], 0], "there are houses")
	assert_ne(_world.techs.progress, before, "a scholar's thought always counts")
	_think(_idea(HIS_BOARD[1][0], HIS_BOARD[1][1]))
	assert_eq(_open(), [])
	assert_gte(_world.techs.progress.get("carpentry", 0.0), 120.0, "the first step to a bakery")
	_think(_idea(HIS_BOARD[3][0], HIS_BOARD[3][1]))
	assert_gte(_world.techs.progress.get("animal_husbandry", 0.0), 120.0)
	assert_eq(_open(), [])


func test_the_same_idea_under_another_name_backs_the_one_that_is_there() -> void:
	_post_idea("ana", "A bell for the square")
	_think(_idea("Village square bell"))
	assert_eq(_open().size(), 1)
	assert_eq(_askers(_open()[0]), ["ana", "mira"])
	_think(_idea("A tall lookout"))
	assert_eq(_open().size(), 2)


func test_one_word_in_common_is_not_the_same_idea() -> void:
	assert_false(IdeaWords.is_same("Stone bridge", "Stone path"))
	assert_false(IdeaWords.is_same("Fishing boat", "Fishing net"))
	assert_false(IdeaWords.is_same("The new one", "A bigger one for us all"))
	assert_true(IdeaWords.is_same("A tall stone tower", "Tall tower of stone"))


func test_an_idea_grows_out_of_something_that_is_there() -> void:
	_think(_idea("A tall lookout"), "field")
	var shown: Dictionary = _world.requests.describe(_world)[0]
	assert_eq(shown["builds_on"], "field")
	assert_string_contains(shown["issue_text"], "Grows out of: field")
	_think(_idea("A bridge of light"), "the_moon")
	assert_eq(_open().size(), 1, "out of thin air")


func test_the_request_has_what_is_really_there() -> void:
	_world.techs.known["pottery"] = 1
	_stock("clay", 5)
	var steps: Array = Ideas._builds_on(_world)
	var ids := steps.map(func(one: Dictionary) -> String: return one["id"])
	for id: String in ["well", "holt_house", "food_store", "pottery", "clay"]:
		assert_has(ids, id)
	for id: String in ["sheep", "windmill", "workshop"]:
		assert_does_not_have(ids, id, "they have none")
	assert_lte(steps.size(), 40)
	var known: Array = _ideas._known(_world)
	assert_has(known, "animals: none")
	var pen := Construction.begin("pen", Vector2(25, 25), _world)
	pen.finish(Construction.kind("pen")["place"])
	pen.herd = {"sheep": 3, "chicken": 0, "family": "holt", "eggs": 0.0, "milk": 0.0}
	assert_has(_ideas._known(_world), "animals: 3 sheep")
	assert_has(Ideas._builds_on(_world), {"id": "sheep", "label": "sheep"})


func test_every_building_has_words() -> void:
	for kind: Dictionary in Construction.all_kinds():
		assert_gt(kind.get("words", []).size(), 0, kind["id"])


func _lines(is_learning: bool) -> Array:
	return _ideas._problems(_villager("mira"), is_learning, _world).map(
		func(one: Dictionary) -> String: return one["line"]
	)


func _asked_about(count: int) -> Array:
	var problems := []
	for i in count:
		_world._tick += 60
		problems.append(_lines(false))
	return problems


func test_an_idea_is_about_one_problem_or_about_something_nice() -> void:
	_stock("wood", 156)
	var all := _lines(true)
	assert_gt(all.size(), 2, "who thinks about learning sees them all")
	var problems := _asked_about(60)
	assert_true(problems.all(func(some: Array) -> bool: return some.size() == 1))
	var wishes := problems.filter(
		func(some: Array) -> bool: return some[0] in IdeaBook.NICE.values()
	)
	assert_between(wishes.size(), 10, 30, "about one time in three")
	for wish: Array in wishes:
		assert_lt(wishes.count(wish), wishes.size() / 2, "not the same one all the time")
	for line: String in all:
		assert_has(problems, [line], "each gets its turn")


func test_what_is_cared_for_already_is_no_problem() -> void:
	_stock("wood", 156)
	var lines := func() -> String: return "\n".join(_lines(true))
	assert_string_contains(lines.call(), "a long walk")
	_post_idea("mira", "A covered cart path")
	_world.requests.answer("request-1", "build_it", _world)
	assert_false("a long walk" in lines.call(), "a cart is being made")
	assert_string_contains(lines.call(), "no field")
	var asked := {"building": "field", "near": null, "reason": "We're hungry."}
	_world.requests.ask_for(_villager("tom"), asked, _world)
	assert_false("no field" in lines.call(), "somebody asked for one")


func test_all_kinds_of_hauling_are_about_the_wheel() -> void:
	for title: String in ["A clay transport sled", "Wheeled food dolly", "Low clay trolley"]:
		assert_eq(IdeaWords.tech_for(title, "It's a long walk."), "the_wheel", title)
