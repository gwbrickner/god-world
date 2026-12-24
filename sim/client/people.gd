extends RefCounted
## Who is whose family, in words, from the `families` message: for the villager card and the
## chronicle. Names can be clicked: they're links with the villager's id.

const ViewModel := preload("res://client/view_model.gd")

const STAGES := {"courting": "Courting", "engaged": "Engaged to", "married": "Married to"}
const CAUSES := {
	"old_age": "old age", "hunger": "hunger", "sickness": "sickness", "struck": "lightning"
}
const HEALTH := {
	"ill": "Gravely ill",
	"starving": "Sick from hunger",
	"sick": "Sick",
	"injured": "Hurt, and resting",
}


## Text from the sim can't make links or colors of its own.
static func plain(text: String) -> String:
	return text.replace("[", "[lb]")


static func link(id: String, model: ViewModel) -> String:
	return "[url=%s]%s[/url]" % [id, plain(name_of(id, model))]


static func name_of(id: String, model: ViewModel) -> String:
	if id in model.people:
		return model.people[id]["name"]
	return model.villagers[id].name if id in model.villagers else id


static func is_dead(id: String, model: ViewModel) -> bool:
	return "died" in model.people.get(id, {})


## The oldest first.
static func children_of(id: String, model: ViewModel) -> Array:
	var found: Array = model.people.values().filter(
		func(person: Dictionary) -> bool: return id in person["parents"]
	)
	found.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return [-a["age"], a["id"]] < [-b["age"], b["id"]]
	)
	return found.map(func(person: Dictionary) -> String: return person["id"])


## Partner, parents and children, a line each. "" before the families are known.
static func family_text(id: String, model: ViewModel) -> String:
	if id not in model.people:
		return ""
	var person: Dictionary = model.people[id]
	var lines := PackedStringArray()
	if person["partner"] != null:
		var stage: String = person["partner"]["stage"]
		var words: String = STAGES.get(stage, stage.capitalize())
		lines.append("%s %s" % [words, link(person["partner"]["villager_id"], model)])
	for kin: Array in [["Parents", person["parents"]], ["Children", children_of(id, model)]]:
		if not kin[1].is_empty():
			lines.append("%s: %s" % [kin[0], links(kin[1], model)])
	return "\n".join(lines)


## Whom family_text() names: partner, parents and children.
static func closest_kin(id: String, model: ViewModel) -> Array:
	if id not in model.people:
		return []
	var person: Dictionary = model.people[id]
	var found: Array = person["parents"] + children_of(id, model)
	if person["partner"] != null:
		found.append(person["partner"]["villager_id"])
	return found


static func links(ids: Array, model: ViewModel) -> String:
	return ", ".join(ids.map(func(id: String) -> String: return link(id, model)))


## Like "Died of old age at 80, summer day 3, year 2".
static func death_text(person: Dictionary) -> String:
	var died: Dictionary = person["died"]
	var cause: String = CAUSES.get(died["cause"], died["cause"])
	return "Died of %s at %d, %s" % [cause, person["age"], died["date"]]


## While a funeral lasts there are only flowers and candles, and the stone stands afterwards.
static func graves_with_a_stone(model: ViewModel) -> Array:
	var buried: String = model.funeral.get("villager_id", "")
	return model.graves.filter(func(grave: Dictionary) -> bool: return grave["id"] != buried)


static func grave_text(grave: Dictionary, model: ViewModel) -> String:
	var lines := [grave["name"]]
	if is_dead(grave["id"], model):
		lines.append(death_text(model.people[grave["id"]]))
	else:
		lines.append(
			"Died of %s at %d" % [CAUSES.get(grave["cause"], grave["cause"]), grave["age"]]
		)
	return "\n".join(lines)
