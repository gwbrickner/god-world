extends RefCounted
## What a need's bar says about somebody (#646). A full bar is good, so "Hunger 94%" read as if they
## were starving.

## From so much of 100 on, each with its word below. Under 50 they look after it themselves, see
## `act_below` in content/needs/.
const FROM: Array[float] = [75.0, 50.0, 20.0, 0.0]
const WORDS := {
	"hunger": ["Well fed", "Fed", "Hungry", "Very hungry"],
	"rest": ["Rested", "Awake", "Tired", "Exhausted"],
	"warmth": ["Warm", "Warm enough", "Cold", "Freezing"],
	"social": ["In good company", "Not alone", "Lonely", "Very lonely"],
	"safety": ["Safe", "Fairly safe", "Uneasy", "Afraid"],
	"purpose": ["Feels useful", "Has a purpose", "Feels idle", "Feels useless"],
}


## For a need that nobody has words for yet it's the need's own name.
static func of(need: String, value: float) -> String:
	if need not in WORDS:
		return need.replace("_", " ").capitalize()
	for i in FROM.size():
		if value >= FROM[i]:
			return WORDS[need][i]
	return WORDS[need][-1]
