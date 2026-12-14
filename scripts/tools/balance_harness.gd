extends SceneTree

## Headless balance harness (Â§13 PLAN.md). Runs N seeds Ã— fixed build strategies
## through the real GameState/RaidSim loop and prints per-level gold, theft,
## breach, and outcome rows. Breach is reported only: the loss rule is disabled.
##
## Policies: `traps` = traps only, `monsters` = monsters only, `half` = alternating
## trap/monster rooms, `items` = monsters with the cheapest affordable item each,
## `expensive_items` = monsters with the priciest affordable item each,
## `bait_and_key` = mixed roster + Hero Bait + a lock whose key run forces the
## trap gauntlet twice, `balanced` = the existing mixed default, `all` = every
## policy. Corridor buys keep a reserve so each policy can field defenders.
##
## `--ult=good` is an estimate mode: every ready room gets one scripted GOOD
## circle (steady x1.5) + GOOD bar (x1.15) tap while combat is frozen, as the UI
## does. It is harness-only; the default `none` runs no ULT inputs.
##
## godot --headless --path . --script res://scripts/tools/balance_harness.gd -- \
##   --seeds=200 --strategy=expensive_items --ult=good --out=build/report.json

const DEFAULT_SEEDS: int = 20
const MAX_SEEDS: int = 10000
const TICK_CAP: int = 6000
## Leave enough of the starting Hoard for two cheap defenders. Buying all six
## corridors up front made every policy an identical level-1 hoard_empty wipe.
const CONTENT_RESERVE: int = 65
const STRATEGIES: Array[String] = [
	"balanced", "monsters", "traps", "half", "items", "expensive_items",
	"bait_and_key"
]
const ALL_STRATEGY: String = "all"

## Advanced policy: reserve more gold up front so the 60g lock does not starve
## the mixed roster. The key room lands nearest the entrance, so a failed wizard
## pick walks back through both trap rooms before the second door attempt.
const BAIT_AND_KEY_RESERVE: int = 150
const BAIT_AND_KEY_LOCK_EDGE: Vector2i = Vector2i(11, 15)
const BAIT_AND_KEY_BAIT_ROOM: int = 1
const BAIT_AND_KEY_TRAP_ROOMS: Array[int] = [10, 11]
## Curated rotation, not the cheapest-first ladder: each room prefers its own
## id and falls back along the rotation when gold cannot cover the first pick.
const BAIT_AND_KEY_MONSTER_CYCLE: Array[String] = [
	"skeleton", "mimic", "zombie", "shaman", "golem", "imp", "seer",
	"magician", "bat", "slime", "goblin"
]
const ULT_NONE: String = "none"
const ULT_GOOD: String = "good"

## Fixed corridor buy order: unlocks the nine non-starting rooms (4x4 board).
const CORRIDOR_ORDER: Array[Vector2i] = [
	Vector2i(0, 4), Vector2i(1, 2), Vector2i(2, 3),
	Vector2i(3, 7), Vector2i(4, 8), Vector2i(5, 9),
	Vector2i(8, 12), Vector2i(9, 13), Vector2i(10, 14),
]
## Content placement order: the free zigzag first, then bought rooms.
const ROOM_ORDER: Array[int] = [1, 5, 6, 10, 11, 2, 3, 4, 7, 8, 9, 12, 13, 14]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var parsed: Dictionary = parse_options(OS.get_cmdline_user_args())
	if bool(parsed.get("help", false)):
		_print_usage()
		quit(0)
		return
	if not bool(parsed.get("ok", false)):
		push_error(str(parsed.get("error", "Invalid balance harness options.")))
		_print_usage()
		quit(2)
		return
	var options: Dictionary = parsed["options"]
	var violations: Array = []
	var run_reports: Array = []
	var level_rows: Array[Dictionary] = []
	var data = root.get_node_or_null("DataDB")
	var state = root.get_node_or_null("GameState")
	if data == null or state == null:
		violations.append({"seed": 0, "level": 0, "message": "GameState/DataDB autoloads are missing."})
		_finish(options, run_reports, level_rows, violations)
		return
	if data.has_errors():
		for message in data.get_errors():
			violations.append({"seed": 0, "level": 0, "message": str(message)})
		_finish(options, run_reports, level_rows, violations)
		return
	var strategies: Array[String] = effective_strategies(str(options["strategy"]))
	var ult_mode: String = str(options["ult"])
	for strategy in strategies:
		for seed_value in range(1, int(options["seeds"]) + 1):
			var result: Dictionary = _simulate_run(
				data, state, seed_value, strategy, ult_mode
			)
			run_reports.append(result["run"])
			level_rows.append_array(result["rows"])
			violations.append_array(result["violations"])
	_finish(options, run_reports, level_rows, violations)


static func parse_options(args: PackedStringArray) -> Dictionary:
	var options: Dictionary = {
		"seeds": DEFAULT_SEEDS, "strategy": "balanced", "ult": ULT_NONE, "out": ""
	}
	var index: int = 0
	while index < args.size():
		var arg: String = str(args[index])
		if arg == "--help" or arg == "-h":
			options["help"] = true
			return {"ok": true, "help": true, "options": options, "error": ""}
		var option_error: String = _parse_option(args, index, options)
		if not option_error.is_empty():
			return {"ok": false, "help": false, "options": options, "error": option_error}
		if _takes_separate_value(arg):
			index += 1
		index += 1
	var validation_error: String = _validate_options(options)
	return {
		"ok": validation_error.is_empty(),
		"help": false,
		"options": options,
		"error": validation_error,
	}


static func effective_strategies(strategy: String) -> Array[String]:
	if strategy == ALL_STRATEGY:
		return STRATEGIES.duplicate()
	var result: Array[String] = []
	if STRATEGIES.has(strategy):
		result.append(strategy)
	return result


static func normalize_out_path(path: String) -> String:
	if path.is_empty():
		return ""
	if path.begins_with("res://") or path.begins_with("user://"):
		return path
	if path.begins_with("/") or (path.length() >= 2 and path[1] == ':'):
		return path
	var relative: String = path.trim_prefix("./")
	return "res://" + (relative if not relative.is_empty() else "balance_report.json")


static func summarize_rows(rows: Array[Dictionary]) -> Dictionary:
	var by_level: Dictionary = {}
	var by_strategy: Dictionary = {}
	var totals: Dictionary = _new_aggregate("all", 0)
	for row in rows:
		var strategy: String = str(row.get("strategy", ""))
		var level: int = int(row.get("level", 0))
		var key: String = "%s|%d" % [strategy, level]
		if not by_level.has(key):
			by_level[key] = _new_aggregate(strategy, level)
		_accumulate(by_level[key], row)
		if not by_strategy.has(strategy):
			by_strategy[strategy] = _new_aggregate(strategy, 0)
		_accumulate(by_strategy[strategy], row)
		_accumulate(totals, row)
	for key in by_level:
		_finalize_aggregate(by_level[key])
	for strategy in by_strategy:
		_finalize_aggregate(by_strategy[strategy])
	_finalize_aggregate(totals)
	return {"by_level": by_level, "by_strategy": by_strategy, "totals": totals}


static func write_report(path: String, report: Dictionary) -> String:
	if path.is_empty():
		return ""
	var full_path: String = normalize_out_path(path)
	var parent: String = full_path.get_base_dir()
	if not parent.is_empty() and not DirAccess.dir_exists_absolute(parent):
		var dir_error: int = DirAccess.make_dir_recursive_absolute(parent)
		if dir_error != OK:
			return "Could not create %s (error %d)." % [parent, dir_error]
	var file: FileAccess = FileAccess.open(full_path, FileAccess.WRITE)
	if file == null:
		return "Could not write %s (error %d)." % [
			full_path, FileAccess.get_open_error()
		]
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	return ""


func _simulate_run(
	data: Node,
	state: Node,
	seed_value: int,
	strategy: String,
	ult_mode: String
) -> Dictionary:
	state.soul_vault = SoulVault.new(data.get_soul_unlocks())
	state.new_run(seed_value)
	# Sweeps run hundreds of raids; never write the debug profile from a tool.
	state.save_path = ""
	state.run.souls = 0
	var rows: Array[Dictionary] = []
	var run_violations: Array = []
	var outcome: String = "level_cap"
	for _index in DungeonRun.MAX_LEVEL:
		var level: int = state.run.level
		_build_phase(data, state, strategy, seed_value, level, run_violations)
		var gold_start: int = state.run.gold
		if not state.start_raid():
			_add_violation(run_violations, seed_value, level, strategy, "Raid did not start: %s" % state.last_error)
			outcome = "raid_start_failed"
			break
		if state.phase != state.Phase.RAID:
			_add_violation(run_violations, seed_value, level, strategy, "start_raid did not enter RAID.")
		var timecode: Dictionary = _step_raid(state, ult_mode)
		if bool(timecode["timed_out"]):
			_add_violation(run_violations, seed_value, level, strategy, "Raid exceeded %d ticks." % TICK_CAP)
			outcome = "timeout"
		rows.append(
			_raid_row(state, strategy, seed_value, level, gold_start, timecode, ult_mode)
		)
		if state.run.gold < 0:
			_add_violation(run_violations, seed_value, level, strategy, "The Hoard went negative.")
		if state.phase == state.Phase.RUN_END:
			outcome = str(state.end_reason)
			break
		if bool(timecode["timed_out"]):
			break
		if state.phase != state.Phase.RESULTS:
			_add_violation(run_violations, seed_value, level, strategy, "A finished raid did not enter RESULTS.")
			break
		if not state.finish_results() or state.phase != state.Phase.BUILD:
			_add_violation(
				run_violations, seed_value, level, strategy,
				"RESULTS did not return to the BUILD board."
			)
			break
	if outcome == "level_cap" and state.phase == state.Phase.RUN_END:
		outcome = str(state.end_reason)
	var levels_cleared: int = RunScoring.cleared_levels(state.run.level, outcome)
	var run_report: Dictionary = {
		"seed": seed_value,
		"strategy": strategy,
		"outcome": outcome,
		"end_reason": str(state.end_reason),
		"levels_cleared": levels_cleared,
		"souls_award": int(state.last_souls_award),
		"final_gold": int(state.run.gold),
		"rooms_opened": RunScoring.rooms_opened(state.graph),
		"monsters_fielded": int(state.run.monsters_spawned),
		"heroes_killed": int(state.run.heroes_killed),
		"levels": rows,
	}
	return {"run": run_report, "rows": rows, "violations": run_violations}


func _build_phase(
	data: Node,
	state: Node,
	strategy: String,
	seed_value: int,
	level: int,
	violations: Array
) -> void:
	state.build.last_error = ""
	var reserve: int = (
		BAIT_AND_KEY_RESERVE if strategy == "bait_and_key" else CONTENT_RESERVE
	)
	_buy_corridors(data, state, reserve)
	_deploy_reserve(state)
	match strategy:
		"monsters":
			_fill_monsters(data, state)
		"traps":
			_fill_traps(data, state)
		"half":
			_fill_half(data, state)
		"items":
			_fill_items(data, state)
		"expensive_items":
			_fill_expensive_items(data, state)
		"bait_and_key":
			_fill_bait_and_key(data, state)
		_:
			_fill_balanced(data, state)
	var board_errors: PackedStringArray = RoomValidator.board_errors(state.graph)
	for message in board_errors:
		_add_violation(violations, seed_value, level, strategy, str(message))
	if state.run.gold < 0:
		_add_violation(violations, seed_value, level, strategy, "The Hoard went negative during BUILD.")


func _buy_corridors(data: Node, state: Node, reserve: int = CONTENT_RESERVE) -> void:
	var corridor_cost: int = data.get_cost("corridor")
	for edge in CORRIDOR_ORDER:
		if state.graph.has_corridor(edge.x, edge.y):
			continue
		if state.run.gold - corridor_cost < reserve:
			break
		state.build.buy_corridor(edge.x, edge.y)


func _deploy_reserve(state: Node) -> void:
	for monster in state.build.reserve.duplicate():
		for room_id in ROOM_ORDER:
			var room: RoomState = state.graph.get_room(room_id)
			if room == null or not room.unlocked or room.is_fixed():
				continue
			if room.has_trap() or room.content_slot_count() >= RoomValidator.MONSTER_CAP:
				continue
			if state.build.place_reserve(monster.instance_id, room_id):
				break


func _fill_monsters(data: Node, state: Node) -> void:
	for room_id in ROOM_ORDER:
		var room: RoomState = state.graph.get_room(room_id)
		if _can_hold_monsters(room):
			while room.content_slot_count() < RoomValidator.MONSTER_CAP:
				if not _try_place_monster(data, state, room_id):
					break


func _fill_traps(data: Node, state: Node) -> void:
	for room_id in ROOM_ORDER:
		var room: RoomState = state.graph.get_room(room_id)
		if _can_hold_monsters(room) and room.is_content_empty():
			_try_place_trap(data, state, room_id)


func _fill_balanced(data: Node, state: Node) -> void:
	for index in ROOM_ORDER.size():
		var room_id: int = ROOM_ORDER[index]
		var room: RoomState = state.graph.get_room(room_id)
		if not _can_hold_monsters(room):
			continue
		if room.content_slot_count() == 0 and index % 3 == 1:
			if _try_place_trap(data, state, room_id):
				continue
		if _try_place_monster(data, state, room_id):
			continue
		if room.is_content_empty():
			_try_place_trap(data, state, room_id)


## Alternating-room policy: even eligible rooms are monster rooms (filled to the
## normal cap), odd eligible rooms get one trap. A refused purchase leaves that
## room empty rather than silently switching roles.
func _fill_half(data: Node, state: Node) -> void:
	var trap_turn: bool = false
	for room_id in ROOM_ORDER:
		var room: RoomState = state.graph.get_room(room_id)
		if not _can_hold_monsters(room) or not room.is_content_empty():
			continue
		if trap_turn:
			_try_place_trap(data, state, room_id)
		else:
			while room.content_slot_count() < RoomValidator.MONSTER_CAP:
				if not _try_place_monster(data, state, room_id):
					break
		trap_turn = not trap_turn


## Monsters-plus-items policy: fill monster rooms as the monsters policy does,
## then equip the cheapest affordable item on each unarmed holder. Item copies
## persist on their monster across raids, so later levels build on earlier buys.
func _fill_items(data: Node, state: Node) -> void:
	_fill_item_build(data, state, false)


## Same build, but try the priciest affordable item first. When gold cannot
## cover a master copy it falls back down the price ladder, so this is "expensive
## items when affordable" rather than "master items only".
func _fill_expensive_items(data: Node, state: Node) -> void:
	_fill_item_build(data, state, true)


## Advanced policy: install the one lock on the last free-L corridor, keep the
## two rooms before it as traps, fill every other eligible room from a rotated
## roster, and bait the entrance-side guard. A hero that misses the seeded wizard
## pick backtracks through both trap rooms on the way to the key and again on the
## return, which is the "double trap" loop the lock + key pair enables.
func _fill_bait_and_key(data: Node, state: Node) -> void:
	_try_buy_bait_and_key_lock(data, state)
	# The double-gauntlet traps are the point of this policy: place them before
	# any monster spend so a tight BUILD never starves them, and never let a
	# trap room fall back to monsters when the trap buy fails.
	for room_id in BAIT_AND_KEY_TRAP_ROOMS:
		var trap_room: RoomState = state.graph.get_room(room_id)
		if _can_hold_monsters(trap_room) and trap_room.is_content_empty():
			_try_place_trap(data, state, room_id)
	for index in ROOM_ORDER.size():
		var room_id: int = ROOM_ORDER[index]
		if BAIT_AND_KEY_TRAP_ROOMS.has(room_id):
			continue
		var room: RoomState = state.graph.get_room(room_id)
		if not _can_hold_monsters(room):
			continue
		while room.content_slot_count() < RoomValidator.MONSTER_CAP:
			if not _try_place_mixed_monster(data, state, room_id, index):
				break
		# Bait the entrance-side guard as soon as its room is stocked so later
		# rooms cannot spend the bait budget.
		if room_id == BAIT_AND_KEY_BAIT_ROOM:
			_try_bait_room(state, BAIT_AND_KEY_BAIT_ROOM)


func _try_buy_bait_and_key_lock(data: Node, state: Node) -> bool:
	if state.graph.has_lock():
		return true
	var lock_cost: int = data.get_cost("lock_and_key")
	if lock_cost < 0 or state.run.gold - lock_cost < CONTENT_RESERVE:
		return false
	return state.build.buy_lock(
		BAIT_AND_KEY_LOCK_EDGE.x, BAIT_AND_KEY_LOCK_EDGE.y
	)


## Prefers this room's rotated roster id, then walks the rotation until gold
## covers a pick. Cheap bodies are the fallback, not the default, so a funded
## board ends up with a genuine mix of roles.
func _try_place_mixed_monster(
	data: Node, state: Node, room_id: int, room_index: int
) -> bool:
	var defs: Dictionary = data.get_monster_defs()
	var count: int = BAIT_AND_KEY_MONSTER_CYCLE.size()
	var offset: int = room_index % count
	for step in count:
		var def_id: String = str(BAIT_AND_KEY_MONSTER_CYCLE[(offset + step) % count])
		var def: MonsterDef = defs.get(def_id, null) as MonsterDef
		if def == null or def.egg_only or def.cost > state.run.gold:
			continue
		if state.build.place_monster(room_id, def_id):
			return true
	return false


func _try_bait_room(state: Node, room_id: int) -> bool:
	var room: RoomState = state.graph.get_room(room_id)
	if room == null:
		return false
	for monster in room.monsters:
		if monster == null or not monster.item_id.is_empty():
			continue
		if state.build.buy_item(monster.instance_id, "hero_bait"):
			return true
	return false


func _fill_item_build(data: Node, state: Node, expensive: bool) -> void:
	var item_defs: Dictionary = data.get_item_defs()
	for room_id in ROOM_ORDER:
		var room: RoomState = state.graph.get_room(room_id)
		if not _can_hold_monsters(room):
			continue
		while room.content_slot_count() < RoomValidator.MONSTER_CAP:
			if not _try_place_monster(data, state, room_id):
				break
			_try_equip_item(state, room, item_defs, expensive)


func _try_equip_item(
	state: Node, room: RoomState, item_defs: Dictionary, expensive: bool = false
) -> bool:
	for monster in room.monsters:
		if monster == null or not monster.item_id.is_empty():
			continue
		for item_id in _sorted_item_ids(item_defs, expensive):
			var def: ItemDef = item_defs[item_id] as ItemDef
			if def == null or def.price > state.run.gold:
				continue
			if state.build.buy_item(monster.instance_id, str(item_id)):
				return true
	return false


func _can_hold_monsters(room: RoomState) -> bool:
	return room != null and room.unlocked and not room.is_fixed() and not room.has_trap()


func _try_place_monster(data: Node, state: Node, room_id: int) -> bool:
	var defs: Dictionary = data.get_monster_defs()
	for def_id in _sorted_monster_ids(defs):
		var def: MonsterDef = defs[def_id] as MonsterDef
		if def == null or def.egg_only or def.cost > state.run.gold:
			continue
		if state.build.place_monster(room_id, str(def_id)):
			return true
	return false


func _try_place_trap(data: Node, state: Node, room_id: int) -> bool:
	var defs: Dictionary = data.get_trap_defs()
	for trap_id in _sorted_trap_ids(data, defs):
		var price: int = data.get_trap_price(str(trap_id))
		if price < 0 or price > state.run.gold:
			continue
		if state.build.place_trap(room_id, str(trap_id)):
			return true
	return false


func _sorted_monster_ids(defs: Dictionary) -> Array:
	var ids: Array = defs.keys()
	ids.sort_custom(func(a, b):
		var first: MonsterDef = defs[a] as MonsterDef
		var second: MonsterDef = defs[b] as MonsterDef
		if first.cost != second.cost:
			return first.cost < second.cost
		return str(first.id) < str(second.id)
	)
	return ids


func _sorted_trap_ids(data: Node, defs: Dictionary) -> Array:
	var ids: Array = defs.keys()
	ids.sort_custom(func(a, b):
		var first_price: int = data.get_trap_price(str(a))
		var second_price: int = data.get_trap_price(str(b))
		if first_price != second_price:
			return first_price < second_price
		return str(a) < str(b)
	)
	return ids


func _sorted_item_ids(defs: Dictionary, expensive: bool = false) -> Array:
	var ids: Array = defs.keys()
	ids.sort_custom(func(a, b):
		var first: ItemDef = defs[a] as ItemDef
		var second: ItemDef = defs[b] as ItemDef
		if first.price != second.price:
			return first.price > second.price if expensive else first.price < second.price
		return str(a) < str(b)
	)
	return ids


func _step_raid(state: Node, ult_mode: String) -> Dictionary:
	var ticks: int = 0
	while not state.raid.is_finished() and ticks < TICK_CAP:
		if ult_mode == ULT_GOOD:
			var ult_ticks: int = _drive_good_ult(state, TICK_CAP - ticks)
			if ult_ticks >= 0:
				ticks += ult_ticks
				continue
		if state.raid.is_finished():
			break
		state.raid.step()
		ticks += 1
	return {"ticks": ticks, "timed_out": not state.raid.is_finished()}


## Harness-only estimate: fire one scripted GOOD circle + GOOD bar tap for the
## earliest ready room, stepping only the ULT clock (combat stays frozen just as
## it does while the real timing minigame owns the screen). Returns -1 when no
## ready/active ULT exists; otherwise the number of ULT-only ticks consumed.
func _drive_good_ult(state: Node, budget: int) -> int:
	var raid: RaidSim = state.raid
	var ult: RhythmUltimate = raid.ultimate
	if ult == null:
		return -1
	if not raid.is_ultimate_active():
		var room_id: int = ult.ready_room()
		if room_id < 0 or not raid.activate_ultimate(room_id):
			return -1
	var active_room: int = ult.active_room()
	if active_room < 0:
		return -1
	var consumed: int = 0
	while raid.is_ultimate_active() and consumed < budget:
		var info: Dictionary = ult.room_info(active_room)
		var ult_state: int = int(info.get("state", -1))
		if ult_state == RhythmUltimate.RoomState.CIRCLE:
			if (
				not ult.is_circle_leading(raid.tick)
				and raid.tick >= _good_circle_tick(info)
			):
				raid.tap_ultimate()
				continue
		elif ult_state == RhythmUltimate.RoomState.METER:
			if raid.tick >= _good_bar_tick(info):
				raid.tap_ultimate()
				continue
		raid.step_ultimate_only()
		consumed += 1
	return consumed


## Target 60% circle fill: inside the GOOD/steady band (0.5-0.75), never the
## 100% late timeout. Derived from the same data the view draws.
func _good_circle_tick(info: Dictionary) -> int:
	var circle_ticks: int = maxi(
		1, int(info.get("circle_ticks", RhythmUltimate.CIRCLE_MIN_TICKS))
	)
	var fill_ticks: int = maxi(1, roundi(float(circle_ticks) * 0.6))
	return (
		int(info.get("meter_tick", 0))
		+ RhythmUltimate.CIRCLE_LEAD_TICKS
		+ fill_ticks
	)


## One tick outside the perfect window but still inside GOOD, so the estimate
## never accidentally records a perfect.
func _good_bar_tick(info: Dictionary) -> int:
	var perfect_half: int = maxi(1, int(info.get("perfect_half", 1)))
	var good_half: int = maxi(1, int(info.get("good_half", 1)))
	var offset: int = mini(good_half, perfect_half + 1)
	return (
		int(info.get("meter_tick", 0))
		+ RhythmUltimate.PREVIEW_TICKS
		+ RhythmUltimate.METER_CENTER_TICKS
		+ offset
	)


func _raid_row(
	state: Node,
	strategy: String,
	seed_value: int,
	level: int,
	gold_start: int,
	timecode: Dictionary,
	ult_mode: String
) -> Dictionary:
	var summary: Dictionary = state.last_raid_summary
	if summary.is_empty():
		summary = state.raid.summary()
	var spawned: int = int(summary.get("spawned", 0))
	var escaped: int = int(summary.get("escaped", 0))
	var win: bool = state.phase == state.Phase.RUN_END and str(state.end_reason) == "win"
	return {
		"seed": seed_value,
		"strategy": strategy,
		"level": level,
		"gold_start": gold_start,
		"gold_end": int(state.run.gold),
		"theft": int(summary.get("theft", 0)),
		"bounty": int(summary.get("bounty", 0)),
		"spawned": spawned,
		"escaped": escaped,
		"breach": spawned > 0 and escaped * 2 > spawned,
		"kills": int(summary.get("downed", 0)),
		"monsters_downed": int(summary.get("monsters_downed", 0)),
		"ultimates": int(summary.get("ultimates", 0)),
		"perfects": int(summary.get("perfects", 0)),
		"ultimate_misses": int(summary.get("ultimate_misses", 0)),
		"ult_mode": ult_mode,
		"ticks": int(summary.get("tick", int(timecode["ticks"]))),
		"timeout": bool(timecode["timed_out"]),
		"win": win,
		"loss": "" if win or state.phase != state.Phase.RUN_END else str(state.end_reason),
	}


func _finish(
	options: Dictionary,
	run_reports: Array,
	level_rows: Array[Dictionary],
	violations: Array
) -> void:
	var summary: Dictionary = summarize_rows(level_rows)
	summary["runs"] = run_reports.size()
	summary["completed_levels"] = level_rows.size()
	summary["run_outcomes"] = _count_outcomes(run_reports)
	summary["violations"] = violations.size()
	var strategies: Array[String] = effective_strategies(str(options["strategy"]))
	var report: Dictionary = {
		"schema_version": 1,
		"config": {
			"seeds": int(options["seeds"]),
			"seed_start": 1,
			"strategy": str(options["strategy"]),
			"effective_strategies": strategies,
			"tick_cap": TICK_CAP,
			"ultimate_mode": str(options["ult"]),
			"ultimate_inputs": str(options["ult"]) == ULT_GOOD,
			"breach_loss_enabled": false,
		},
		"summary": summary,
		"runs": run_reports,
		"violations": violations,
	}
	_print_rows(summary["by_level"])
	_print_totals(summary)
	var out_path: String = str(options["out"])
	var write_error: String = write_report(out_path, report)
	if out_path.is_empty():
		print("No JSON report written (pass --out=<path> to save one).")
	elif write_error.is_empty():
		print("JSON report: %s" % normalize_out_path(out_path))
	else:
		push_error(write_error)
	for violation in violations:
		push_error("Balance violation: %s" % str(violation.get("message", violation)))
	quit(1 if not violations.is_empty() or not write_error.is_empty() else 0)


static func _parse_option(args: PackedStringArray, index: int, options: Dictionary) -> String:
	var arg: String = str(args[index])
	var value: String = ""
	if arg.begins_with("--seeds="):
		value = arg.trim_prefix("--seeds=")
		options["seeds"] = value
	elif arg.begins_with("--strategy="):
		options["strategy"] = arg.trim_prefix("--strategy=")
	elif arg.begins_with("--ult="):
		options["ult"] = arg.trim_prefix("--ult=")
	elif arg.begins_with("--out="):
		options["out"] = arg.trim_prefix("--out=")
	elif _takes_separate_value(arg):
		if index + 1 >= args.size() or str(args[index + 1]).begins_with("--"):
			return "Missing value for %s." % arg
		value = str(args[index + 1])
		if arg == "--seeds":
			options["seeds"] = value
		elif arg == "--strategy":
			options["strategy"] = value
		elif arg == "--ult":
			options["ult"] = value
		else:
			options["out"] = value
	return ""


static func _takes_separate_value(arg: String) -> bool:
	return (
		arg == "--seeds" or arg == "--strategy" or arg == "--ult" or arg == "--out"
	)


static func _validate_options(options: Dictionary) -> String:
	var seeds_value: Variant = options["seeds"]
	var seeds: int = -1
	if typeof(seeds_value) == TYPE_STRING:
		if not str(seeds_value).is_valid_int():
			return "--seeds must be an integer."
		seeds = int(str(seeds_value))
	elif typeof(seeds_value) == TYPE_INT:
		seeds = int(seeds_value)
	else:
		return "--seeds must be an integer."
	if seeds < 1 or seeds > MAX_SEEDS:
		return "--seeds must be between 1 and %d." % MAX_SEEDS
	options["seeds"] = seeds
	var strategy: String = str(options["strategy"]).strip_edges().to_lower()
	if not STRATEGIES.has(strategy) and strategy != ALL_STRATEGY:
		return (
			"--strategy must be balanced, monsters, traps, half, items, "
			+ "expensive_items, or all."
		)
	options["strategy"] = strategy
	var ult_mode: String = str(options["ult"]).strip_edges().to_lower()
	if ult_mode != ULT_NONE and ult_mode != ULT_GOOD:
		return "--ult must be none or good."
	options["ult"] = ult_mode
	return ""


static func _new_aggregate(strategy: String, level: int) -> Dictionary:
	return {
		"strategy": strategy,
		"level": level,
		"runs": 0,
		"gold_start_sum": 0,
		"gold_end_sum": 0,
		"theft_sum": 0,
		"bounty_sum": 0,
		"spawned_sum": 0,
		"escaped_sum": 0,
		"kills_sum": 0,
		"monsters_downed_sum": 0,
		"ultimates_sum": 0,
		"perfects_sum": 0,
		"ultimate_misses_sum": 0,
		"ticks_sum": 0,
		"breaches": 0,
		"wins": 0,
	}


static func _accumulate(bucket: Dictionary, row: Dictionary) -> void:
	bucket["runs"] = int(bucket["runs"]) + 1
	for field in ["gold_start", "gold_end", "theft", "bounty", "spawned", "escaped", "kills", "monsters_downed", "ultimates", "perfects", "ultimate_misses", "ticks"]:
		bucket[field + "_sum"] = int(bucket[field + "_sum"]) + int(row.get(field, 0))
	if bool(row.get("breach", false)):
		bucket["breaches"] = int(bucket["breaches"]) + 1
	if bool(row.get("win", false)):
		bucket["wins"] = int(bucket["wins"]) + 1


static func _finalize_aggregate(bucket: Dictionary) -> void:
	var runs: int = maxi(1, int(bucket["runs"]))
	for field in ["gold_start", "gold_end", "theft", "bounty", "spawned", "escaped", "kills", "monsters_downed", "ultimates", "perfects", "ultimate_misses", "ticks"]:
		bucket[field + "_avg"] = snappedf(float(int(bucket[field + "_sum"])) / float(runs), 0.01)
		bucket.erase(field + "_sum")
	bucket["breach_rate"] = snappedf(float(int(bucket["breaches"])) / float(runs), 0.01)
	bucket["win_rate"] = snappedf(float(int(bucket["wins"])) / float(runs), 0.01)


static func _count_outcomes(run_reports: Array) -> Dictionary:
	var outcomes: Dictionary = {}
	for run_report in run_reports:
		var outcome: String = str(run_report.get("outcome", "unknown"))
		outcomes[outcome] = int(outcomes.get(outcome, 0)) + 1
	return outcomes


static func _add_violation(
	violations: Array, seed_value: int, level: int, strategy: String, message: String
) -> void:
	violations.append({
		"seed": seed_value,
		"level": level,
		"strategy": strategy,
		"message": message,
	})


func _print_rows(by_level: Dictionary) -> void:
	print("%-15s %5s %5s %7s %9s %10s %10s %8s %8s %6s %7s %8s %6s %6s" % [
		"strategy", "level", "runs", "win%", "breach%", "gold_in", "gold_out",
		"theft", "bounty", "ticks", "kills", "escaped", "ults", "miss",
	])
	var keys: Array = by_level.keys()
	keys.sort_custom(func(a, b):
		var first: Dictionary = by_level[a]
		var second: Dictionary = by_level[b]
		if str(first["strategy"]) != str(second["strategy"]):
			return str(first["strategy"]) < str(second["strategy"])
		return int(first["level"]) < int(second["level"])
	)
	for key in keys:
		var row: Dictionary = by_level[key]
		print("%-15s %5d %5d %7.1f%% %8.1f%% %10.1f %10.1f %8.1f %8.1f %6.1f %7.1f %8.1f %6.1f %6.1f" % [
			str(row["strategy"]), int(row["level"]), int(row["runs"]),
			float(row["win_rate"]) * 100.0, float(row["breach_rate"]) * 100.0,
			float(row["gold_start_avg"]), float(row["gold_end_avg"]),
			float(row["theft_avg"]), float(row["bounty_avg"]), float(row["ticks_avg"]),
			float(row["kills_avg"]), float(row["escaped_avg"]),
			float(row["ultimates_avg"]), float(row["ultimate_misses_avg"]),
		])


func _print_totals(summary: Dictionary) -> void:
	var totals: Dictionary = summary["totals"]
	var outcomes: Dictionary = summary["run_outcomes"]
	var outcome_keys: Array = outcomes.keys()
	outcome_keys.sort()
	var outcome_parts: PackedStringArray = PackedStringArray()
	for key in outcome_keys:
		outcome_parts.append("%s=%d" % [str(key), int(outcomes[key])])
	var outcome_text: String = ", ".join(outcome_parts)
	print(
		"Runs: %d | levels: %d | breaches: %d | violations: %d | outcomes: %s" % [
			int(summary["runs"]), int(summary["completed_levels"]), int(totals["breaches"]),
			int(summary["violations"]), outcome_text if not outcome_text.is_empty() else "none"
		]
	)


func _print_usage() -> void:
	print("Balance harness: godot --headless --path . \\")
	print("  --script res://scripts/tools/balance_harness.gd -- \\")
	print(
		(
			"  --seeds=%d "
			+ "--strategy=balanced|monsters|traps|half|items|expensive_items|all "
			+ "--ult=none|good --out=build/report.json"
		) % DEFAULT_SEEDS
	)
