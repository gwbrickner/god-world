extends GutTest
## The line about who pushed back on an order.

const BrainLink := preload("res://brain_link.gd")
const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const OrderReport := preload("res://order_report.gd")
const Orders := preload("res://orders.gd")
const Pushback := preload("res://pushback.gd")
const Thoughts := preload("res://thoughts.gd")
const World := preload("res://world.gd")


class SilentBrain:
	extends BrainLink

	func is_open() -> bool:
		return true

	func send(_type: String, _body: Dictionary, _tick := -1) -> void:
		pass


var _world: World
var _report: OrderReport


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_report = OrderReport.new()


func test_it_names_who_refused_and_who_went_grudgingly() -> void:
	assert_eq(_report.detail(_world), "")
	_report.decide("ana", Pushback.COMPLY)
	_report.decide("mira", Pushback.JUST_OBEYED)
	_report.decide("lise", "")
	assert_eq(_report.detail(_world), "", "nothing to tell")
	_report.decide("tom", Pushback.REFUSE)
	assert_eq(_report.detail(_world), "Tom refused.")
	_report.decide("oskar", Pushback.REFUSE)
	_report.decide("hanne", Pushback.REFUSE)
	_report.decide("jory", Pushback.GRUDGING)
	var expected := "Hanne, Oskar and Tom refused. Jory went grudgingly."
	assert_eq(_report.detail(_world), expected)
	_report.problems.append("Elsie Holt can't get there")
	expected += " Not everything worked: Elsie Holt can't get there"
	assert_eq(_report.detail(_world), expected)


func test_it_fits_a_message_with_many_villagers() -> void:
	for i in 40:
		var villager := _world.spawn("villager", "v%02d" % i)
		villager.name = "Bartholomew%02d Reed" % i
		_report.decide(villager.id, Pushback.REFUSE if i < 30 else Pushback.GRUDGING)
	var detail := _report.detail(_world)
	assert_between(detail.length(), 200, 300)
	assert_string_starts_with(detail, "Bartholomew00, Bartholomew01")
	assert_string_contains(detail, " others refused. ")
	assert_string_ends_with(detail, "went grudgingly.")
	_report.problems.append("x".repeat(400))
	assert_eq(_report.detail(_world).length(), 300)


func test_a_newer_order_ends_the_wait_for_the_older_one() -> void:
	var config := Content.load_object("config", "world")
	var orders := Orders.new()
	orders.thoughts = Thoughts.new(SilentBrain.new(), config)
	var order := {"scope": {"villagers": ["tom"]}, "action": "go_to", "target": "well"}
	var again := OrderReport.new()
	_world.entities["tom"].activity = "eat"
	assert_eq(orders.hand_out(order, _world, _report), "")
	assert_eq(orders.hand_out(order, _world, again), "")
	assert_eq([_report.thinking, again.thinking], [1, 1], "both wait for the same thought")
	order.merge({"action": "carry_on", "target": null}, true)
	assert_eq(orders.hand_out(order, _world), "")
	assert_eq([_report.thinking, again.thinking], [0, 0])
	assert_eq(_report.detail(_world), "")


func test_a_job_for_everyone_says_who_does_not_work() -> void:
	var order := {"scope": {"all": true}, "action": "work_as", "target": "woodcutter"}
	assert_eq(Orders.new().hand_out(order, _world, _report), "")
	assert_eq(_report.detail(_world), "Elsie and Hanne are too young or too old to work.")
	_world.entities["hanne"].age = 40
	var second := OrderReport.new()
	assert_eq(Orders.new().hand_out(order, _world, second), "")
	assert_eq(second.detail(_world), "Elsie is too young or too old to work.")
