extends RefCounted
## Turns a tick count into a game date and time. One tick is one game minute.
##
## Tick 0 is the moment the world began, which is the configured start time,
## not midnight, on day 1 of season 1, year 1. Seasons, days and years
## count from 1.

const MINUTES_PER_HOUR := 60
const MINUTES_PER_DAY := 1440
const DAYS_PER_SEASON := 10
const SEASONS_PER_YEAR := 4
const MINUTES_PER_SEASON := DAYS_PER_SEASON * MINUTES_PER_DAY

## 06:00, when the default schedule wakes everyone (decision 0016).
const MORNING_MINUTE := 360

const DAYS_PER_YEAR := DAYS_PER_SEASON * SEASONS_PER_YEAR

var _season_names: Array[String] = []
var _start_minutes := 0


## `config` is the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_season_names.assign(config["season_names"])
	assert(_season_names.size() == SEASONS_PER_YEAR)
	_start_minutes = int(config["start_minute_of_day"])


## 0 (midnight) to 1439.
func minute_of_day(tick: int) -> int:
	return (_start_minutes + tick) % MINUTES_PER_DAY


## Day of the season, 1 to 10.
func day(tick: int) -> int:
	return days_elapsed(tick) % DAYS_PER_SEASON + 1


## 1 to 4.
func season(tick: int) -> int:
	return days_elapsed(tick) % DAYS_PER_YEAR / DAYS_PER_SEASON + 1


func season_name(tick: int) -> String:
	return _season_names[season(tick) - 1]


func year(tick: int) -> int:
	return days_elapsed(tick) / DAYS_PER_YEAR + 1


## For example "autumn day 6, year 2, 07:10".
func time_text(tick: int) -> String:
	var minute := minute_of_day(tick)
	return "%s, %02d:%02d" % [date_text(tick), minute / MINUTES_PER_HOUR, minute % MINUTES_PER_HOUR]


## For example "autumn day 6, year 2".
func date_text(tick: int) -> String:
	return "%s day %d, year %d" % [season_name(tick), day(tick), year(tick)]


## The first tick after this one that's a morning.
func next_morning(tick: int) -> int:
	return tick + _until_next(MINUTES_PER_DAY, _start_minutes + tick - MORNING_MINUTE)


## The first tick of the next season, at midnight.
func next_season(tick: int) -> int:
	return tick + _until_next(MINUTES_PER_SEASON, _start_minutes + tick)


## Whole seasons since midnight on day 1 of year 1.
func seasons_elapsed(tick: int) -> int:
	return days_elapsed(tick) / DAYS_PER_SEASON


## Whole days since midnight on day 1 of year 1.
func days_elapsed(tick: int) -> int:
	return (_start_minutes + tick) / MINUTES_PER_DAY


## Minutes from `now` to the next multiple of `period`, never 0.
func _until_next(period: int, now: int) -> int:
	return period - posmod(now, period)
