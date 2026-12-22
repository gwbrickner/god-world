class_name BigDayChecks
extends RefCounted
## Puts up every big day on level and on rolling ground, and says what's wrong: legs that don't
## reach the ground, a table that sinks into it, or a string that somebody walks into. moves_show.gd
## runs it without a window.

## A grown-up with a hat is this tall.
const HEAD_ROOM := 1.3
## How high the tops are that have to stay clear of the ground.
const TABLE_TOP := {"long_table": 0.6, "long_bench": 0.42, "stage": 0.36}
## No part of a table top may be nearer to the ground than this.
const CLEAR := 0.12


static func problems(parent: Node3D, models: ModelSet) -> Array[String]:
	var found: Array[String] = []
	var days := BigDays.new(models)
	for ground: Callable in [_level, _rolling]:
		for day: String in days.data:
			var middle := Vector3(0.0, ground.call(0.0, 0.0), 0.0)
			var feast := days.put_up(parent, day, middle, ground, 20.0)
			found.append_array(_standing(days, feast, day, ground))
			for hung: Node3D in feast.get_children().slice(days.data[day]["things"].size()):
				found.append_array(_hanging(hung, day, ground))
			for one: Dictionary in days.data[day]["people"]:
				if one.has("spot") and not days.spot(feast, one["spot"][0], one["spot"][1]):
					found.append("%s: nobody can be at %s" % [day, one["spot"]])
			feast.free()
	return found


static func _level(_x: float, _z: float) -> float:
	return 0.0


## The same waves as the look test's `--rolling`: about one metre up in four, at the steepest.
static func _rolling(x: float, z: float) -> float:
	return 0.42 * sin(x * 0.62 + 0.8) * cos(z * 0.55)


static func _standing(days: BigDays, feast: Node3D, day: String, ground: Callable) -> Array[String]:
	var found: Array[String] = []
	for i in (days.data[day]["things"] as Array).size():
		var name: String = days.data[day]["things"][i][0]
		var model := feast.get_child(i) as Node3D
		var box := ModelSet.box(model)
		var size: Vector2 = BigDays.LEVEL.get(name, Vector2.ZERO)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var at := corner * size / 2.0
			var foot := model.to_global(Vector3(at.x, box.position.y, at.y))
			if foot.y > float(ground.call(foot.x, foot.z)) + 0.02:
				found.append("%s: a leg of %s hangs in the air" % [day, name])
			var top := model.to_global(Vector3(at.x, TABLE_TOP.get(name, 1.0), at.y))
			if top.y < float(ground.call(top.x, top.z)) + CLEAR:
				found.append("%s: %s sinks into the ground" % [day, name])
	return found


static func _hanging(hung: Node3D, day: String, ground: Callable) -> Array[String]:
	for piece: Node3D in hung.get_children():
		var box := ModelSet.box(piece)
		var low := piece.to_global(Vector3(0.0, box.position.y, 0.0))
		if low.y < float(ground.call(low.x, low.z)) + HEAD_ROOM:
			return [
				(
					"%s: a string hangs %.2f metres above the ground"
					% [day, low.y - ground.call(low.x, low.z)]
				)
			]
	return []
