extends RefCounted
## What happened in the village, one line per event: talks, finished buildings, and what
## the god did about requests. Unlike a villager's memory it belongs to the world, and
## it's saved with it.
##
## Next to these recent lines it has the history, which is kept for good: births, weddings,
## deaths and firsts. And the news: what the brain wrote about each day (see news.gd).

## Placeholder. When there's more, the oldest are forgotten.
const MAX_ENTRIES := 200

## As long as a line can be in a message.
const MAX_LINE := 160

## Placeholder. One a day.
const MAX_NEWS := 200

## Two of the kinds in the history. All of them are in content/happenings/.
const BIRTH := "birth"
const WEDDING := "wedding"

## {tick, kind, text, villager_ids}, oldest first.
var history: Array[Dictionary] = []

## {tick, text}, oldest first. `tick` is the last minute of the day it's about.
var news: Array[Dictionary] = []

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


## Lines from `from` up to and without `to`, oldest first. When there are more than `most`,
## what's in the history stays and the oldest of the rest go.
func lines_between(from: int, to: int, most: int) -> Array:
	return rows_between(from, to, most).map(func(entry: Array) -> String: return entry[1])


## The same as [tick, line].
func rows_between(from: int, to: int, most: int) -> Array:
	var found := _entries.filter(
		func(entry: Array) -> bool: return entry[0] >= from and entry[0] < to
	)
	var notable := history.map(func(one: Dictionary) -> String: return one["text"])
	for entry: Array in found.duplicate():
		if found.size() > most and entry[1] not in notable:
			found.erase(entry)
	return found.slice(-most)


## Something for the history, and with it for the recent lines.
## `more` can have `where` and `cause`, see happenings.gd.
func keep(tick: int, kind: String, line: String, villager_ids := [], more := {}) -> void:
	add(tick, line)
	var text := line.left(MAX_LINE)
	var entry := {"tick": tick, "kind": kind, "text": text, "villager_ids": villager_ids}
	history.append(entry.merged(more))


func add_news(tick: int, text: String) -> void:
	news.append({"tick": tick, "text": text})
	if news.size() > MAX_NEWS:
		news.pop_front()
	add(tick, _shortened(text))


## Cut after a whole word if it's too long for a line.
static func _shortened(text: String) -> String:
	if text.length() <= MAX_LINE:
		return text
	var cut := text.left(MAX_LINE - 1)
	return cut.left(maxi(cut.rfind(" "), 1)) + "…"


func save_rows() -> Array:
	return _entries.duplicate(true)


func load_rows(rows: Array) -> void:
	_entries = rows.duplicate(true)


## `rows` as from JSON, where every number is a float.
func load_history(rows: Array) -> void:
	history.clear()
	for row: Dictionary in rows:
		history.append(row.merged({"tick": int(row["tick"])}, true))


func load_news(rows: Array) -> void:
	news.clear()
	for row: Dictionary in rows:
		news.append(row.merged({"tick": int(row["tick"])}, true))
