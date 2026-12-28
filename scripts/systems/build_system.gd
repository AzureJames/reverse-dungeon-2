class_name BuildSystem
extends RefCounted

## The only writer of graph/room state during BUILD (§6 CODE_PLAN.md).
##
## Every purchase runs the same pipeline: RoomValidator -> price -> afford ->
## mutate -> emit. Player-facing failures set [member last_error] and return
## false; missing data is a push_error because it is a bug.

const KIND_CORRIDOR: String = "corridor"
const KIND_LOCK: String = "lock"
const KIND_MONSTER: String = "monster"
const KIND_TRAP: String = "trap"
const KIND_ITEM: String = "item"
const KIND_EGG: String = "egg"

signal room_unlocked(room_id: int)
signal corridor_bought(room_a: int, room_b: int, unlocked_room: int, cost: int)
signal corridor_sold(room_a: int, room_b: int, refund: int)
signal lock_placed(room_a: int, room_b: int, key_room_id: int, cost: int)
signal purchase_made(kind: String, room_id: int, cost: int)
signal purchase_refunded(kind: String, room_id: int, amount: int)
signal monster_placed(room_id: int, def_id: String)
signal monster_sold(monster_id: int, room_id: int, refund: int)
signal monster_moved(monster_id: int, from_room_id: int, to_room_id: int)
signal trap_sold(room_id: int, refund: int)
signal reserve_placed(monster_id: int, room_id: int)

var graph: DungeonGraph
var run: DungeonRun
var costs: Dictionary
var monster_defs: Dictionary
var trap_defs: Dictionary
var item_defs: Dictionary
var egg_defs: Dictionary
## Optional session-wide Souls unlocks. A missing vault still fails closed for
## gated rows, matching the HUD, so no stock can bypass its Souls unlock.
var soul_vault: SoulVault = null
var last_error: String = ""

## Hatched monsters wait here until the player clicks a room to deploy them.
var reserve: Array[MonsterState] = []

## Lock+key gold is reserved on first press so corridor buys can't strand it.
var reserved_lock_cost: int = 0

var _next_monster_id: int = 1
var _next_egg_id: int = 1


func _init(
	p_graph: DungeonGraph,
	p_run: DungeonRun,
	p_costs: Dictionary,
	p_monster_defs: Dictionary = {},
	p_trap_defs: Dictionary = {},
	p_item_defs: Dictionary = {},
	p_egg_defs: Dictionary = {},
	p_soul_vault: SoulVault = null
) -> void:
	graph = p_graph
	run = p_run
	costs = p_costs.duplicate(true)
	monster_defs = p_monster_defs.duplicate()
	trap_defs = p_trap_defs.duplicate()
	item_defs = p_item_defs.duplicate()
	egg_defs = p_egg_defs.duplicate()
	soul_vault = p_soul_vault


## True when a store row has a Souls option. Used only when no vault was injected:
## the row stays locked instead of silently bypassing gating.
func _has_soul_gate(kind: String, ref_id: String) -> bool:
	# Look the autoload up at runtime: BuildSystem is preloaded by headless tests
	# before autoload singletons are available as compile-time identifiers.
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	var db: Node = tree.root.get_node_or_null("DataDB")
	if db == null:
		return false
	var defs: Dictionary = db.call("get_soul_unlocks")
	for unlock_id in defs:
		var unlock: SoulUnlockDef = defs[unlock_id] as SoulUnlockDef
		if unlock != null and unlock.kind == kind and unlock.ref_id == ref_id:
			return true
	return false


func _is_content_locked(kind: String, ref_id: String) -> bool:
	if soul_vault == null:
		return _has_soul_gate(kind, ref_id)
	return not soul_vault.is_content_unlocked(kind, ref_id)


## Read-only legality checks for every BUILD mutator below. An empty string
## means the matching action is legal right now. Preview callers pass
## report_data_errors=false; mutators pass true so the legacy push_error calls
## for missing data still fire.


func can_buy_corridor(room_a: int, room_b: int, report_data_errors: bool = false) -> String:
	var validation_error: String = RoomValidator.corridor_error(graph, room_a, room_b)
	if not validation_error.is_empty():
		return validation_error
	var cost: int = _cost(KIND_CORRIDOR, report_data_errors)
	if cost < 0:
		return "Corridor price is missing from economy data."
	if run == null:
		return "The hoard is not ready."
	if not run.can_afford(cost):
		return "Need %dg for a corridor; the hoard has %dg." % [cost, run.gold]
	return ""


func can_sell_corridor(room_a: int, room_b: int) -> String:
	var validation_error: String = RoomValidator.corridor_sale_error(graph, room_a, room_b)
	if not validation_error.is_empty():
		return validation_error
	if _corridor_sell_refund(false) <= 0:
		return "The corridor has no sell value."
	return ""


func reserve_lock_gold() -> String:
	if reserved_lock_cost > 0:
		return ""
	if graph == null:
		return "The board is not ready."
	if graph.has_lock():
		return "The dungeon already has its one lock."
	var cost: int = _cost("lock_and_key", true)
	if cost < 0:
		return "Lock + key price is missing from economy data."
	if run == null:
		return "The hoard is not ready."
	if not run.can_afford(cost):
		return "Need %dg for the lock + key; the hoard has %dg." % [cost, run.gold]
	if not run.spend(cost):
		return "The hoard cannot cover the %dg lock + key." % cost
	reserved_lock_cost = cost
	last_error = ""
	return ""


func refund_lock_gold() -> int:
	if reserved_lock_cost <= 0 or run == null:
		var stale: int = reserved_lock_cost
		reserved_lock_cost = 0
		return stale
	var amount: int = reserved_lock_cost
	reserved_lock_cost = 0
	run.earn(amount)
	return amount


func has_reserved_lock_gold() -> bool:
	return reserved_lock_cost > 0


func can_buy_lock(
	room_a: int,
	room_b: int,
	key_room_id: int = -1,
	report_data_errors: bool = false
) -> String:
	var validation_error: String = RoomValidator.lock_error(graph, room_a, room_b)
	if not validation_error.is_empty():
		return validation_error
	if key_room_id >= 0:
		var key_error: String = RoomValidator.key_room_error(
			graph, room_a, room_b, key_room_id
		)
		if not key_error.is_empty():
			return key_error
	elif RoomValidator.key_room_for_lock(graph, room_a, room_b) < 0:
		return RoomValidator.MESSAGE_NO_KEY_ROOM
	var cost: int = _cost("lock_and_key", report_data_errors)
	if cost < 0:
		return "Lock + key price is missing from economy data."
	if run == null:
		return "The hoard is not ready."
	if reserved_lock_cost < cost and not run.can_afford(cost):
		return "Need %dg for the lock + key; the hoard has %dg." % [cost, run.gold]
	return ""


func can_place_monster(room_id: int, def_id: String, report_data_errors: bool = false) -> String:
	var validation_error: String = RoomValidator.content_error(
		graph, room_id, RoomValidator.CONTENT_MONSTER
	)
	if not validation_error.is_empty():
		return validation_error
	var def: MonsterDef = monster_defs.get(def_id, null) as MonsterDef
	if def == null:
		if report_data_errors:
			push_error("BuildSystem: monsters.json has no '%s'." % def_id)
		return "That monster is not in the roster."
	if def.egg_only:
		return "%s is egg-only and cannot be bought directly." % def.display_name
	if _is_content_locked(KIND_MONSTER, def_id):
		return "%s is locked — unlock it with Souls." % def.display_name
	if run == null:
		return "The hoard is not ready."
	if not run.can_afford(def.cost):
		return "Need %dg for a %s; the hoard has %dg." % [
			def.cost, def.display_name, run.gold
		]
	return ""


func can_sell_monster(monster_id: int) -> String:
	var found: Dictionary = _find_monster(monster_id)
	if found.is_empty():
		return "That monster is no longer on the board."
	var monster: MonsterState = found["monster"]
	if monster.sell_refund() <= 0:
		return "%s has no sell value." % monster.display_name
	return ""


func can_place_egg(room_id: int, egg_id: String, report_data_errors: bool = false) -> String:
	var validation_error: String = RoomValidator.content_error(
		graph, room_id, RoomValidator.CONTENT_EGG
	)
	if not validation_error.is_empty():
		return validation_error
	var def: EggDef = egg_defs.get(egg_id, null) as EggDef
	if def == null:
		if report_data_errors:
			push_error("BuildSystem: eggs.json has no '%s'." % egg_id)
		return "That egg is not in the pool."
	if run == null:
		return "The hoard is not ready."
	if not run.can_afford(def.price):
		return "Need %dg for a %s; the hoard has %dg." % [
			def.price, def.display_name, run.gold
		]
	return ""


func can_place_reserve(monster_id: int, room_id: int) -> String:
	if _reserve_index(monster_id) < 0:
		return "That monster is no longer in the reserve."
	return RoomValidator.content_error(graph, room_id, RoomValidator.CONTENT_MONSTER)


func can_place_trap(room_id: int, trap_id: String, report_data_errors: bool = false) -> String:
	var validation_error: String = RoomValidator.content_error(
		graph, room_id, RoomValidator.CONTENT_TRAP
	)
	if not validation_error.is_empty():
		return validation_error
	var def: TrapDef = trap_defs.get(trap_id, null) as TrapDef
	if def == null:
		if report_data_errors:
			push_error("BuildSystem: traps.json has no '%s'." % trap_id)
		return "That trap is not in the stock."
	var stealth_error: String = RoomValidator.stealth_trap_error(graph, def)
	if not stealth_error.is_empty():
		return stealth_error
	if _is_content_locked(KIND_TRAP, trap_id):
		return "%s is locked — unlock it with Souls." % def.display_name
	var cost: int = _cost("trap_%s" % trap_id, report_data_errors)
	if cost < 0:
		return "The %s price is missing from economy data." % def.display_name
	if run == null:
		return "The hoard is not ready."
	if not run.can_afford(cost):
		return "Need %dg for the %s; the hoard has %dg." % [
			cost, def.display_name, run.gold
		]
	return ""


func can_buy_item(monster_id: int, item_id: String, report_data_errors: bool = false) -> String:
	var def: ItemDef = item_defs.get(item_id, null) as ItemDef
	if def == null:
		if report_data_errors:
			push_error("BuildSystem: items.json has no '%s'." % item_id)
		return "That item is not in the stock."
	if _is_content_locked(KIND_ITEM, item_id):
		return "%s is locked — unlock it with Souls." % def.display_name
	var found: Dictionary = _find_monster(monster_id)
	if found.is_empty():
		return "That monster is no longer on the board."
	var monster: MonsterState = found["monster"]
	var room: RoomState = found["room"]
	var link_error: String = RoomValidator.connection_error(graph, room.id)
	if not link_error.is_empty():
		return link_error
	if not monster.item_id.is_empty():
		return "%s already holds an item." % monster.display_name
	if run == null:
		return "The hoard is not ready."
	if not run.can_afford(def.price):
		return "Need %dg for the %s; the hoard has %dg." % [
			def.price, def.display_name, run.gold
		]
	return ""


func can_sell_trap(room_id: int) -> String:
	var room: RoomState = null if graph == null else graph.get_room(room_id)
	if room == null or room.trap == null:
		return "That room has no trap to sell."
	if room.trap.sell_refund() <= 0:
		return "%s has no sell value." % room.trap.display_name()
	return ""


## Buys the corridor across the gap between two adjacent rooms (§4.3 PLAN.md).
## At least one endpoint must already be open; a sealed endpoint unlocks on
## purchase. Two open endpoints buy a routing shortcut. One 15g purchase adds
## exactly one link, so the layout is the spend order.
func buy_corridor(room_a: int, room_b: int) -> bool:
	last_error = can_buy_corridor(room_a, room_b, true)
	if not last_error.is_empty():
		return false
	var cost: int = _cost(KIND_CORRIDOR)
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


## BUILD sell value for the 15g corridor: 50%, rounded down, 1g floor.
func corridor_sell_refund() -> int:
	return _corridor_sell_refund(true)


func _corridor_sell_refund(report_data_errors: bool) -> int:
	var cost: int = _cost(KIND_CORRIDOR, report_data_errors)
	if cost <= 0:
		return 0
	return EconomyRules.sell_refund(cost)


## Sells a built corridor during BUILD and refunds half its price. The sale is
## refused while the link carries the locked door (sell the lock first), for the
## only remaining path to the Hoard, and for the only remaining entrance-side
## path to the Key Room. Rooms stay open.
func sell_corridor(room_a: int, room_b: int) -> bool:
	last_error = can_sell_corridor(room_a, room_b)
	if not last_error.is_empty():
		if last_error == "The corridor has no sell value.":
			corridor_sell_refund()  # keep the legacy missing-price push_error
		return false
	var refund: int = corridor_sell_refund()
	if not graph.remove_corridor(room_a, room_b):
		last_error = "No corridor links those rooms."
		return false
	run.earn(refund)
	purchase_refunded.emit(KIND_CORRIDOR, room_a, refund)
	corridor_sold.emit(room_a, room_b, refund)
	return true


## Full BUILD refund for the lock + key pair. Selling the lock relocates it:
## the corridor stays built, the key marker clears, and the player re-arms the
## LOCK + KEY card for a fresh placement.
func lock_sell_refund(report_data_errors: bool = false) -> int:
	var cost: int = _cost("lock_and_key", report_data_errors)
	if cost <= 0:
		return 0
	return cost


func can_sell_lock(report_data_errors: bool = false) -> String:
	if graph == null:
		return "The board is not ready."
	if not graph.has_lock():
		return "There is no locked door to sell."
	if run == null:
		return "The hoard is not ready."
	if lock_sell_refund(report_data_errors) <= 0:
		return "The lock has no sell value."
	return ""


## Sells the one lock + key pair at 100% of its price while leaving its corridor
## and every room untouched. Emits the same refund fact as other BUILD sales.
func sell_lock() -> bool:
	last_error = can_sell_lock()
	if not last_error.is_empty():
		if last_error == "The lock has no sell value.":
			lock_sell_refund(true)  # keep the legacy missing-price push_error
		return false
	var lock_edge: Vector2i = graph.lock_edge
	var refund: int = lock_sell_refund()
	graph.clear_lock()
	run.earn(refund)
	purchase_refunded.emit(KIND_LOCK, lock_edge.x, refund)
	return true


## Buys the run's one lock + Key Room pair (§4.1). The lock must sit on an
## existing corridor and the player-chosen Key Room must stay reachable from the
## Entrance without crossing it. Headless tools may omit [param key_room_id] to
## fall back to the validator's nearest legal room; the scene always passes the
## room the player clicked.
func buy_lock(room_a: int, room_b: int, key_room_id: int = -1) -> bool:
	last_error = can_buy_lock(room_a, room_b, key_room_id, true)
	if not last_error.is_empty():
		return false
	var chosen_key_room: int = key_room_id
	if chosen_key_room < 0:
		chosen_key_room = RoomValidator.key_room_for_lock(graph, room_a, room_b)
	var cost: int = _cost("lock_and_key")
	var used_reservation: bool = reserved_lock_cost >= cost and cost > 0
	if not used_reservation:
		if not run.spend(cost):
			last_error = "The hoard cannot cover the %dg lock + key." % cost
			return false
	if not graph.set_lock(room_a, room_b, chosen_key_room):
		if used_reservation:
			reserved_lock_cost = 0
			if run != null:
				run.earn(cost)
		else:
			run.earn(cost)
		last_error = "The lock could not be placed there."
		return false
	if used_reservation:
		reserved_lock_cost = 0
	purchase_made.emit(KIND_LOCK, room_a, cost)
	lock_placed.emit(room_a, room_b, chosen_key_room, cost)
	return true


## Places one monster in a connected, unlocked, non-fixed room with a free slot.
## The roster row supplies the price and statline (§5 PLAN.md).
func place_monster(room_id: int, def_id: String) -> bool:
	last_error = can_place_monster(room_id, def_id, true)
	if not last_error.is_empty():
		return false
	var def: MonsterDef = monster_defs.get(def_id, null) as MonsterDef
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


## Half the monster's roster price, plus half of its equipped item's base price
## when one is attached. Both halves use EconomyRules' 1g floor.
func monster_sell_refund(monster_id: int) -> int:
	var found: Dictionary = _find_monster(monster_id)
	if found.is_empty():
		return 0
	var monster: MonsterState = found["monster"]
	return monster.sell_refund() + item_refund(monster_id)


## Sells one placed monster during BUILD and refunds half its roster price plus
## half of any equipped item's base price. Eggs cannot be sold. The run's
## `monsters_spawned` harness total is not rewound by a refund.
func sell_monster(monster_id: int) -> bool:
	last_error = can_sell_monster(monster_id)
	if not last_error.is_empty():
		return false
	var found: Dictionary = _find_monster(monster_id)
	var monster: MonsterState = found["monster"]
	var room: RoomState = found["room"]
	var refund: int = monster_sell_refund(monster_id)
	room.monsters.erase(monster)
	run.earn(refund)
	purchase_refunded.emit(KIND_MONSTER, room.id, refund)
	monster_sold.emit(monster_id, room.id, refund)
	return true


## Empty string when [param monster_id] can be moved into [param room_id]
## during BUILD for free. The target room follows the same unlocked, connected,
## non-fixed, no-trap, free-slot rules as placement; the source room cannot be
## the target.
func can_move_monster(monster_id: int, room_id: int) -> String:
	var found: Dictionary = _find_monster(monster_id)
	if found.is_empty():
		return "That monster is no longer on the board."
	var monster: MonsterState = found["monster"]
	var room: RoomState = null if graph == null else graph.get_room(room_id)
	if room == null:
		return "There is no room there."
	var source: RoomState = found["room"]
	if source.id == room_id:
		return "%s is already in %s." % [monster.display_name, room.display_name()]
	return RoomValidator.content_error(graph, room_id, RoomValidator.CONTENT_MONSTER)


## True when the monster has at least one legal destination on the board.
func can_move_monster_to_anywhere(monster_id: int) -> bool:
	if graph == null:
		return false
	for room_id in graph.room_ids():
		if can_move_monster(monster_id, room_id).is_empty():
			return true
	return false


## Moves a placed monster to another legal room for free during BUILD. The
## monster keeps its instance id, item, and statline; only its room/home and
## transient roam position are retargeted.
func move_monster(monster_id: int, room_id: int) -> bool:
	last_error = can_move_monster(monster_id, room_id)
	if not last_error.is_empty():
		return false
	var found: Dictionary = _find_monster(monster_id)
	var monster: MonsterState = found["monster"]
	var source: RoomState = found["room"]
	var target: RoomState = graph.get_room(room_id)
	source.monsters.erase(monster)
	monster.room_id = target.id
	monster.home_room_id = target.id
	monster.position_px = graph.room_center_px(target.id)
	monster.attack_cooldown_ticks = 0
	monster.roam_target_room = -1
	monster.roam_last_room = -1
	monster.roam_pause_ticks = 0
	target.monsters.append(monster)
	monster_moved.emit(monster_id, source.id, target.id)
	return true


## Unequips a monster's item during BUILD and refunds 50% of its base price.
func can_unequip_item(monster_id: int) -> String:
	var found: Dictionary = _find_monster(monster_id)
	if found.is_empty():
		return "That monster is not placed in the dungeon."
	var monster: MonsterState = found["monster"]
	if monster.item_id.is_empty():
		return "%s has no item to unequip." % monster.display_name
	var item_def: ItemDef = item_defs.get(monster.item_id, null) as ItemDef
	if item_def == null:
		return "That item's data is missing."
	var monster_def: MonsterDef = monster_defs.get(monster.def_id, null) as MonsterDef
	if monster_def == null:
		return "That monster's data is missing."
	return ""


func item_refund(monster_id: int) -> int:
	var found: Dictionary = _find_monster(monster_id)
	if found.is_empty():
		return 0
	var monster: MonsterState = found["monster"]
	var item_def: ItemDef = item_defs.get(monster.item_id, null) as ItemDef
	if item_def == null:
		return 0
	return EconomyRules.sell_refund(item_def.price)


func unequip_item(monster_id: int) -> bool:
	last_error = can_unequip_item(monster_id)
	if not last_error.is_empty():
		return false
	var found: Dictionary = _find_monster(monster_id)
	var monster: MonsterState = found["monster"]
	var room: RoomState = found["room"]
	var item_def: ItemDef = item_defs.get(monster.item_id, null) as ItemDef
	var monster_def: MonsterDef = monster_defs.get(monster.def_id, null) as MonsterDef
	var refund: int = EconomyRules.sell_refund(item_def.price)
	if not monster.unequip_item(item_def, monster_def):
		last_error = "%s could not unequip %s." % [monster.display_name, item_def.display_name]
		return false
	run.earn(refund)
	purchase_refunded.emit(KIND_ITEM, room.id, refund)
	return true


## Buys an incubating egg into one of the room's monster slots (§7). The egg is a
## fragile incubating defender: heroes can destroy it during a raid, and a destroyed egg is
## erased from the room with no refund. Surviving eggs hatch at RESULTS->BUILD.
func place_egg(room_id: int, egg_id: String) -> bool:
	last_error = can_place_egg(room_id, egg_id, true)
	if not last_error.is_empty():
		return false
	var def: EggDef = egg_defs.get(egg_id, null) as EggDef
	if not run.spend(def.price):
		last_error = "The hoard cannot cover the %dg %s." % [def.price, def.display_name]
		return false
	var room: RoomState = graph.get_room(room_id)
	var egg := EggState.new(def, room_id, _next_egg_id)
	_next_egg_id += 1
	room.eggs.append(egg)
	purchase_made.emit(KIND_EGG, room_id, def.price)
	return true


## Deploys one reserve monster for free. The monster was already paid for by the
## egg; only room connectivity, the slot cap, and trap XOR can refuse it.
func place_reserve(monster_id: int, room_id: int) -> bool:
	last_error = can_place_reserve(monster_id, room_id)
	if not last_error.is_empty():
		return false
	var index: int = _reserve_index(monster_id)
	var monster: MonsterState = reserve[index]
	var room: RoomState = graph.get_room(room_id)
	reserve.remove_at(index)
	monster.room_id = room.id
	monster.home_room_id = room.id
	monster.position_px = graph.room_center_px(room.id)
	monster.roam_target_room = -1
	monster.roam_last_room = -1
	monster.roam_pause_ticks = 0
	room.monsters.append(monster)
	reserve_placed.emit(monster.instance_id, room.id)
	return true


## Hatches every egg whose incubation completed this raid. Returns one entry per
## hatch with the monster display name and room so callers can record or present
## it without re-scanning the board.
func advance_eggs() -> Array[Dictionary]:
	var hatched: Array[Dictionary] = []
	if graph == null:
		return hatched
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for egg in room.eggs.duplicate():
			if egg == null or not egg.advance_raid():
				continue
			room.eggs.erase(egg)
			var monster_def: MonsterDef = monster_defs.get(egg.monster_id(), null) as MonsterDef
			if monster_def == null:
				push_error("BuildSystem: egg '%s' names unknown monster '%s'." % [
					egg.display_name(), egg.monster_id()
				])
				continue
			var monster := MonsterState.new(monster_def, -1, _next_monster_id)
			_next_monster_id += 1
			monster.position_px = Vector2.ZERO
			reserve.append(monster)
			hatched.append({
				"name": monster.display_name,
				"room_id": room.id,
				"monster_id": monster_def.id,
				"monster_instance_id": monster.instance_id,
			})
	return hatched


## Total eggs still incubating in rooms. The HUD shows this beside the reserve.
func incubating_count() -> int:
	var count: int = 0
	if graph == null:
		return count
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null:
			count += room.eggs.size()
	return count


## Finds a reserve monster by instance id, or null.
func find_reserve(monster_id: int) -> MonsterState:
	var index: int = _reserve_index(monster_id)
	return null if index < 0 else reserve[index]


## Places one trap in a connected, unlocked, non-fixed room with no other content. The
## room holds one trap for the rest of the run; detection is per raid and clears at
## raid end (§9).
func place_trap(room_id: int, trap_id: String) -> bool:
	last_error = can_place_trap(room_id, trap_id, true)
	if not last_error.is_empty():
		return false
	var def: TrapDef = trap_defs.get(trap_id, null) as TrapDef
	var cost: int = _cost("trap_%s" % trap_id)
	if not run.spend(cost):
		last_error = "The hoard cannot cover the %dg %s." % [cost, def.display_name]
		return false
	var room: RoomState = graph.get_room(room_id)
	room.trap = TrapState.new(def, room_id)
	purchase_made.emit(KIND_TRAP, room_id, cost)
	return true


## Equips one item on a placed monster. One item per monster; copies may be
## bought repeatedly for different holders (§8).
func buy_item(monster_id: int, item_id: String) -> bool:
	last_error = can_buy_item(monster_id, item_id, true)
	if not last_error.is_empty():
		return false
	var def: ItemDef = item_defs.get(item_id, null) as ItemDef
	var found: Dictionary = _find_monster(monster_id)
	var monster: MonsterState = found["monster"]
	var room: RoomState = found["room"]
	if not run.spend(def.price):
		last_error = "The hoard cannot cover the %dg %s." % [def.price, def.display_name]
		return false
	if not monster.equip_item(def):
		run.earn(def.price)
		last_error = "%s cannot take another item." % monster.display_name
		return false
	purchase_made.emit(KIND_ITEM, room.id, def.price)
	return true


## Sells the room's trap during BUILD and refunds half its purchase price. One
## trap per room, so the room id is the sale identity. The refund uses the base
## trap price; every trap is permanent, so there are no fees or uses to restore.
func sell_trap(room_id: int) -> bool:
	last_error = can_sell_trap(room_id)
	if not last_error.is_empty():
		return false
	var room: RoomState = graph.get_room(room_id)
	var trap: TrapState = room.trap
	var refund: int = trap.sell_refund()
	room.trap = null
	run.earn(refund)
	purchase_refunded.emit(KIND_TRAP, room.id, refund)
	trap_sold.emit(room.id, refund)
	return true


## Applies between-raid growth traits before every monster is restored to full HP. A
## living slime that was alone in its room creates one free second slime; the
## normal four-slot room cap and a downed parent both block the split. The Key
## Room follows the same cap because the key takes no content slot. Returns the
## split rooms.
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
		if room.content_slot_count() >= RoomValidator.MONSTER_CAP:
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


## Instance counters for the run save: placed monsters and eggs keep unique ids
## across a resume, so a reloaded board never collides with new placements.
func next_monster_id() -> int:
	return _next_monster_id


func next_egg_id() -> int:
	return _next_egg_id


func restore_instance_counters(monster_next: int, egg_next: int) -> void:
	_next_monster_id = maxi(1, monster_next)
	_next_egg_id = maxi(1, egg_next)


func _cost(cost_id: String, report_data_errors: bool = true) -> int:
	if not costs.has(cost_id):
		if report_data_errors:
			push_error("BuildSystem: economy data has no '%s' cost." % cost_id)
		return -1
	return int(costs[cost_id])


func _reserve_index(monster_id: int) -> int:
	for index in reserve.size():
		var monster: MonsterState = reserve[index]
		if monster != null and monster.instance_id == monster_id:
			return index
	return -1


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
