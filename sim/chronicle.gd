extends RefCounted
## What happened in the village, one line per event: talks, finished buildings, and what
## the god did about requests. Unlike a villager's memory it belongs to the world, and
## it's saved with it.

## Placeholder. When there's more, the oldest are forgotten.
const MAX_ENTRIES := 200

## As long as a line can be in a message.
const MAX_LINE := 160

var _entries: Array = []  # [tick, line], oldest first


## `tick` is when it happened, which can be before what's already in here.
func add(tick: int, line: String) -> void:
	var at := _entries.size()
	while at > 0 and _entries[at - 1][0] > tick:
		at -= 1
	_entries.insert(at, [tick, line.left(MAX_LINE)])
	if _entries.size() > MAX_ENTRIES:
		_entries.pop_front()


## The newest `most` lines from after a tick, oldest first.
func lines_since(tick: int, most: int) -> Array:
	var since := _entries.filter(func(entry: Array) -> bool: return entry[0] > tick)
	return since.slice(-most).map(func(entry: Array) -> String: return entry[1])


func save_rows() -> Array:
	return _entries.duplicate(true)


func load_rows(rows: Array) -> void:
	_entries = rows.duplicate(true)
