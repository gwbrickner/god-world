extends GutTest
## What stands around a building that goes up, and the numbers that the sim saves with a place
## (#382).

const IslandView := preload("res://client/island_view.gd")
const ModelLibrary := preload("res://client/model_library.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const SiteWorks := preload("res://client/site_works.gd")
const ViewModel := preload("res://client/view_model.gd")

var _library := ModelLibrary.new()


func _project(stage: int, progress: float, more := {}) -> Dictionary:
	var project := {"id": "house_1", "building": "house", "x": 20.0, "z": 0.0, "w": 6, "d": 5}
	project.merge({"stage": stage, "progress": progress})
	return project.merged(more)


func _works(project: Dictionary) -> SiteWorks:
	var model := _library.of_place(project) as PlacedModel
	var works := _library.works_for(model)
	model.add_child(works)
	add_child_autofree(model)
	works.show_works(project)
	return works


func test_scaffolding_stands_from_the_walls_on() -> void:
	var works := _works(_project(0, 0.2))
	assert_false(works.is_scaffolded())
	works.show_works(_project(1, 0.4))
	assert_true(works.is_scaffolded())
	var before := works._scaffold
	works.show_works(_project(1, 0.5))
	assert_eq(works._scaffold, before, "the same one")
	assert_false(works._has_upper)
	works.show_works(_project(2, 0.7))
	assert_true(works._has_upper, "for the roof")


func test_piles_are_what_was_brought_and_is_not_built_in() -> void:
	var cost := {"cost": {"wood": 40, "stone": 10}}
	var works := _works(_project(0, 0.0, cost.merged({"delivered": {"wood": 40}})))
	assert_eq(works.piles(), ["wood"])
	var full := works._piles["wood"].scale.x
	works.show_works(_project(1, 0.5, cost.merged({"delivered": {"wood": 40, "stone": 10}})))
	assert_eq(works.piles(), ["wood", "stone"])
	assert_lt(works._piles["wood"].scale.x, full)
	works.show_works(_project(2, 1.0, cost.merged({"delivered": {"wood": 40, "stone": 10}})))
	assert_eq(works.piles(), [])


func test_an_older_sim_has_no_piles() -> void:
	assert_eq(_works(_project(1, 0.5)).piles(), [])


func test_the_sims_number_picks_the_model() -> void:
	var files := ["a", "b", "c"]
	for case: Array in [[0, "a"], [2, "c"], [3, "a"], [999, "a"]]:
		assert_eq(ModelLibrary.file_for({"id": "x", "look": case[0]}, files), case[1])
	assert_eq(ModelLibrary.file_for({"id": "x"}, files), ModelLibrary.file_for({"id": "x"}, files))


func test_a_place_can_hold_another_amount_than_in_the_app() -> void:
	var place := {"id": "berry_bushes", "x": 0.0, "z": 0.0, "radius": 3.0, "provides": []}
	var bushes := _library.of_place(place.merged({"amount": 200})) as PlacedModel
	add_child_autofree(bushes)
	bushes.show_left(60)
	assert_true(bushes.is_showing("low"))
	var usual := _library.of_place(place) as PlacedModel
	add_child_autofree(usual)
	usual.show_left(60)
	assert_true(usual.is_showing("full"))


## Nothing changes by itself when an era begins (decision 0060).
func test_a_building_looks_like_the_era_it_was_built_in() -> void:
	var files := {}
	for era: String in ["", "medieval", "renaissance", "stone age of the future"]:
		var place := {"id": "house_1", "x": 0.0, "z": 0.0, "look": 0, "building": "house"}
		if not era.is_empty():
			place["era"] = era
		var model := _library.of_place(place)
		add_child_autofree(model)
		files[era] = model.scene_file_path if model.get_child_count() == 0 else str(model.parts())
	assert_eq(files[""], files["medieval"], "an older sim doesn't say")
	assert_ne(files["renaissance"], files["medieval"])
	assert_eq(files["stone age of the future"], files["renaissance"], "the newest it knows")
