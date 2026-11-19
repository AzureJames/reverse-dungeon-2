class_name TrapDef
extends RefCounted

## Immutable trap row (§9 PLAN.md), parsed once by [DataDB].
##
## Two families share one shape: [code]single[/code] traps hit one hero for
## burst damage, [code]room[/code] traps poison every hero in the room for a
## short damage-over-time window. Cheap traps are permanent but cooldown-gated;
## masterworks carry [member uses_per_raid] and are re-armed between raids.

const TARGET_SINGLE: String = "single"
const TARGET_ROOM: String = "room"

const TRIGGER_STEP: String = "step"
const TRIGGER_THRESHOLD: String = "threshold"
const TRIGGER_PRESENCE: String = "presence"

const TIER_CHEAP: String = "cheap"
const TIER_MASTERWORK: String = "masterwork"

var id: String = ""
var display_name: String = ""
var target: String = TARGET_SINGLE
var trigger: String = TRIGGER_STEP
var damage: int = 0
## When positive, the trap deals the larger of [member damage] and this share
## of the target's max HP (Silent Maw = 50%).
var damage_percent: float = 0.0
var dot_per_second: int = 0
var duration_s: float = 0.0
var cooldown_s: float = 1.0
## Zero means a permanent trap (cheap tier). Masterworks consume uses.
var uses_per_raid: int = 0
var undetectable: bool = false
var double_damage: bool = false
var fog: bool = false
var tier: String = TIER_CHEAP
var trait_text: String = ""
## Purchase price from economy.json, filled by [DataDB]. Zero until attached.
## Refunds use this base price rather than any re-arm fees.
var cost: int = 0


static func from_dict(data: Dictionary) -> TrapDef:
	var trap := TrapDef.new()
	trap.id = str(data.get("id", ""))
	trap.display_name = str(data.get("name", ""))
	trap.target = str(data.get("target", TARGET_SINGLE))
	trap.trigger = str(data.get("trigger", TRIGGER_STEP))
	trap.damage = int(data.get("damage", 0))
	trap.damage_percent = float(data.get("damage_percent", 0.0))
	trap.dot_per_second = int(data.get("dot_per_second", 0))
	trap.duration_s = float(data.get("duration", 0.0))
	trap.cooldown_s = float(data.get("cooldown", 1.0))
	trap.uses_per_raid = int(data.get("uses_per_raid", 0))
	trap.undetectable = bool(data.get("undetectable", false))
	trap.double_damage = bool(data.get("double", false))
	trap.fog = bool(data.get("fog", false))
	trap.tier = str(data.get("tier", TIER_CHEAP))
	trap.trait_text = str(data.get("trait", ""))
	return trap


func is_room_target() -> bool:
	return target == TARGET_ROOM


func is_dot() -> bool:
	return is_room_target() and dot_per_second > 0 and duration_s > 0.0


func is_limited() -> bool:
	return uses_per_raid > 0


func duration_ticks() -> int:
	return maxi(0, roundi(duration_s * 30.0))


func cooldown_ticks() -> int:
	return maxi(0, roundi(cooldown_s * 30.0))
