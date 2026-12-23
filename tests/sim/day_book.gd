extends RefCounted
## The first year day by day, for year.gd: how much food there is, where it came from and who
## brought it, how long they walked for it, and the storms (#351).

const DAYS := 40

var _made: Dictionary[String, int] = {}  # today, by source
var _gone: Dictionary[String, int] = {}  # today: eaten, spoiled, rats and geese
var _hands: Dictionary[String, bool] = {}  # who brought food today
var _walking := 0  # minutes of all of them on the way to food
var _at_it := 0  # and there
var _storm := 0  # minutes
var _is_done := false


## From food_books.gd.
func came(villager: RefCounted, source: String, count: int) -> void:
	var from := "elsewhere" if source.is_empty() else source
	_made[from] = _made.get(from, 0) + count
	_hands[villager.id] = true


func went(where: String, count: int) -> void:
	_gone[where] = _gone.get(where, 0) + count


## Once a tick.
func step(world: RefCounted) -> void:
	if _is_done:
		return
	_storm += int(world.weather.is_storming())
	for villager: RefCounted in world.entities_of("villager"):
		var goal := world.entities.get(villager.task.get("target", "")) as RefCounted
		if goal != null and goal.kind == "place" and _has_food(goal):
			_walking += int(villager.is_walking())
			_at_it += int(not villager.is_walking())


static func _has_food(place: RefCounted) -> bool:
	return "food_source" in place.resource or not place.crop.is_empty()


## At midnight.
func end_day(world: RefCounted) -> void:
	if _is_done:
		return
	var day: int = world.calendar.days_elapsed(world.tick)
	var wild := {}
	for place: RefCounted in world.entities_of("place"):
		if "food_source" in place.resource:
			var source: String = place.resource["food_source"]
			wild[source] = wild.get(source, 0) + int(place.left)
	var jobs := {}
	for villager: RefCounted in world.entities_of("villager"):
		var job: String = villager.job if not villager.job.is_empty() else "none"
		jobs[job] = jobs.get(job, 0) + 1
	var states := {}
	for field: RefCounted in world.farming.fields(world):
		states[field.crop["state"]] = states.get(field.crop["state"], 0) + 1
	var line := {
		"day": day,
		"people": world.entities_of("villager").size(),
		"days_of_food": snappedf(world.farming.days_of_food(world), 0.1),
		"stores": world.stores.totals(world).get("food", 0),
		"came": _made,
		"went": _gone,
		"hands": _hands.size(),
		"walking": _walking,
		"at_it": _at_it,
		"wild": wild,
		"fields": states,
		"jobs": jobs,
		"storm_hours": snappedf(_storm / 60.0, 0.1),
	}
	print("DAY %s" % JSON.stringify(line))
	_is_done = day >= DAYS
	_made.clear()
	_gone.clear()
	_hands.clear()
	_walking = 0
	_at_it = 0
	_storm = 0
