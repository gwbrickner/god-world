extends SceneTree
## What a hazard does to the village of 15 in big_village.gd, without a model (Living world,
## decision 0046). Not a test: it takes minutes. Run it with the hazard on and off.
##
##   godot --headless --path sim -s <this file> -- <game years> '<changes to the config>'
##       [<any word, for other luck> [<villagers, 15 without it>]]
##
## The changes are JSON, like '{"accidents": {"on": false}}'.

const DAY := 1440
const DAYS_PER_YEAR := 40

var _at_first := 0
var _deaths: Dictionary[String, int] = {}
var _events: Dictionary[String, int] = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var years := args[0].to_float()
	var changes: Dictionary = JSON.parse_string(args[1]) if args.size() > 1 else {}
	# Loaded here because it isn't part of the project folder.
	var here: String = get_script().resource_path.get_base_dir()
	var village: RefCounted = load(here.path_join("big_village.gd")).new(
		changes,
		args[2] if args.size() > 2 else "big village",
		args[3].to_int() if args.size() > 3 else 15
	)
	var world: RefCounted = village.world
	_at_first = world.entities_of("villager").size()
	world.died.connect(
		func(_w: RefCounted, one: Dictionary, _m: Array) -> void: _add(_deaths, one["cause"])
	)
	if world.has_signal("was_hurt"):
		world.was_hurt.connect(func(_w: RefCounted, _v: RefCounted) -> void: _add(_events, "hurt"))
	var food := []
	var most_tired := 0.0
	var away := 0
	while world.tick < years * DAYS_PER_YEAR * DAY:
		world.step()
		if world.calendar.minute_of_day(world.tick) != 0:
			continue
		village.hold_ages()
		food.append(world.farming.days_of_food(world))
		for villager: RefCounted in world.entities_of("villager"):
			most_tired = maxf(
				most_tired, villager.get("tiredness") if "tiredness" in villager else 0.0
			)
			away += int(world.ageing.stays_home(villager))
	var sorted := food.duplicate()
	sorted.sort()
	print("RESULT %s %s" % [JSON.stringify(changes), world.world_id])
	print(
		(
			"  villagers: %d -> %d, deaths %s"
			% [_at_first, world.entities_of("villager").size(), _deaths]
		)
	)
	print(
		(
			"  days of food: lowest %.1f, middle %.1f, at the end %.1f"
			% [sorted[0], sorted[sorted.size() / 2], food[-1]]
		)
	)
	print("  hazards: %s, most tired %.2f" % [_events, most_tired])
	print("  days in bed or too small to leave home, all together: %d" % away)
	print(
		(
			"  food made %d, used %d"
			% [world.stores.made.get("food", 0), world.stores.used.get("food", 0)]
		)
	)
	quit()


static func _add(to: Dictionary, what: String) -> void:
	to[what] = to.get(what, 0) + 1
