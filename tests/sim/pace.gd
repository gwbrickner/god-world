extends SceneTree
## How long a village of 15 takes to learn the Medieval techs (#310, decision 0045), without
## a model. Not a test: it takes minutes, and it's for choosing what the techs cost.
##
## The village is in big_village.gd. They build what they need by themselves. Scholars aren't
## here, so their points are added every morning.
##
##   godot --headless --path sim -s <this file> -- <game years> <scholar thoughts a day>
##       [cost of tier 1, 2 and 3]
##
## Costs are the ones in content/techs, unless they're given.

const Construction := preload("res://construction.gd")
const Techs := preload("res://techs.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const DAYS_PER_YEAR := 40

var _hours: Dictionary[String, int] = {}
var _pressing: Dictionary[String, int] = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var years := args[0].to_float()
	var thoughts := args[1].to_int()
	if args.size() >= 5:
		_set_costs([args[2].to_float(), args[3].to_float(), args[4].to_float()])
	# Loaded here because it isn't part of the project folder.
	var here: String = get_script().resource_path.get_base_dir()
	var village: RefCounted = load(here.path_join("big_village.gd")).new({})
	var world: World = village.world
	var started := Time.get_ticks_msec()
	var known := 0
	while world.tick < years * DAYS_PER_YEAR * DAY:
		world.step()
		if world.tick % 60 == 30:
			_count(world)
		if world.calendar.minute_of_day(world.tick) == 0:
			village.hold_ages()
			for i in thoughts:
				world.techs.add_scholar_points(world)
		while known < world.techs.known.size():
			var id: String = world.techs.known.keys()[known]
			known += 1
			print("%5.1f years: %s" % [_years(world.techs.known[id]), id])
	_report(world, years, (Time.get_ticks_msec() - started) / 1000.0)
	quit()


static func _years(tick: int) -> float:
	return tick / float(DAYS_PER_YEAR * DAY)


## Tiers go by the cheapest, middle and dearest cost in content/techs.
func _set_costs(costs: Array) -> void:
	var tiers := {}
	for tech: Dictionary in Techs.all_techs().values():
		tiers[tech["cost"]] = true
	var old := tiers.keys()
	old.sort()
	assert(old.size() == costs.size(), "content/techs doesn't have three costs")
	for tech: Dictionary in Techs.all_techs().values():
		tech["cost"] = costs[old.find(tech["cost"])]


func _count(world: World) -> void:
	for villager: Villager in world.entities_of("villager"):
		var job := Techs._job_at_work(villager)
		if not job.is_empty():
			_hours[job] = _hours.get(job, 0) + 1
	for need: String in Techs.pressing_needs(world):
		_pressing[need] = _pressing.get(need, 0) + 1


func _report(world: World, years: float, seconds: float) -> void:
	print(
		(
			"%d villagers after %.1f years, %.0f s"
			% [world.entities_of("villager").size(), years, seconds]
		)
	)
	for job: String in _hours:
		print("  %s: %.0f hours of work a year" % [job, _hours[job] / years])
	for need: String in _pressing:
		var share := _pressing[need] / (years * DAYS_PER_YEAR * 24.0)
		print("  short of %s %.0f%% of the time" % [need, 100.0 * share])
	for id: String in world.techs.learnable():
		var progress: float = world.techs.progress.get(id, 0.0)
		print("  still learning %s: %.0f of %.0f" % [id, progress, Techs.tech(id)["cost"]])
	print("  can build: %s" % [Construction.known(world)])
