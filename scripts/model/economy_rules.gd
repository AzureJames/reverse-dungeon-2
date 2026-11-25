class_name EconomyRules
extends RefCounted

## Pure BUILD economy arithmetic (§6.1 PLAN.md).
##
## `BuildSystem` owns gold movement; these helpers only describe sell values so
## monsters, traps, and corridors cannot drift apart on rounding or the 1g floor.

## 50% of a base price, rounded down, with a 1g floor. Re-arm fees and equipped
## items are not part of the base price and are never refunded.
static func sell_refund(base_cost: int) -> int:
	return maxi(1, int(float(base_cost) * 0.5))
