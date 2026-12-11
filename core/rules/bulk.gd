class_name Bulk
extends RefCounted
## How much a hero can carry (PLAN.md, section 4.1). Pure math, no nodes.
##
## Everything here is counted in tenths, so light items add up exactly: ten 0.1
## items are 1 Bulk with no float drift. 10 tenths are 1 Bulk, and the unit is in
## every function name so no caller has to remember it.

## Total Bulk of a list of items, in tenths.
static func total_tenths(items: Array[ItemData]) -> int:
	var sum := 0
	for item in items:
		sum += roundi(item.bulk * 10.0)
	return sum


## The most Bulk a hero can carry: 5 plus the Strength modifier, in tenths.
static func limit_tenths(strength_modifier: int) -> int:
	return (5 + strength_modifier) * 10


## More Bulk than the limit means encumbered. Exactly at the limit is fine.
static func is_encumbered(carried_tenths: int, strength_modifier: int) -> bool:
	return carried_tenths > limit_tenths(strength_modifier)
