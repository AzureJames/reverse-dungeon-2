class_name RoomState
extends RefCounted

## One of the twelve fixed board rooms (§4.2 PLAN.md).
##
## Room slots already exist on the board; [member unlocked] means a corridor
## reaches this one. The starting L (top row + right column) is pre-connected;
## the Entrance is always open, and the Hoard is open as part of that L.
##
## Contents are exactly one of: up to four monsters, or one trap. The Entrance
## and Hoard are fixed rooms and hold no placeable content (§4.2).

enum Kind { NORMAL, ENTRANCE, HOARD }

var id: int
var cell: Vector2i
var rect: Rect2i
var kind: int
var unlocked: bool = false

## Monster instances in placement order (max 4; an egg also uses a slot later).
var monsters: Array[MonsterState] = []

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


## True when a living, settled monster in this room holds hero bait (§8).
func has_baited_monster() -> bool:
	for monster in living_monsters():
		if monster.is_baited():
			return true
	return false


func has_trap() -> bool:
	return trap != null


func is_content_empty() -> bool:
	return monsters.is_empty() and not has_trap()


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


## Player-facing content summary for the build overlay. Repeated monsters
## collapse to a count ("Slime ×3") so a full four-body room still fits.
func content_label() -> String:
	if has_trap():
		return trap.display_name()
	if monsters.is_empty():
		return ""
	var order: Array[String] = []
	var counts: Dictionary = {}
	for monster in monsters:
		if monster == null:
			continue
		var monster_name: String = monster.display_name
		if not counts.has(monster_name):
			order.append(monster_name)
			counts[monster_name] = 0
		counts[monster_name] = int(counts[monster_name]) + 1
	var parts := PackedStringArray()
	for monster_name in order:
		var count: int = int(counts[monster_name])
		parts.append(monster_name if count == 1 else "%s ×%d" % [monster_name, count])
	return " + ".join(parts)


## Restores every downed monster in this room (next build phase, §5).
func restore_monsters() -> void:
	for monster in monsters:
		if monster != null:
			monster.restore()
