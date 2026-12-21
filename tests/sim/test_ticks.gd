extends GutTest
## The world's tick count and the real-time clock that drives it.

const Content := preload("res://content.gd")
const TickClock := preload("res://tick_clock.gd")
const World := preload("res://world.gd")


func _world() -> World:
	return World.new(Content.load_object("config", "world"))


func test_step_moves_the_tick_forward_by_one() -> void:
	var world := _world()
	assert_eq(world.tick, 0)
	for expected in range(1, 3001):
		world.step()
		if world.tick != expected:
			fail_test("tick was %d, expected %d" % [world.tick, expected])
			return
	pass_test("tick went up by exactly 1 each step")


func test_normal_speed_is_one_tick_every_five_seconds() -> void:
	var clock := TickClock.new()
	assert_eq(clock.advance(4.5), 0)
	assert_eq(clock.advance(0.5), 1)
	assert_eq(clock.advance(4.5), 0)


func test_a_game_day_takes_two_real_hours() -> void:
	assert_eq(TickClock.new().advance(2.0 * 60.0 * 60.0), 1440)


func test_uneven_frames_do_not_drift() -> void:
	var clock := TickClock.new()
	var ticks := 0
	# Binary fractions, so the total is exactly 1000 seconds.
	for i in 1000:
		ticks += clock.advance(0.25)
		ticks += clock.advance(0.75)
	assert_eq(ticks, 200)


func test_a_late_frame_runs_every_tick_it_owes() -> void:
	assert_eq(TickClock.new().advance(17.0), 3)


func test_negative_time_is_ignored() -> void:
	var clock := TickClock.new()
	assert_eq(clock.advance(-100.0), 0)
	assert_eq(clock.advance(5.0), 1)
