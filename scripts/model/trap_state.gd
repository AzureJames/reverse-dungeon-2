class_name TrapState
extends RefCounted

## One placed trap and its per-raid runtime (§9 PLAN.md).
##
## The def is immutable data. Every trap is permanent and cooldown-gated;
## detection clears when a raid ends, and cooldown/vent state resets at the
## next raid start.

var def: TrapDef = null
var def_id: String = ""
var room_id: int = -1

## Shared party knowledge: one successful detect reveals it for everyone.
var revealed: bool = false
var cooldown_ticks: int = 0

## Ticks left on a whole-room vent; zero when inactive.
var active_ticks: int = 0

## Number of times this trap fired across the run (tests/UI).
var trigger_count: int = 0

## Optional combat-module field (§16.2). False is the base-game default; only
## an enabled module may attach a pierce keyword to a trap.
var pierce: bool = false


func _init(p_def: TrapDef, p_room_id: int) -> void:
	def = p_def
	room_id = p_room_id
	if def == null:
		push_error("TrapState: missing TrapDef.")
		return
	def_id = def.id


func display_name() -> String:
	return def_id.capitalize() if def == null else def.display_name


## BUILD sell value: 50% of the trap's purchase price, rounded down, 1g floor.
func sell_refund() -> int:
	if def == null or def.cost <= 0:
		return 0
	return EconomyRules.sell_refund(def.cost)


## Resets raid-only state; every trap is always armed between raids.
func begin_raid() -> void:
	revealed = false
	cooldown_ticks = 0
	active_ticks = 0


## Clears shared party knowledge at raid end, so RESULTS/BUILD draw the trap
## armed again and no reveal carries into the next raid.
func end_raid() -> void:
	revealed = false
