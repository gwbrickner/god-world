extends RefCounted
## What a scholar's idea is about (#311): a rule compares its words with the `words` of each tech.
## The scholar isn't told what could be learned, because then every idea came from that list.

const Techs := preload("res://techs.gd")

## A word in the title counts more than one in the reason, and it takes this much for a tech.
const IN_TITLE := 2
const IN_REASON := 1
const ENOUGH := 2


## The id of the tech that it fits best, or "" for an idea about something else.
static func tech_for(title: String, reason: String) -> String:
	var best := ""
	var most := ENOUGH - 1
	var ids := Techs.all_techs().keys()
	ids.sort()
	for id: String in ids:
		var fits := 0
		for word: String in Techs.tech(id).get("words", []):
			fits += IN_TITLE * int(_has(title, word)) + IN_REASON * int(_has(reason, word))
		if fits > most:
			best = id
			most = fits
	return best


## Whether a word in the text begins like this: "jar" is in "clay jars", and "wells" isn't in
## "as well".
static func _has(text: String, word: String) -> bool:
	var plain := " "
	for letter in text.to_lower():
		plain += letter if letter >= "a" and letter <= "z" else " "
	return " " + word in plain
