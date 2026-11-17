class_name EggState
extends RefCounted

## One incubating egg placed in a room (§7 PLAN.md).
##
## An egg occupies one of the room's four monster slots and does nothing during
## a raid. Incubation counts completed raids, not time: [method advance_raid]
## runs at RESULTS->STORE and returns true when the egg is ready to hatch.

var instance_id: int = 0
var def: EggDef = null
var room_id: int = -1
var raids_left: int = 0


func _init(p_def: EggDef, p_room_id: int, p_instance_id: int) -> void:
	instance_id = p_instance_id
	def = p_def
	room_id = p_room_id
	raids_left = p_def.incubation_raids if p_def != null else 0


func display_name() -> String:
	return "Egg" if def == null else def.display_name


func monster_id() -> String:
	return "" if def == null else def.monster_id


func is_ready() -> bool:
	return raids_left <= 0


## Counts one completed raid. Returns true once the egg should hatch.
func advance_raid() -> bool:
	if raids_left > 0:
		raids_left -= 1
	return is_ready()
