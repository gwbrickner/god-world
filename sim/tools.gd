extends RefCounted
## Tools that villagers work with (decision 0028, point 8). Whoever gathers or builds
## gets one from a store if there is one, and is faster with it until it's worn out.
## One in use isn't in their hands anymore: `Villager.tool_uses` is how much more it
## can take.

const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const TOOL := "tool"
const FETCH := "fetch_tool"

var _speed := 1.0
var _uses := 0.0


## Takes the `economy` block of content/config/world.json.
func _init(economy: Dictionary) -> void:
	_speed = economy["tool_speed"]
	_uses = economy["tool_uses"]


## How many times as fast as without one they work.
func speed_of(villager: Villager) -> float:
	return _speed if villager.tool_uses > 0.0 else 1.0


## Whether they have a tool with less than this share of its uses left.
func is_worn(villager: Villager, share: float) -> bool:
	return villager.tool_uses > 0.0 and villager.tool_uses < _uses * share


## Wears their tool, if they have one. One use is a thing gathered or an hour of building.
func wear(villager: Villager, uses: float, world: RefCounted) -> void:
	if villager.tool_uses <= 0.0:
		return
	villager.tool_uses = maxf(villager.tool_uses - uses, 0.0)
	if villager.tool_uses <= 0.0:
		world.stores.count_worn_out(TOOL)
		world.belongings.wore_out(villager)


## Getting a tool, as a task (see work.gd). {} if they have one or there's none left.
func task_for(villager: Villager, world: RefCounted) -> Dictionary:
	if villager.tool_uses > 0.0:
		return {}
	var store: Place = world.stores.nearest_with(TOOL, villager, world)
	return {} if store == null else {"id": FETCH, "target": store.id, "until_tick": 0}


## One tick of getting one, for someone who isn't on the way. Returns false once they
## have it, or if someone else got the last one.
func step(villager: Villager, task: Dictionary, world: RefCounted) -> bool:
	if villager.place != task["target"]:
		if world.stores.reserve(villager, task["target"], TOOL, 1, world) == 0:
			return false
		return villager.walk_to(task["target"], world)
	if villager.reserved.get("item") != TOOL:
		world.stores.reserve(villager, task["target"], TOOL, 1, world)
	if world.stores.take(villager, world) > 0:
		world.stores.start_using(villager, TOOL)
		villager.tool_uses = _uses
		world.belongings.got_tool(villager)
	return false


## A broken heirloom is as good as new. For the books it's another tool.
func mended(villager: Villager, world: RefCounted) -> void:
	world.stores.make(villager, TOOL, 1)
	world.stores.start_using(villager, TOOL)
	villager.tool_uses = _uses
