extends SceneTree

## Headless check for the balance harness CLI helpers: option parsing, strategy
## expansion, report paths, the per-level aggregate used for printed rows, and
## the RESULTS -> BUILD hand-off the run loop expects after finish_results().
## Run: godot --headless --path . --script res://tests/test_balance_harness.gd

const Harness = preload("res://scripts/tools/balance_harness.gd")
const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const RunScoringScript = preload("res://scripts/model/run_scoring.gd")

var _failures: int = 0


func _initialize() -> void:
	_test_parse_options()
	_test_strategies()
	_test_paths()
	_test_summary()
	_test_bait_and_key_policy()
	_test_run_scoring()
	_test_results_transition()
	if _failures == 0:
		print("Balance harness checks passed (options, strategies, aggregation, shared run scoring, RESULTS -> BUILD).")
		quit(0)
	else:
		push_error("Balance harness checks failed: %d" % _failures)
		quit(1)


func _test_parse_options() -> void:
	var args := PackedStringArray()
	args.append("--headless")
	args.append("--seeds=3")
	args.append("--strategy=all")
	args.append("--out=build/report.json")
	var parsed: Dictionary = Harness.parse_options(args)
	_check(bool(parsed.get("ok", false)), "the harness parses its CLI options")
	var options: Dictionary = parsed.get("options", {})
	_check(int(options.get("seeds", 0)) == 3, "--seeds sets the seed count")
	_check(str(options.get("strategy", "")) == "all", "--strategy sets the policy")
	_check(str(options.get("out", "")) == "build/report.json", "--out sets the JSON path")
	_check(str(options.get("ult", "")) == "none", "ULT estimate mode defaults to none")

	var separate := PackedStringArray()
	separate.append("--seeds")
	separate.append("7")
	separate.append("--strategy")
	separate.append("traps")
	var separate_parsed: Dictionary = Harness.parse_options(separate)
	_check(bool(separate_parsed.get("ok", false)), "separate option values parse")
	_check(int(separate_parsed["options"].get("seeds", 0)) == 7, "--seeds N sets the count")
	for policy in ["traps", "monsters", "half", "items", "expensive_items", "bait_and_key"]:
		var policy_parsed: Dictionary = Harness.parse_options(
			PackedStringArray(["--strategy=" + str(policy)])
		)
		_check(
			bool(policy_parsed.get("ok", false))
				and str(policy_parsed["options"].get("strategy", "")) == str(policy),
			"--strategy=%s is accepted" % str(policy)
		)

	var good_ult: Dictionary = Harness.parse_options(PackedStringArray(["--ult=good"]))
	_check(bool(good_ult.get("ok", false)), "--ult=good is accepted")
	_check(
		str(good_ult["options"].get("ult", "")) == "good",
		"--ult sets the estimate mode"
	)
	var bad_ult: Dictionary = Harness.parse_options(PackedStringArray(["--ult=perfect"]))
	_check(not bool(bad_ult.get("ok", true)), "an unknown ULT mode is rejected")

	var help: Dictionary = Harness.parse_options(PackedStringArray(["--help"]))
	_check(bool(help.get("ok", false)) and bool(help.get("help", false)), "--help is accepted")
	var bad: Dictionary = Harness.parse_options(PackedStringArray(["--seeds=0"]))
	_check(not bool(bad.get("ok", true)), "zero seeds is rejected")
	var bad_strategy: Dictionary = Harness.parse_options(PackedStringArray(["--strategy=luck"]))
	_check(not bool(bad_strategy.get("ok", true)), "an unknown strategy is rejected")


func _test_strategies() -> void:
	_check(Harness.effective_strategies("all") == Harness.STRATEGIES, "all expands to every policy")
	for policy in ["traps", "monsters", "half", "items", "expensive_items", "bait_and_key"]:
		_check(
			Harness.effective_strategies(str(policy)) == [str(policy)],
			"--strategy=%s stays singular" % str(policy)
		)
		_check(
			Harness.STRATEGIES.has(str(policy)),
			"all includes the %s policy" % str(policy)
		)
	_check(Harness.effective_strategies("nope").is_empty(), "unknown policies expand to nothing")


func _test_paths() -> void:
	_check(
		Harness.normalize_out_path("build/report.json") == "res://build/report.json",
		"relative JSON paths land under res://"
	)
	_check(
		Harness.normalize_out_path("res://report.json") == "res://report.json",
		"res:// paths are left alone"
	)
	_check(Harness.normalize_out_path("") == "", "an empty out path stays empty")


func _test_summary() -> void:
	var rows: Array[Dictionary] = [
		_row("balanced", 1, 120, 100, 7, 0, 2, 2, false, false),
		_row("balanced", 1, 100, 130, 14, 10, 3, 1, true, false),
		_row("traps", 1, 120, 140, 0, 20, 2, 0, false, true),
	]
	var summary: Dictionary = Harness.summarize_rows(rows)
	var balanced: Dictionary = summary["by_level"]["balanced|1"]
	_check(int(balanced["runs"]) == 2, "the level bucket counts both balanced rows")
	_check(is_equal_approx(float(balanced["theft_avg"]), 10.5), "theft averages across rows")
	_check(is_equal_approx(float(balanced["breach_rate"]), 0.5), "breach is a reported rate")
	_check(balanced.has("ultimates_avg"), "ULT counts survive aggregation")
	_check(int(balanced["wins"]) == 0, "breach rows are not wins")
	var traps: Dictionary = summary["by_level"]["traps|1"]
	_check(int(traps["wins"]) == 1, "win flags survive aggregation")
	_check(is_equal_approx(float(traps["gold_end_avg"]), 140.0), "gold curves average")
	var totals: Dictionary = summary["totals"]
	_check(int(totals["runs"]) == 3, "totals count every row")
	_check(int(totals["breaches"]) == 1, "totals count breaches without enforcing the loss")


## The advanced policy must actually assemble its pieces through the real
## BuildSystem, not just exist as a CLI token: one lock, two gauntlet traps, a
## baited guard, and more than one monster id on the board. The full-run smoke
## keeps the board legal; the content assertions use one funded BUILD phase,
## because a real run can end on an empty Hoard before the gauntlet is bought.
func _test_bait_and_key_policy() -> void:
	var data = root.get_node_or_null("DataDB")
	var state = root.get_node_or_null("GameState")
	_check(data != null and state != null, "autoloads exist for the policy smoke run")
	if data == null or state == null:
		return
	var harness = Harness.new()
	var result: Dictionary = harness._simulate_run(
		data, state, 7, "bait_and_key", "none"
	)
	_check(result["violations"].is_empty(), "the bait-and-key policy keeps the board legal")
	state.new_run(7)
	state.run.gold = 1000
	var build_violations: Array = []
	harness._build_phase(data, state, "bait_and_key", 7, 1, build_violations)
	_check(build_violations.is_empty(), "the funded bait-and-key BUILD stays legal")
	_check(state.graph.has_lock(), "the policy installs the one lock")
	_check(
		state.graph.lock_edge == Harness.BAIT_AND_KEY_LOCK_EDGE,
		"the lock sits on the last starting-zigzag corridor"
	)
	_check(state.graph.key_room_id >= 0, "a legal entrance-side key room is chosen")
	var trap_rooms: int = 0
	var monster_ids: Dictionary = {}
	var baited: bool = false
	for room_id in Harness.ROOM_ORDER:
		var room = state.graph.get_room(room_id)
		if room == null:
			continue
		if room.has_trap():
			trap_rooms += 1
		for monster in room.monsters:
			monster_ids[str(monster.def_id)] = true
			if str(monster.item_id) == "hero_bait":
				baited = true
	_check(trap_rooms >= 2, "both pre-lock rooms carry traps")
	_check(monster_ids.size() >= 2, "the roster is a mix of monster types")
	_check(baited, "a guard carries Hero Bait")
	harness.free()


func _test_run_scoring() -> void:
	_check(RunScoringScript.cleared_levels(20, "win") == 20, "a win counts the final clear")
	_check(RunScoringScript.cleared_levels(20, "loss") == 19, "a loss leaves its level open")
	_check(RunScoringScript.cleared_levels(1, "loss") == 0, "a first-level loss clears nothing")
	_check(RunScoringScript.rooms_opened(null) == 0, "a missing graph opens no rooms")
	var graph = DungeonGraphScript.new()
	_check(RunScoringScript.rooms_opened(graph) == 0, "the starting zigzag adds no rooms beyond the free set")
	graph.get_room(4).unlocked = true
	_check(RunScoringScript.rooms_opened(graph) == 1, "one bought room counts once")
	_check(
		RunScoringScript.souls_award(3, "loss")
			== RunScoringScript.cleared_levels(3, "loss"),
		"a loss pays one Souls per cleared level"
	)
	_check(
		RunScoringScript.souls_award(1, "loss")
			== RunScoringScript.cleared_levels(1, "loss"),
		"a first-level loss pays nothing"
	)
	var win_award: int = RunScoringScript.souls_award(20, "win")
	_check(
		win_award == RunScoringScript.WIN_SOULS and win_award > 0,
		"a win pays the shared flat award"
	)
	_check(
		RunScoringScript.souls_award(3, "win") == win_award,
		"the win award does not scale with level"
	)


## The harness advances each simulated level with finish_results() and requires
## the board to be back in BUILD (there is no store phase to leave).
func _test_results_transition() -> void:
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists for the transition check")
	if state == null:
		return
	state.new_run(1)
	var level_before: int = state.run.level
	state.phase = state.Phase.RESULTS
	_check(state.finish_results(), "RESULTS hands off through finish_results()")
	_check(state.phase == state.Phase.BUILD, "the harness expects BUILD after RESULTS")
	_check(state.run.level == level_before + 1, "the next raid is armed after RESULTS")


func _row(
	strategy: String,
	level: int,
	gold_start: int,
	gold_end: int,
	theft: int,
	bounty: int,
	spawned: int,
	escaped: int,
	breach: bool,
	win: bool
) -> Dictionary:
	return {
		"strategy": strategy,
		"level": level,
		"gold_start": gold_start,
		"gold_end": gold_end,
		"theft": theft,
		"bounty": bounty,
		"spawned": spawned,
		"escaped": escaped,
		"breach": breach,
		"kills": 0,
		"monsters_downed": 0,
		"ticks": 100,
		"win": win,
	}


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % message)
