class_name BuildSystem
extends RefCounted

## The only writer of graph/room state during BUILD (§6 CODE_PLAN.md).
##
## Every purchase runs the same pipeline: RoomValidator -> price -> afford ->
## mutate -> emit. Player-facing failures set [member last_error] and return
## false; missing data is a push_error because it is a bug.

const KIND_CORRIDOR: String = "corridor"
const KIND_MONSTER: String = "monster"
const KIND_TRAP: String = "trap"
const KIND_ITEM: String = "item"
const KIND_REARM: String = "rearm"

signal room_unlocked(room_id: int)
signal corridor_bought(room_a: int, room_b: int, unlocked_room: int, cost: int)
signal purchase_made(kind: String, room_id: int, cost: int)
signal monster_placed(room_id: int, def_id: String)
signal trap_placed(room_id: int, trap_id: String)
signal trap_rearmed(room_id: int, trap_id: String)
signal item_equipped(monster_id: int, item_id: String)

var graph: DungeonGraph
var run: DungeonRun
var costs: Dictionary
var monster_defs: Dictionary
var trap_defs: Dictionary
var item_defs: Dictionary
var rearm_costs: Dictionary
var last_error: String = ""

var _next_monster_id: int = 1


func _init(
	p_graph: DungeonGraph,
	p_run: DungeonRun,
	p_costs: Dictionary,
	p_monster_defs: Dictionary = {},
	p_trap_defs: Dictionary = {},
	p_item_defs: Dictionary = {},
	p_rearm_costs: Dictionary = {}
) -> void:
	graph = p_graph
	run = p_run
	costs = p_costs.duplicate(true)
	monster_defs = p_monster_defs.duplicate()
	trap_defs = p_trap_defs.duplicate()
	item_defs = p_item_defs.duplicate()
	rearm_costs = p_rearm_costs.duplicate(true)


## Buys the corridor across the gap between two adjacent rooms (§4.3 PLAN.md).
## At least one endpoint must already be open; a sealed endpoint unlocks on
## purchase. Two open endpoints buy a routing shortcut. One 15g purchase adds
## exactly one link, so the layout is the spend order.
func buy_corridor(room_a: int, room_b: int) -> bool:
	last_error = ""
	var validation_error: String = RoomValidator.corridor_error(graph, room_a, room_b)
	if not validation_error.is_empty():
		last_error = validation_error
		return false
	var cost: int = _cost(KIND_CORRIDOR)
	if cost < 0:
		last_error = "Corridor price is missing from economy data."
		return false
	if not run.can_afford(cost):
		last_error = "Need %dg for a corridor; the hoard has %dg." % [cost, run.gold]
		return false
	if not run.spend(cost):
		last_error = "The hoard cannot cover the %dg corridor." % cost
		return false
	if not graph.add_corridor(room_a, room_b):
		run.earn(cost)
		last_error = "A corridor already links %s and %s." % [
			graph.get_room(room_a).display_name(), graph.get_room(room_b).display_name()
		]
		return false
	var unlocked_room: int = -1
	var first: RoomState = graph.get_room(room_a)
	if not first.unlocked:
		first.unlocked = true
		unlocked_room = room_a
	var second: RoomState = graph.get_room(room_b)
	if not second.unlocked:
		second.unlocked = true
		unlocked_room = room_b
	var ledger_room: int = unlocked_room if unlocked_room >= 0 else room_a
	purchase_made.emit(KIND_CORRIDOR, ledger_room, cost)
	corridor_bought.emit(room_a, room_b, unlocked_room, cost)
	if unlocked_room >= 0:
		room_unlocked.emit(unlocked_room)
	return true


## Places one monster in an unlocked, non-fixed room with a free monster slot.
## The roster row supplies the price and statline (§5 PLAN.md).
func place_monster(room_id: int, def_id: String) -> bool:
	last_error = ""
	var validation_error: String = RoomValidator.content_error(
		graph, room_id, RoomValidator.CONTENT_MONSTER
	)
	if not validation_error.is_empty():
		last_error = validation_error
		return false
	var def: MonsterDef = monster_defs.get(def_id, null) as MonsterDef
	if def == null:
		push_error("BuildSystem: monsters.json has no '%s'." % def_id)
		last_error = "That monster is not in the roster."
		return false
	if def.egg_only:
		last_error = "%s is egg-only and cannot be bought directly." % def.display_name
		return false
	if not run.can_afford(def.cost):
		last_error = "Need %dg for a %s; the hoard has %dg." % [
			def.cost, def.display_name, run.gold
		]
		return false
	if not run.spend(def.cost):
		last_error = "The hoard cannot cover the %dg %s." % [def.cost, def.display_name]
		return false
	var room: RoomState = graph.get_room(room_id)
	var monster := MonsterState.new(def, room_id, _next_monster_id)
	_next_monster_id += 1
	monster.position_px = graph.room_center_px(room_id)
	room.monsters.append(monster)
	purchase_made.emit(KIND_MONSTER, room_id, def.cost)
	monster_placed.emit(room_id, def.id)
	return true


## Places one trap in an unlocked, non-fixed room with no other content. The
## room holds one trap for the rest of the run; detection is per raid (§9).
func place_trap(room_id: int, trap_id: String) -> bool:
	last_error = ""
	var validation_error: String = RoomValidator.content_error(
		graph, room_id, RoomValidator.CONTENT_TRAP
	)
	if not validation_error.is_empty():
		last_error = validation_error
		return false
	var def: TrapDef = trap_defs.get(trap_id, null) as TrapDef
	if def == null:
		push_error("BuildSystem: traps.json has no '%s'." % trap_id)
		last_error = "That trap is not in the stock."
		return false
	var cost: int = _cost("trap_%s" % trap_id)
	if cost < 0:
		last_error = "The %s price is missing from economy data." % def.display_name
		return false
	if not run.can_afford(cost):
		last_error = "Need %dg for the %s; the hoard has %dg." % [
			cost, def.display_name, run.gold
		]
		return false
	if not run.spend(cost):
		last_error = "The hoard cannot cover the %dg %s." % [cost, def.display_name]
		return false
	var room: RoomState = graph.get_room(room_id)
	room.trap = TrapState.new(def, room_id)
	purchase_made.emit(KIND_TRAP, room_id, cost)
	trap_placed.emit(room_id, trap_id)
	return true


## Equips one item on a placed monster. One item per monster; copies may be
## bought repeatedly for different holders (§8).
func buy_item(monster_id: int, item_id: String) -> bool:
	last_error = ""
	var def: ItemDef = item_defs.get(item_id, null) as ItemDef
	if def == null:
		push_error("BuildSystem: items.json has no '%s'." % item_id)
		last_error = "That item is not in the stock."
		return false
	var found: Dictionary = _find_monster(monster_id)
	if found.is_empty():
		last_error = "That monster is no longer on the board."
		return false
	var monster: MonsterState = found["monster"]
	var room: RoomState = found["room"]
	if not monster.item_id.is_empty():
		last_error = "%s already holds an item." % monster.display_name
		return false
	if not run.can_afford(def.price):
		last_error = "Need %dg for the %s; the hoard has %dg." % [
			def.price, def.display_name, run.gold
		]
		return false
	if not run.spend(def.price):
		last_error = "The hoard cannot cover the %dg %s." % [def.price, def.display_name]
		return false
	if not monster.equip_item(def):
		run.earn(def.price)
		last_error = "%s cannot take another item." % monster.display_name
		return false
	purchase_made.emit(KIND_ITEM, room.id, def.price)
	item_equipped.emit(monster.instance_id, def.id)
	return true


## Re-arms a spent masterwork between raids. Cheap traps never need this.
func rearm_trap(room_id: int) -> bool:
	last_error = ""
	var room: RoomState = graph.get_room(room_id) if graph != null else null
	if room == null or room.trap == null:
		last_error = "There is no trap to re-arm there."
		return false
	var trap: TrapState = room.trap
	if not trap.is_limited():
		last_error = "%s is permanent and never needs re-arming." % trap.display_name()
		return false
	if trap.uses_left >= trap.def.uses_per_raid:
		last_error = "%s is already fully armed." % trap.display_name()
		return false
	var cost: int = _rearm_cost(trap.def_id)
	if cost < 0:
		last_error = "The %s re-arm price is missing." % trap.display_name()
		return false
	if not run.can_afford(cost):
		last_error = "Need %dg to re-arm the %s; the hoard has %dg." % [
			cost, trap.display_name(), run.gold
		]
		return false
	if not run.spend(cost):
		last_error = "The hoard cannot cover the %dg re-arm." % cost
		return false
	trap.rearm()
	purchase_made.emit(KIND_REARM, room_id, cost)
	trap_rearmed.emit(room_id, trap.def_id)
	return true


## Applies between-raid growth traits before downed monsters are restored. A
## living slime that was alone in its room creates one free second slime; the
## room cap and a downed parent both block the split. Returns the split rooms.
func split_slimes() -> Array[int]:
	var split_rooms: Array[int] = []
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null or room.has_trap():
			continue
		if room.monsters.size() != 1:
			continue
		var parent: MonsterState = room.monsters[0]
		if parent == null or not parent.is_alive() or not parent.splits_when_alone:
			continue
		if room.monsters.size() >= RoomValidator.MONSTER_CAP:
			continue
		var def: MonsterDef = monster_defs.get(parent.def_id, null) as MonsterDef
		if def == null:
			push_error("BuildSystem: cannot split unknown monster '%s'." % parent.def_id)
			continue
		var child := MonsterState.new(def, room.id, _next_monster_id)
		_next_monster_id += 1
		child.position_px = graph.room_center_px(room.id)
		room.monsters.append(child)
		split_rooms.append(room.id)
	return split_rooms


## Sends every roamer back to its lair before the next BUILD re-validates the
## board. A bat may end a raid in any unlocked room; its home slot is the only
## legal resting place once BUILD resumes (§5 PLAN.md).
func return_roamers() -> void:
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters.duplicate():
			if monster == null or not monster.roams_between_rooms:
				continue
			var home: RoomState = graph.get_room(monster.home_room_id)
			if home == null:
				monster.home_room_id = room.id
				home = room
			if home.id != room.id:
				room.monsters.erase(monster)
				home.monsters.append(monster)
			monster.room_id = home.id
			monster.position_px = graph.room_center_px(home.id)
			monster.roam_target_room = -1
			monster.roam_last_room = -1
			monster.roam_pause_ticks = 0


func _cost(cost_id: String) -> int:
	if not costs.has(cost_id):
		push_error("BuildSystem: economy data has no '%s' cost." % cost_id)
		return -1
	return int(costs[cost_id])


func _rearm_cost(trap_id: String) -> int:
	if not rearm_costs.has(trap_id):
		push_error("BuildSystem: economy.trap_rearm has no '%s' cost." % trap_id)
		return -1
	return int(rearm_costs[trap_id])


## Finds a placed monster by instance id. Returns {monster, room} or {}.
func _find_monster(monster_id: int) -> Dictionary:
	if graph == null:
		return {}
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster != null and monster.instance_id == monster_id:
				return {"monster": monster, "room": room}
	return {}
