class_name RoomState
extends RefCounted

## One of the twelve fixed board rooms (§4.2 PLAN.md).
##
## Room slots already exist on the board; [member unlocked] means a corridor
## reaches this one. The starting L (top row + right column) is pre-connected;
## the Entrance is always open, and the Hoard is open as part of that L.
##
## Contents are exactly one of: up to four monster slots, or one trap. An
## incubating egg uses one monster slot, so rooms can mix guards and eggs up to
## the same four-slot cap. The Entrance and Hoard are fixed rooms and hold no
## placeable content (§4.2).

enum Kind { NORMAL, ENTRANCE, HOARD }

var id: int
var cell: Vector2i
var rect: Rect2i
var kind: int
var unlocked: bool = false

## Monster instances in placement order (max 4 total slots).
var monsters: Array[MonsterState] = []

## Incubating eggs in placement order. Each egg uses one of the same four
## monster slots as [member monsters].
var eggs: Array[EggState] = []

## Trap instance when this is a trap room. Null means no trap.
var trap: TrapState = null


func _init(p_id: int, p_cell: Vector2i, p_rect: Rect2i, p_kind: int = Kind.NORMAL) -> void:
	id = p_id
	cell = p_cell
	rect = p_rect
	kind = p_kind


func is_fixed() -> bool:
	return kind != Kind.NORMAL


func display_name() -> String:
	match kind:
		Kind.ENTRANCE:
			return "Entrance"
		Kind.HOARD:
			return "Hoard"
		_:
			return "Room %d" % (id + 1)


## Living monsters that are actually in this room. A roamer in flight still
## sits in its source room's array but cannot be targeted until it lands.
func living_monsters() -> Array[MonsterState]:
	var living: Array[MonsterState] = []
	for monster in monsters:
		if monster != null and monster.is_alive() and not monster.is_roaming():
			living.append(monster)
	return living


func has_living_monsters() -> bool:
	return not living_monsters().is_empty()


## Living eggs in this room. Unlike guards they never move; a destroyed egg is
## erased from [member eggs] by RaidSim, so this list is also the survivor list.
func living_eggs() -> Array[EggState]:
	var living: Array[EggState] = []
	for egg in eggs:
		if egg != null and egg.is_alive():
			living.append(egg)
	return living


func has_living_eggs() -> bool:
	return not living_eggs().is_empty()


## Guards and eggs both stop a hero and can be attacked, but only guards charge
## the rhythm ultimate and influence A* priority (§7, §10 PLAN.md).
func has_living_defenders() -> bool:
	return has_living_monsters() or has_living_eggs()


## True when a living monster in this room lures heroes: innate (Mimic) or via
## the hero-bait item (§8, §10). Route scoring reads this at raid start; the view
## additionally hides the shimmer while a roaming holder is in flight.
func has_baited_monster() -> bool:
	for monster in living_monsters():
		if monster.is_baited():
			return true
	return false


## Innate Mimic-style lure. Stronger than a normal bait item so mimic rooms read
## as a real detour target.
func has_innate_lure_monster() -> bool:
	for monster in living_monsters():
		if monster.draws_heroes and monster.lure_active:
			return true
	return false


func has_trap() -> bool:
	return trap != null


## Monster slots in use. Guards and incubating eggs share the room's four slots.
func content_slot_count() -> int:
	return monsters.size() + eggs.size()


func is_content_empty() -> bool:
	return monsters.is_empty() and eggs.is_empty() and not has_trap()


## Highest ATK living monster (ties: highest cost, then lowest instance id).
## This is the room's rhythm-ultimate carrier (§10 PLAN.md).
func ultimate_monster() -> MonsterState:
	var best: MonsterState = null
	for monster in monsters:
		if monster == null or not monster.is_alive() or monster.is_roaming():
			continue
		if best == null:
			best = monster
		elif monster.attack > best.attack:
			best = monster
		elif monster.attack == best.attack and monster.cost > best.cost:
			best = monster
		elif (
			monster.attack == best.attack
			and monster.cost == best.cost
			and monster.instance_id < best.instance_id
		):
			best = monster
	return best


## Player-facing content summary for the build overlay. Repeated monsters (and
## eggs) collapse to a count ("Slime ×3") so a full four-slot room still fits.
func content_label() -> String:
	if has_trap():
		return trap.display_name()
	var names: Array[String] = []
	for monster in monsters:
		if monster != null:
			names.append(monster.display_name)
	for egg in eggs:
		if egg != null:
			names.append(egg.display_name())
	if names.is_empty():
		return ""
	var order: Array[String] = []
	var counts: Dictionary = {}
	for content_name in names:
		if not counts.has(content_name):
			order.append(content_name)
			counts[content_name] = 0
		counts[content_name] = int(counts[content_name]) + 1
	var parts := PackedStringArray()
	for content_name in order:
		var count: int = int(counts[content_name])
		parts.append(content_name if count == 1 else "%s ×%d" % [content_name, count])
	return " + ".join(parts)


## Restores every monster in this room to full HP at the next build phase (§5).
func restore_monsters() -> void:
	for monster in monsters:
		if monster != null:
			monster.restore()
