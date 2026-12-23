extends RefCounted
## Which of the god's powers comes first among the cards (#646): what helps right now, then the
## gifts, then what he can do at any time, then the ladder of punishments, and at the end what has
## nothing to do right now. It goes by what the sim says about a power. Only a few that depend on
## the weather or on somebody's health are known by name.

const ViewModel := preload("res://client/view_model.gd")

const NOW := "Helps right now"
const GIFTS := "Gifts"
const ALWAYS := "At any time"
const ANGER := "When they anger you"
const LATER := "Not needed right now"
const SECTIONS: Array[String] = [NOW, GIFTS, ALWAYS, ANGER, LATER]

const WET: Array[String] = ["rain", "storm", "snow"]
const STORM := "storm"
const DROUGHT := "drought"
const CLEAR := "clear"
## Among those at any time: what needs nothing, then what's for somebody, then the land.
const NEEDS: Array[String] = ["nothing", "villager", "place", "spot"]


## [heading, powers] for each section that has any.
static func sections(powers: Array, model: ViewModel) -> Array:
	var found := {}
	for power: Dictionary in powers:
		found.get_or_add(section_of(power, model), []).append(power)
	var all := []
	for heading in SECTIONS:
		if heading in found:
			found[heading].sort_custom(_comes_before)
			all.append([heading, found[heading]])
	return all


static func section_of(power: Dictionary, model: ViewModel) -> String:
	if "gives" in power or "count" in power:
		return GIFTS
	if "step" in power:
		return ANGER
	var use := _use_now(power, model)
	return ALWAYS if use == 0 else NOW if use > 0 else LATER


## 1 for one that helps right now, -1 for one that can't do anything, and 0 for all others.
static func _use_now(power: Dictionary, model: ViewModel) -> int:
	var sky: String = model.weather.get("kind", "")
	var is_ill := func(one: ViewModel.Villager) -> bool: return not one.health.is_empty()
	var helps := {
		"field": not model.fields.is_empty(),
		"site": not model.projects.is_empty(),
		"heal": model.villagers.values().any(is_ill),
		"calm_storm": STORM in [sky, model.weather.get("coming", "")],
		"clear_sky": sky in WET,
		"bring_rain": sky == DROUGHT,
	}
	var about: String = power["on"] if power.get("on", "") in helps else power["id"]
	if about not in helps:
		return 0
	if helps[about]:
		return 1
	# Under clouds both can still change something.
	var could: bool = (
		about == "clear_sky" and sky != CLEAR or about == "bring_rain" and sky not in WET
	)
	return 0 if could else -1


static func _comes_before(one: Dictionary, other: Dictionary) -> bool:
	return _order(one) < _order(other)


static func _order(power: Dictionary) -> Array:
	return [int(power.get("step", 0)), NEEDS.find(power["needs"]), power["label"]]
