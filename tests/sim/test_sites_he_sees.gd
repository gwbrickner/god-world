extends "people_case.gd"
## What he saw at his building sites (#726): jars on the shelf, a site from the first minute, and
## no percentages.

const Content := preload("res://content.gd")
const PlacedModel := preload("res://client/placed_model.gd")
const SiteMarks := preload("res://client/look/site_marks.gd")
const SiteWords := preload("res://client/site_words.gd")

const JARS := {"id": "s", "building": "clay_jars", "label": "row of clay jars", "w": 3, "d": 2}
const WAITS := {"missing": {"clay": 3, "lamp_oil": 1}, "builders": []}


func before_each() -> void:
	super()
	_introduce({}, [])


func _site(progress: float, more := {}) -> PlacedModel:
	var stage := mini(floori(progress * 2.0), 1)
	var site := JARS.merged({"x": 0.0, "z": -20.0, "progress": progress, "stage": stage, "look": 0})
	site.merge({"stage_label": ["ground", "jars"][stage], "missing": {}, "builders": ["tom"]})
	site.merge({"cost": {"clay": 40, "wood": 5}, "delivered": {}, "radius": 1.8})
	_snapshot({}, {}, {"projects": [site.merged(more, true)]})
	_view._process(0.02)
	return _view.project_shapes.get(more.get("id", "s")) as PlacedModel


func _jars(shape: PlacedModel) -> int:
	return range(1, 6).filter(func(i: int) -> bool: return shape.is_showing("jars_%d" % i)).size()


func test_the_jars_come_onto_the_shelf_one_by_one() -> void:
	assert_eq(_jars(_site(0.4)), 0, "only the ground so far")
	var before := 0
	for i in range(50, 101, 5):
		var shape := _site(i / 100.0)
		assert_true(shape.is_showing("ground"))
		assert_between(_jars(shape) - before, 0, 1)
		before = _jars(shape)
	assert_eq(before, 5)
	assert_eq(_jars(_site(0.785)), 3, "in the middle of it")
	for i in range(1, 7):
		assert_false(_site(0.9).is_showing("goods_%d" % i), "with nothing in them")


func test_finished_all_of_them_stand_there_also_when_they_are_empty() -> void:
	var place := JARS.merged({"x": 0.0, "z": -20.0, "radius": 1.8, "provides": [], "look": 0})
	var store := {"id": "store", "building": "storehouse", "label": "", "x": 12.0, "z": -20.0}
	store.merge({"radius": 3.0, "provides": [], "w": 5, "d": 4, "look": 0})
	_introduce({}, [place, store])
	_snapshot({}, {}, {"stores": {"store": {}}})
	_view._process(0.02)
	var shape: PlacedModel = _view.place_shapes["s"]
	assert_eq(_jars(shape), 5)
	assert_false(shape.is_showing("goods_1"))


func test_one_sees_every_kind_of_site_from_the_first_minute() -> void:
	for about: Dictionary in Content.load_all("buildings"):
		var id: String = about["id"]
		var stages: int = about["stages"].size()
		var more := {"id": id, "building": id, "w": about["footprint"]["w"]}
		more.merge({"d": about["footprint"]["d"], "cost": about["cost"], "x": 20.0})
		for progress: float in [0.0, 0.05, 0.5]:
			var stage := mini(floori(progress * stages), stages - 1)
			_site(progress, more.merged({"stage": stage}))
			var shape := _view.project_shapes[id] as PlacedModel
			if shape == null:
				continue  # it has no model, and then there's a box
			var marks: SiteMarks = shape.get_node("Works").get_node("SiteMarks")
			var seen := marks.find_children("*", "MeshInstance3D", true, false).filter(
				func(mesh: MeshInstance3D) -> bool: return mesh.is_visible_in_tree()
			)
			assert_gt(seen.size(), 0, "%s at %s" % [id, progress])
			assert_eq(marks._string.visible, progress < 0.5 or stages < 2, id)


func test_the_first_posts_lie_there_once_there_is_wood() -> void:
	var posts := func(shape: PlacedModel) -> int:
		var marks: SiteMarks = shape.get_node("Works").get_node("SiteMarks")
		return marks._posts.filter(func(post: Node3D) -> bool: return post.visible).size()
	assert_eq(posts.call(_site(0.0)), 0)
	assert_eq(posts.call(_site(0.0, {"delivered": {"wood": 5}})), 3)
	assert_eq(posts.call(_site(0.9, {"delivered": {"wood": 5}})), 1, "the others are built in")


func test_plain_words_and_a_bar_instead_of_a_number() -> void:
	assert_eq(SiteWords.of({"builders": ["tom"], "missing": {"wood": 3}}), "being built")
	assert_eq(SiteWords.of(WAITS), "waiting for clay")
	assert_eq(SiteWords.of(WAITS, true), "waiting for 3 clay, 1 lamp oil")
	assert_eq(SiteWords.of({"builders": []}), "nobody is working on it")
	var label := _site(0.57).get_child(0) as Label3D
	assert_eq(label.text, "Row of clay jars\nbeing built")
	var bar := label.get_node("Bar") as Sprite3D
	var before := bar.texture
	_site(0.9)
	assert_ne(bar.texture, before, "it has grown")
	assert_eq(label.get_child_count(), 1)


func test_no_percentage_in_the_village_list_or_on_a_card() -> void:
	_site(0.57, WAITS)
	_view._process(0.02)
	var panel := preload("res://client/village_panel.gd").new()
	add_child_autofree(panel)
	panel.show_village(_model)
	assert_string_contains(panel.text(), "Row of clay jars: waiting for 3 clay, 1 lamp oil")
	assert_false("%" in panel.text())
	var card := preload("res://client/inspector.gd").new()
	add_child_autofree(card)
	_model.villagers["tom"].needs = {"hunger": 94.0}
	_model.select("tom")
	card.show_villager(_model)
	for bar: ProgressBar in (
		panel.find_children("*", "ProgressBar", true, false) + card._bars.values()
	):
		assert_false(bar.show_percentage)
	for practice: float in [0.0, 0.2, 0.5, 0.8, 1.0]:
		assert_false("%" in card._practice_text(practice))
