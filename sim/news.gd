extends RefCounted
## The village's daily news (decision 0040): at midnight the brain writes a sentence or two
## about the day, from what's in the chronicle. A day on which nothing happened has no news.

const Calendar := preload("res://calendar.gd")
const Thoughts := preload("res://thoughts.gd")
const World := preload("res://world.gd")

## The most lines in a request (thought_request.schema.json).
const MAX_LINES := 40

var _thoughts: Thoughts


func _init(world: World, thoughts: Thoughts) -> void:
	_thoughts = thoughts
	world.midnight.connect(_on_midnight)


## Everyone's evening reflection is in the queue by now, so this comes after those.
func _on_midnight(world: World) -> void:
	var last_minute := world.tick - 1
	var from := world.tick - Calendar.MINUTES_PER_DAY
	var lines := world.chronicle.lines_between(from, world.tick, MAX_LINES)
	if lines.is_empty():
		return
	var news := {"date_text": world.calendar.date_text(last_minute), "lines": lines}
	_thoughts.ask_about_village(
		world, {"kind": "news"}, _on_answer.bind(last_minute), {"news": news}
	)


func _on_answer(world: World, body: Dictionary, last_minute: int) -> void:
	if body["status"] == "ok" and body.has("news"):
		world.chronicle.add_news(last_minute, body["news"])
