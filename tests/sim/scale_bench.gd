extends SceneTree
## How long a tick takes as the village grows (#389), and which systems take the time. Not a test:
## infra/scale_bench.sh runs it.
##
##   godot --headless --path sim -s <this file> -- <villagers> <ticks> <save folder>

const Construction := preload("res://construction.gd")
const SaveStore := preload("res://save_store.gd")

## World.step() goes through these, in this order. The entities come with them.
const SYSTEMS := [
	"weather",
	"ground",
	"floods",
	"tide",
	"ageing",
	"deaths",
	"courting",
	"births",
	"newcomers",
	"stores",
	"rats",
	"farming",
	"animals",
	"pets",
	"geese",
	"overuse",
	"self_build",
	"requests",
	"light",
	"water",
	"favor",
	"food_year",
	"belongings",
	"debts",
	"wealth",
	"cold",
	"routine",
	"techs",
	"eras",
	"reputation",
	"feuds",
	"guilds",
	"taboos",
	"tiredness",
	"accidents",
	"sickness",
	"habits"
]
const PEOPLE_PER_HOUSE := 5
const SHOWN := 10


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var people := args[0].to_int()
	var ticks := args[1].to_int()
	var here: String = get_script().resource_path.get_base_dir()
	var village: RefCounted = load(here.path_join("big_village.gd")).new({}, "bench", people)
	var world: RefCounted = village.world
	_house_everyone(world)
	for i in 180:  # until nine in the morning
		world.step()
	var slowest := 0
	var all := 0
	for i in ticks:
		var before := _now()
		world.step()
		var took := _now() - before
		all += took
		slowest = maxi(slowest, took)
	print(
		(
			"| %d | %.2f | %.1f | %s | %s |"
			% [
				people,
				all / 1000.0 / ticks,
				slowest / 1000.0,
				_by_system(world, ticks),
				_save(world, args[2])
			]
		)
	)
	quit()


## As many houses as they need, wherever there's room.
func _house_everyone(world: RefCounted) -> void:
	var homes := ["holt_house", "fenn_house", "reed_house"]
	var villagers: Array = world.entities_of("villager")
	while homes.size() * PEOPLE_PER_HOUSE < villagers.size():
		var spot := Construction.find_site("house", null, world)
		if not spot.is_finite():
			break
		var house := Construction.begin("house", spot, world)
		house.finish(Construction.kind("house")["place"])
		homes.append(house.id)
	for i in villagers.size():
		villagers[i].house = homes[i % homes.size()]


func _by_system(world: RefCounted, ticks: int) -> String:
	var took := {}
	for i in ticks:
		world._tick += 1
		_time(took, "villagers", func() -> void: _step_entities(world, true))
		_time(took, "other entities", func() -> void: _step_entities(world, false))
		_time(took, "households", func() -> void: world.Households.step(world))
		for system: String in SYSTEMS:
			_time(took, system, func() -> void: world.get(system).step(world))
		_time(took, "signals", func() -> void: _emit(world))
	var names := took.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return took[a] > took[b])
	var parts := PackedStringArray()
	for system: String in names.slice(0, SHOWN):
		parts.append("%s %.2f" % [system, took[system] / 1000.0 / ticks])
	return ", ".join(parts)


## CPU time of this thread in microseconds, so other programs on the core don't count. Falls back to
## the clock where /proc isn't there.
func _now() -> int:
	var file := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	if file == null:
		return Time.get_ticks_usec()
	return file.get_line().get_slice(" ", 0).to_int() / 1000


func _time(took: Dictionary, name: String, work: Callable) -> void:
	var before := _now()
	work.call()
	took[name] = took.get(name, 0) + _now() - before


## World.step() steps every entity right after the tide. Villagers apart from the rest.
func _step_entities(world: RefCounted, is_villager: bool) -> void:
	for id in world.entities.keys():
		var entity = world.entities.get(id)
		if entity != null and (entity.kind == "villager") == is_villager:
			entity.step(world)


func _emit(world: RefCounted) -> void:
	if world.calendar.minute_of_day(world._tick) == 0:
		world.midnight.emit(world)
	world.minute_passed.emit(world)


func _save(world: RefCounted, folder: String) -> String:
	var store := SaveStore.new(folder)
	var before := _now()
	var is_saved: bool = store.write(world)
	var took := (_now() - before) / 1000.0
	if not is_saved:
		return "not saved"
	var size := 0
	for file in DirAccess.get_files_at(folder):
		size = maxi(size, FileAccess.get_file_as_bytes(folder.path_join(file)).size())
	return "%.0f ms, %d KB" % [took, size / 1024]
