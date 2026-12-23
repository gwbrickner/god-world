extends GutTest
## Powers that the god types (#434).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const MessageSchemas := preload("res://message_schemas.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const TypedPowers := preload("res://typed_powers.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

var _world: World


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")


func _entry(id: String) -> Dictionary:
	for power: Dictionary in TypedPowers.menu(_world):
		if power["id"] == id:
			return power
	return {}


func test_the_menu_has_what_each_can_be_done_to() -> void:
	assert_eq(_entry("bless_building"), {}, "there's no site, so nothing to choose")
	var site := Construction.begin("house", Vector2(20, 20), _world)
	assert_eq(_entry("bless_building")["targets"], [{"id": site.id, "label": site.label}])
	var beside: Array = _entry("gift_wood")["targets"].map(
		func(one: Dictionary) -> String: return one["id"]
	)
	assert_has(beside, "well")
	assert_does_not_have(beside, site.id, "not beside what isn't there yet")
	assert_eq([_entry("gift_wood")["count"], _entry("dream")["asks"]], [40, ["text"]])
	assert_true(_entry("strike")["dangerous"])
	assert_does_not_have(_entry("heal"), "targets", "the command has the villagers")
	var body := {"command_id": "c", "text": "x", "source": "pc", "scope": {"all": true}}
	body["villagers"] = [{"id": "tom", "name": "Tom Holt", "family": "holt"}]
	body["menu"] = [{"id": "go_home", "hint": "Walk home."}]
	body["powers"] = TypedPowers.menu(_world)
	var message := {"v": 1, "type": "god_command", "id": "sim-1", "tick": 1, "body": body}
	assert_eq(MessageSchemas.new().check(JSON.parse_string(JSON.stringify(message))), "")


func test_a_gift_lands_beside_the_place_he_named() -> void:
	for id: String in ["well", "holt_house", "food_store", "forest_1", "fishing_spot"]:
		var place: Place = _world.entities[id]
		var wish := {"power": "gift_wood", "target": id, "count": 25}
		assert_eq(TypedPowers.use(wish, _world), "", id)
		var gift: Dictionary = _world.powers.gifts[-1]
		assert_eq([gift["item"], gift["count"]], ["wood", 25])
		var off := place.position.distance_to(Vector2(gift["x"], gift["z"]))
		assert_between(off, place.radius, place.radius + 8.0, id)


func test_the_others_do_the_same_as_a_tap() -> void:
	var tom: Villager = _world.entities["tom"]
	assert_eq(TypedPowers.use({"power": "heal", "target": "tom"}, _world), "Tom is well already.")
	tom.injured_until = 9999
	assert_eq(TypedPowers.use({"power": "heal", "target": "tom"}, _world), "")
	assert_eq(tom.injured_until, 0)
	var dream := {"power": "dream", "target": "tom", "text": "a boat"}
	assert_eq(TypedPowers.use(dream, _world), "")
	assert_eq(tom.dream, "a boat")
	assert_eq(TypedPowers.use({"power": "bring_rain", "target": null}, _world), "")
	for i in 90:
		_world.step()
	assert_eq(_world.weather.kind(), "rain")
	assert_eq(TypedPowers.use({"power": "raise_land", "target": "forest_1"}, _world), "")
	assert_eq(
		TypedPowers.use({"power": "gift_wood", "target": "moon"}, _world), "There's no such place."
	)
	assert_eq(TypedPowers.use({"power": "flood"}, _world), "There's no such power.")


func test_what_cannot_be_undone_says_so_on_the_button() -> void:
	var strike := {"power": "strike", "target": "tom"}
	assert_eq(TypedPowers.confirm_text([strike], _world), "Yes, Tom dies")
	assert_eq(TypedPowers.confirm_text([{"power": "heal", "target": "tom"}], _world), "")
	var both := [strike, {"power": "strike", "target": "ana"}]
	assert_eq(TypedPowers.confirm_text(both, _world), "Yes, all of it, for good")
	for id: String in ["warn", "sign", "hardship", "strike"]:
		var is_dangerous: bool = _entry(id)["dangerous"]
		assert_eq(_world.powers.confirm_text(id).is_empty(), not is_dangerous, id)
