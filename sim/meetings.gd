extends RefCounted
## Asks what each talk was about and how it went (decision 0022). How it went
## changes how the two feel about each other, and what it was about goes in their
## memory of it. Each talk is remembered once, when it has ended and the answer is
## in. Without an answer the talk still happens, but nobody knows what was said.

const Goals := preload("res://goals.gd")
const Memories := preload("res://memories.gd")
const Menu := preload("res://menu.gd")
const Messages := preload("res://client_messages.gd")
const Thoughts := preload("res://thoughts.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const TALK_TO := "talk_to"


class Talk:
	extends RefCounted
	var is_answered := false
	var summary := ""
	var ended := {}  # from Memories.describe_talk(), once it has


var _thoughts: Thoughts
var _memories: Memories
var _going_on: Dictionary[String, Talk] = {}  # both ids -> the talk


func _init(world: World, thoughts: Thoughts, memories: Memories) -> void:
	_thoughts = thoughts
	_memories = memories
	world.talk_started.connect(_on_talk_started)
	world.talk_ended.connect(_on_talk_ended)


## One thought for the two of them, by the one who isn't a child. Children among themselves
## just chat.
func _on_talk_started(world: World, a: Villager, b: Villager) -> void:
	if world.ageing.thinks_freely(a):
		_ask(world, a, b)
	elif world.ageing.thinks_freely(b):
		_ask(world, b, a)


func _ask(world: World, a: Villager, b: Villager) -> void:
	var detail := "talking with %s" % b.name
	if not a.place.is_empty():
		detail += " at %s" % Messages.place_text(a.place, world)
	var trigger := {"kind": "meeting", "detail": detail}
	var menu := [Menu.entry(Goals.kind(TALK_TO), [b])]
	var talk := Talk.new()
	if _thoughts.ask(world, a, trigger, menu, _on_answer.bind(a.id, b.id, talk), [b]):
		_going_on[_key(a, b)] = talk


func _on_talk_ended(world: World, a: Villager, b: Villager) -> void:
	var ended := _memories.describe_talk(world, a, b)
	var talk: Talk = _going_on.get(_key(a, b))
	_going_on.erase(_key(a, b))
	if talk == null:  # nobody was asked, or the sim restarted since
		_memories.remember_talk(world, ended, "")
	elif talk.is_answered:
		_memories.remember_talk(world, ended, talk.summary)
	else:
		talk.ended = ended


func _on_answer(world: World, body: Dictionary, a_id: String, b_id: String, talk: Talk) -> void:
	talk.is_answered = true
	if body["status"] == "ok":
		talk.summary = body.get("summary", "")
		var a := world.entities.get(a_id) as Villager
		var b := world.entities.get(b_id) as Villager
		if a != null and b != null:
			var tone: String = body.get("tone", "")
			world.feuds.talked(a, b, tone, world)
			world.relationships.nudge(a, b, tone, world.feuds.warmth(a, b))
			world.reputation.talked(a, b, tone, world)
	if not talk.ended.is_empty():
		_memories.remember_talk(world, talk.ended, talk.summary)


func _key(a: Villager, b: Villager) -> String:
	return "%s %s" % ([a.id, b.id] if a.id < b.id else [b.id, a.id])
