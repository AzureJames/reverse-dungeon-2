class_name EggState
extends RefCounted

## One incubating egg placed in a room (§7 PLAN.md).
##
## An egg occupies one of the room's four monster slots. It is a fragile
## defender: heroes can target and destroy it during a raid, and a destroyed egg
## is removed for good — no refund, no hatch. [method advance_raid] counts
## completed raids at RESULTS -> next BUILD and returns true when it hatches.

var instance_id: int = 0
var def: EggDef = null
var room_id: int = -1
var raids_left: int = 0
var max_hp: int = 5
var hp: int = 5


func _init(p_def: EggDef, p_room_id: int, p_instance_id: int) -> void:
	instance_id = p_instance_id
	def = p_def
	room_id = p_room_id
	raids_left = p_def.incubation_raids if p_def != null else 0
	max_hp = maxi(5, p_def.hatch_hp) if p_def != null else 5
	hp = max_hp


func display_name() -> String:
	return "Egg" if def == null else def.display_name


func monster_id() -> String:
	return "" if def == null else def.monster_id


func is_ready() -> bool:
	return raids_left <= 0


func is_alive() -> bool:
	return hp > 0


## Applies one hit. Returns true when this hit destroys the egg.
func take_damage(amount: int) -> bool:
	if not is_alive() or amount <= 0:
		return false
	hp = maxi(0, hp - amount)
	return not is_alive()


## Counts one completed raid. Returns true once the egg should hatch.
func advance_raid() -> bool:
	if raids_left > 0:
		raids_left -= 1
	return is_ready()
