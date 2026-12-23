extends RefCounted
## How somebody gets to a place that can't be walked to straight: through the gate of a fence, or
## around a fire. The ways of the sim end outside of it.

## The last step before it, and the first one in it.
var outside := Vector2.ZERO
var inside := Vector2.ZERO


func is_same(other: RefCounted) -> bool:
	return other != null and other.outside == outside and other.inside == inside


## Whether somebody there goes on by their own steps, also when the sim's way isn't over yet: its
## last part may lead right through.
func takes_over(_at: Vector2) -> bool:
	return false


## Whether somebody there is in it already.
func encloses(_at: Vector2) -> bool:
	return false


func way_out(_at: Vector2) -> Array[Vector2]:
	return [outside]


## The corners to walk by from one place outside of it to another.
func around(_from: Vector2, _to: Vector2) -> Array[Vector2]:
	return []
