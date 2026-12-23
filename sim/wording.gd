extends RefCounted
## Words for people, places and orders, for what villagers remember and think about.

const Jobs := preload("res://jobs.gd")
const Messages := preload("res://client_messages.gd")
const Villager := preload("res://villager.gd")


## Their first name, or the full one if someone else has the same first name.
static func name_of(villager: Villager, world: RefCounted) -> String:
	var first := villager.name.get_slice(" ", 0)
	for other: Villager in world.entities_of("villager"):
		if other != villager and other.name.get_slice(" ", 0) == first:
			return villager.name
	return first


## "the well", or "the Holt house" for a place someone lives in. The wreck is one too.
static func place(id: String, world: RefCounted) -> String:
	for villager: Villager in world.entities_of("villager"):
		if villager.house == id:
			return "the %s" % world.entities[id].label.trim_prefix("The ")
	return Messages.place_text(id, world)


## A place or a villager.
static func target(id: String, world: RefCounted) -> String:
	var villager := world.entities[id] as Villager
	return place(id, world) if villager == null else name_of(villager, world)


## For example "walk to the well" or "wait at the well until 12:00". `kind` is the
## order's content, and `order` is as in Villager.order.
static func task(order: Dictionary, kind: Dictionary, world: RefCounted) -> String:
	var until: int = order["until_tick"]
	var where := ""
	if kind["target"] == "job":
		where = Jobs.label(order["target"])
	elif kind["target"] == "building":
		where = world.entities[order["target"]].label
	elif order["target"] in world.entities:
		where = target(order["target"], world)
	# The plan's wording for several villagers fits after "to" as well.
	var wording: Dictionary = kind.get("readback", {})
	var text: String = wording.get("many_until" if until > 0 else "many", "")
	if text.is_empty():
		text = "%s %s" % [kind["label"].to_lower(), where]
	text = text.replace("{target}", where).strip_edges()
	if until == 0:
		return text
	var end: String = world.calendar.time_text(until)
	return "%s until %s" % [text, end if until - world.tick >= 1440 else end.right(5)]
