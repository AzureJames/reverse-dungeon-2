class_name TrapState
extends RefCounted

## One placed trap and its per-raid runtime (§9 PLAN.md).
##
## The def is immutable data; [member uses_left] persists between raids for
## masterworks so the store can sell a re-arm. Detection, cooldown, and the
## active vent window reset when a raid starts.

var def: TrapDef = null
var def_id: String = ""
var room_id: int = -1

## Masterwork uses left this run; zero is inert. Cheap traps stay unlimited.
var uses_left: int = 0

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
	uses_left = def.uses_per_raid


func display_name() -> String:
	return def_id.capitalize() if def == null else def.display_name


func is_limited() -> bool:
	return def != null and def.is_limited()


func is_exhausted() -> bool:
	return is_limited() and uses_left <= 0


func is_armed() -> bool:
	return def != null and not is_exhausted() and cooldown_ticks <= 0


## BUILD sell value: 50% of the trap's purchase price, rounded down, 1g floor.
## Re-arm fees and spent masterwork uses are not refunded.
func sell_refund() -> int:
	if def == null or def.cost <= 0:
		return 0
	return maxi(1, int(float(def.cost) * 0.5))


func consume_use() -> void:
	if is_limited() and uses_left > 0:
		uses_left -= 1


func rearm() -> void:
	if def != null:
		uses_left = def.uses_per_raid


## Resets raid-only state; masterwork uses persist until the store re-arms.
func begin_raid() -> void:
	revealed = false
	cooldown_ticks = 0
	active_ticks = 0
