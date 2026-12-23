extends RefCounted
## What somebody looks like, as the artist's kit takes it (look/people.gd): from what the sim
## sends, and for the rest a choice from their id, so it's the same on every device and stays
## the same for life.

const ViewModel := preload("res://client/view_model.gd")

## A family's colour on their clothes, in the order of the panel's family colours. The palette
## has no purple, so the fourth is orange.
const FAMILY: Array[String] = ["clothes_warm", "lamplight", "clothes_cool", "orange", "green"]

const ADULT := "adult"
const ELDER := "elder"
const BODIES: Array[String] = ["small_child", "child", ADULT, ELDER]

## For a sim that doesn't send the body, but the age. As in content/config/world.json, except
## for the smallest ones, which the sim doesn't tell apart there.
const SMALL_CHILD_BELOW := 6
const CHILD_BELOW := 16
const ELDER_FROM := 60

const HAIR: Array[String] = ["hair_short", "hair_long", "hair_bun"]
const SKINS := 5
const HAIR_COLOURS := 4

## Out of ten: who wears a dress, and who of the others has a beard once they're grown up.
const DRESSES := 4
const BEARDS := 4


## `colours` is what people.json allows, and `family` the number of their family.
static func of(id: String, model: ViewModel, family: int, colours: Dictionary) -> Dictionary:
	var villager := model.villagers[id]
	var sent := villager.looks
	var body: String = sent.get("body", "")
	if body not in BODIES:
		body = _body_by_age(model.people.get(id, {}).get("age", -1))
	var accent := FAMILY[family % FAMILY.size()]
	var tops: Array = colours["top"].filter(func(top: String) -> bool: return top != accent)
	var wears_dress := _roll(id, "cut", 10) < DRESSES
	var is_grown := body in [ADULT, ELDER]
	return {
		"size": body,
		"skin": int(sent.get("skin", 1 + _roll(id, "skin", SKINS))),
		"hair_colour": _hair_colour(body, sent.get("hair", 1 + _roll(id, "hair", HAIR_COLOURS))),
		"hair": HAIR[_roll(id, "style", HAIR.size())],
		"cut": "dress" if wears_dress else "robe" if body == ELDER else "tunic",
		"beard": is_grown and not wears_dress and _roll(id, "beard", 10) < BEARDS,
		"top": tops[_roll(id, "top", tops.size())],
		"legs": colours["legs"][_roll(id, "legs", colours["legs"].size())],
		"family": accent,
		"trade": villager.trade if is_grown else "",
	}


## Every colour that a family has goes by this number: clothes, flags, the band around a boat and
## old patches. The sim gives each one for good. An older sim doesn't, and then it's their place
## among those who live, which changes when one dies out.
static func number_of(family: String, model: ViewModel) -> int:
	if family in model.family_numbers:
		return int(model.family_numbers[family])
	var living := {}
	for villager: ViewModel.Villager in model.villagers.values():
		living[villager.family] = true
	var names := living.keys()
	names.sort()
	var number := names.find(family)
	return number if number >= 0 else absi(family.hash())


static func colour_of(family: String, model: ViewModel) -> String:
	return FAMILY[number_of(family, model) % FAMILY.size()]


## Grey with age, whatever it was.
static func _hair_colour(body: String, hair: int) -> String:
	return "hair_elder" if body == ELDER else "hair_%d" % hair


static func _body_by_age(age: int) -> String:
	if age < 0 or age >= CHILD_BELOW:
		return ELDER if age >= ELDER_FROM else ADULT
	return "small_child" if age < SMALL_CHILD_BELOW else "child"


static func _roll(id: String, what: String, sides: int) -> int:
	return (id + what).hash() % sides
