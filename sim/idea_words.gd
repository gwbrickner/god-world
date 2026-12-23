extends RefCounted
## What a scholar's idea is about (#311, #710): a rule compares its words with the `words` of each
## building and tech. The scholar isn't told what could be learned, because then every idea came from
## that list, and though it knows the names of all buildings, it gives them other names.

const Construction := preload("res://construction.gd")
const Techs := preload("res://techs.gd")

## A word in the title counts more than one in the reason, and it takes this much for a match.
const IN_TITLE := 2
const IN_REASON := 1
const ENOUGH := 2

## Words that say nothing about what an idea is, for comparing two titles.
const SMALL := ["a", "an", "the", "of", "for", "to", "and", "in", "on", "by", "with", "our", "new"]
const SMALLER := ["better", "bigger", "small", "large", "shared", "communal", "village", "area"]
## Two titles are the same idea when they share so much of the words that matter.
const SAME := 0.5


## The id of the tech that it fits best, or "" for an idea about something else.
static func tech_for(title: String, reason: String) -> String:
	return _best(Techs.all_techs().values(), title, reason)[0]


## The building that it fits best, or "" when it fits a tech better, or nothing.
static func building_for(title: String, reason: String) -> String:
	var found := _best(Construction.all_kinds(), title, reason)
	return found[0] if found[1] >= _best(Techs.all_techs().values(), title, reason)[1] else ""


## [id, how well it fits], or ["", 0].
static func _best(kinds: Array, title: String, reason: String) -> Array:
	var best := ["", 0]
	var by_id := {}
	for kind: Dictionary in kinds:
		by_id[kind["id"]] = kind
	var ids := by_id.keys()
	ids.sort()
	for id: String in ids:
		var fits := 0
		for word: String in by_id[id].get("words", []):
			fits += IN_TITLE * int(_has(title, word)) + IN_REASON * int(_has(reason, word))
		if fits >= ENOUGH and fits > best[1]:
			best = [id, fits]
	return best


## Whether two titles are the same idea under another name.
static func is_same(title: String, other: String) -> bool:
	var here := _words_that_matter(title)
	var there := _words_that_matter(other)
	var both := here.filter(func(word: String) -> bool: return word in there)
	return not both.is_empty() and both.size() >= SAME * maxi(here.size(), there.size())


static func _words_that_matter(title: String) -> Array:
	var found := []
	for word in _plain(title).split(" ", false):
		var stem := word.trim_suffix("s")
		if word not in SMALL and word not in SMALLER and stem not in found:
			found.append(stem)
	return found


## Whether a word in the text begins like this: "jar" is in "clay jars", and "wells" isn't in
## "as well".
static func _has(text: String, word: String) -> bool:
	return " " + word in _plain(text)


static func _plain(text: String) -> String:
	var plain := " "
	for letter in text.to_lower():
		plain += letter if letter >= "a" and letter <= "z" else " "
	return plain
