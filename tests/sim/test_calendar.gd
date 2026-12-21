extends GutTest
## Calendar maths, mostly at the boundaries. Uses its own config so tuning
## content/config/world.json can't break these.

const Calendar := preload("res://calendar.gd")

const DAY := 1440
const SEASON := 10 * DAY
const YEAR := 4 * SEASON


func _calendar(start_minute_of_day := 0) -> Calendar:
	var config := {
		"season_names": ["spring", "summer", "autumn", "winter"],
		"start_minute_of_day": start_minute_of_day,
	}
	return Calendar.new(config)


func test_world_starts_at_the_beginning() -> void:
	assert_eq(_calendar().time_text(0), "spring day 1, year 1, 00:00")


func test_day_rollover() -> void:
	var calendar := _calendar()
	assert_eq(calendar.minute_of_day(DAY - 1), 1439)
	assert_eq(calendar.time_text(DAY - 1), "spring day 1, year 1, 23:59")
	assert_eq(calendar.minute_of_day(DAY), 0)
	assert_eq(calendar.time_text(DAY), "spring day 2, year 1, 00:00")


func test_every_season_rollover() -> void:
	var calendar := _calendar()
	assert_eq(calendar.time_text(SEASON - 1), "spring day 10, year 1, 23:59")
	assert_eq(calendar.time_text(SEASON), "summer day 1, year 1, 00:00")
	assert_eq(calendar.time_text(2 * SEASON), "autumn day 1, year 1, 00:00")
	assert_eq(calendar.time_text(3 * SEASON), "winter day 1, year 1, 00:00")
	assert_eq(calendar.season(3 * SEASON), 4)


func test_year_rollover() -> void:
	var calendar := _calendar()
	assert_eq(calendar.time_text(YEAR - 1), "winter day 10, year 1, 23:59")
	assert_eq(calendar.time_text(YEAR), "spring day 1, year 2, 00:00")
	assert_eq(calendar.year(60 * YEAR), 61)


func test_start_time_offsets_tick_zero() -> void:
	var calendar := _calendar(430)
	assert_eq(calendar.time_text(0), "spring day 1, year 1, 07:10")
	assert_eq(calendar.time_text(YEAR + 2 * SEASON + 5 * DAY), "autumn day 6, year 2, 07:10")


func test_rollover_is_at_midnight_not_a_day_after_the_start() -> void:
	var calendar := _calendar(1439)
	assert_eq(calendar.time_text(1), "spring day 2, year 1, 00:00")
	assert_eq(calendar.time_text(YEAR - DAY + 1), "spring day 1, year 2, 00:00")
