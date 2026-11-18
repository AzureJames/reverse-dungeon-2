class_name BalanceHarness
extends SceneTree

## Headless balance harness (§13 PLAN.md). Runs N seeds × fixed build strategies
## through the real GameState/RaidSim loop and prints per-level gold, theft,
## breach, and outcome rows. Breach is reported only: the loss rule is disabled.
##
## godot --headless --path . --script res://scripts/tools/balance_harness.gd -- \
##   --seeds=200 --strategy=balanced --out=build/report.json

const DEFAULT_SEEDS: int = 20
const MAX_SEEDS: int = 10000
const TICK_CAP: int = 6000
const STRATEGIES: Array[String] = ["balanced", "monsters", "traps"]
const ALL_STRATEGY: String = "all"

## Fixed corridor buy order: unlocks the six non-starting rooms in two columns.
const CORRIDOR_ORDER: Array[Vector2i] = [
	Vector2i(0, 3), Vector2i(1, 4), Vector2i(3, 6),
	Vector2i(4, 7), Vector2i(6, 9), Vector2i(7, 10),
]
## Content placement order: the free L first, then the bought left column.
const ROOM_ORDER: Array[int] = [1, 2, 5, 8, 3, 4, 6, 7, 9, 10]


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
	for strategy in strategies:
		for seed_value in range(1, int(options["seeds"]) + 1):
			var result: Dictionary = _simulate_run(data, state, seed_value, strategy)
			run_reports.append(result["run"])
			level_rows.append_array(result["rows"])
			violations.append_array(result["violations"])
	_finish(options, run_reports, level_rows, violations)


static func parse_options(args: PackedStringArray) -> Dictionary:
	var options: Dictionary = {"seeds": DEFAULT_SEEDS, "strategy": "balanced", "out": ""}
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


func _simulate_run(data: Node, state: Node, seed_value: int, strategy: String) -> Dictionary:
	state.soul_vault = SoulVault.new(data.get_soul_unlocks())
	state.new_run(seed_value)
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
		var timecode: Dictionary = _step_raid(state)
		if bool(timecode["timed_out"]):
			_add_violation(run_violations, seed_value, level, strategy, "Raid exceeded %d ticks." % TICK_CAP)
			outcome = "timeout"
		rows.append(_raid_row(state, strategy, seed_value, level, gold_start, timecode))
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
		if not state.enter_store() or state.phase != state.Phase.STORE:
			_add_violation(run_violations, seed_value, level, strategy, "RESULTS did not open the store.")
			break
		if not state.leave_store() or state.phase != state.Phase.BUILD:
			_add_violation(run_violations, seed_value, level, strategy, "STORE did not return to BUILD.")
			break
	if outcome == "level_cap" and state.phase == state.Phase.RUN_END:
		outcome = str(state.end_reason)
	var levels_cleared: int = (
		state.run.level if outcome == "win" else maxi(state.run.level - 1, 0)
	)
	var run_report: Dictionary = {
		"seed": seed_value,
		"strategy": strategy,
		"outcome": outcome,
		"end_reason": str(state.end_reason),
		"levels_cleared": levels_cleared,
		"souls_award": int(state.last_souls_award),
		"final_gold": int(state.run.gold),
		"rooms_opened": _rooms_opened(state.graph),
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
	_buy_corridors(state)
	_deploy_reserve(state)
	match strategy:
		"monsters":
			_fill_monsters(data, state)
		"traps":
			_fill_traps(data, state)
		_:
			_fill_balanced(data, state)
	var board_errors: PackedStringArray = RoomValidator.board_errors(state.graph)
	for message in board_errors:
		_add_violation(violations, seed_value, level, strategy, str(message))
	if state.run.gold < 0:
		_add_violation(violations, seed_value, level, strategy, "The Hoard went negative during BUILD.")


func _buy_corridors(state: Node) -> void:
	for edge in CORRIDOR_ORDER:
		if state.graph.has_corridor(edge.x, edge.y):
			continue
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


func _step_raid(state: Node) -> Dictionary:
	var ticks: int = 0
	while not state.raid.is_finished() and ticks < TICK_CAP:
		state.raid.step()
		ticks += 1
	return {"ticks": ticks, "timed_out": not state.raid.is_finished()}


func _raid_row(
	state: Node,
	strategy: String,
	seed_value: int,
	level: int,
	gold_start: int,
	timecode: Dictionary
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
			"ultimate_inputs": false,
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
		else:
			options["out"] = value
	return ""


static func _takes_separate_value(arg: String) -> bool:
	return arg == "--seeds" or arg == "--strategy" or arg == "--out"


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
		return "--strategy must be balanced, monsters, traps, or all."
	options["strategy"] = strategy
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
		"ticks_sum": 0,
		"breaches": 0,
		"wins": 0,
	}


static func _accumulate(bucket: Dictionary, row: Dictionary) -> void:
	bucket["runs"] = int(bucket["runs"]) + 1
	for field in ["gold_start", "gold_end", "theft", "bounty", "spawned", "escaped", "kills", "monsters_downed", "ticks"]:
		bucket[field + "_sum"] = int(bucket[field + "_sum"]) + int(row.get(field, 0))
	if bool(row.get("breach", false)):
		bucket["breaches"] = int(bucket["breaches"]) + 1
	if bool(row.get("win", false)):
		bucket["wins"] = int(bucket["wins"]) + 1


static func _finalize_aggregate(bucket: Dictionary) -> void:
	var runs: int = maxi(1, int(bucket["runs"]))
	for field in ["gold_start", "gold_end", "theft", "bounty", "spawned", "escaped", "kills", "monsters_downed", "ticks"]:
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


static func _rooms_opened(graph: DungeonGraph) -> int:
	if graph == null:
		return 0
	var unlocked: int = 0
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null and room.unlocked:
			unlocked += 1
	return maxi(0, unlocked - DungeonGraph.STARTING_ROOM_IDS.size())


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
	print("%-9s %5s %5s %7s %9s %10s %10s %8s %8s %6s %7s %8s" % [
		"strategy", "level", "runs", "win%", "breach%", "gold_in", "gold_out",
		"theft", "bounty", "ticks", "kills", "escaped",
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
		print("%-9s %5d %5d %7.1f%% %8.1f%% %10.1f %10.1f %8.1f %8.1f %6.1f %7.1f %8.1f" % [
			str(row["strategy"]), int(row["level"]), int(row["runs"]),
			float(row["win_rate"]) * 100.0, float(row["breach_rate"]) * 100.0,
			float(row["gold_start_avg"]), float(row["gold_end_avg"]),
			float(row["theft_avg"]), float(row["bounty_avg"]), float(row["ticks_avg"]),
			float(row["kills_avg"]), float(row["escaped_avg"]),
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
	print("  --seeds=%d --strategy=balanced|monsters|traps|all --out=build/report.json" % DEFAULT_SEEDS)
