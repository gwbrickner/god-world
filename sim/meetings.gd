extends RefCounted
## Asks what each talk was about, and lets how it went change how the two feel
## about each other (decision 0022). Without an answer the talk still happens, and
## changes nothing.

const Goals := preload("res://goals.gd")
const Menu := preload("res://menu.gd")
const Messages := preload("res://client_messages.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const TALK_TO := "talk_to"

var _thoughts: Thoughts


func _init(world: World, thoughts: Thoughts) -> void:
	_thoughts = thoughts
	world.talk_started.connect(_on_talk_started)


## One thought for the two of them.
func _on_talk_started(world: World, a: Villager, b: Villager) -> void:
	var detail := "talking with %s" % b.name
	if not a.place.is_empty():
		detail += " at %s" % Messages.place_text(a.place, world)
	var trigger := {"kind": "meeting", "detail": detail}
	var menu := [Menu.entry(Goals.kind(TALK_TO), [b])]
	_thoughts.ask(world, a, trigger, menu, _on_answer.bind(a.id, b.id), [b])


func _on_answer(world: World, body: Dictionary, a_id: String, b_id: String) -> void:
	var a := world.entities.get(a_id) as Villager
	var b := world.entities.get(b_id) as Villager
	if a != null and b != null and body["status"] == "ok":
		world.relationships.nudge(a, b, body.get("tone", ""))
