extends TestBase

## Phase 0 characterization: fixed-seed replays must stay byte-identical while
## the Phase 1 refactors move selection, signal relay, validation, and module
## injection code around. No behavior is changed here â€” just recorded facts.

const SEEDS: Array[int] = [17, 4242]


func _run() -> void:
	var state: Node = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish("Refactor golden checks failed (no GameState).")
		return
	for seed_value in SEEDS:
		var first: String = _replay(state, seed_value)
		var second: String = _replay(state, seed_value)
		_check(first == second, "seed %d replays identically" % seed_value)
		if first != second:
			print("first:  %s" % first)
			print("second: %s" % second)
	_finish("Refactor golden checks passed (summary, input log, final hero state).")


func _replay(state: Node, seed_value: int) -> String:
	state.new_run(seed_value)
	_check(state.build.place_monster(1, "slime"), "seed %d places the slime" % seed_value)
	_check(state.build.place_monster(5, "bat"), "seed %d places the bat" % seed_value)
	_check(state.build.place_trap(6, "spike_pit"), "seed %d places the trap" % seed_value)
	_check(state.start_raid(), "seed %d starts the raid" % seed_value)
	var raid: RaidSim = state.raid
	if raid == null:
		return "{}"
	var guard: int = 0
	while not raid.call("is_finished") and guard < 6000:
		raid.call("step")
		guard += 1
	var heroes_state: Array[Dictionary] = []
	for hero in raid.get("heroes"):
		heroes_state.append({
			"id": hero.id,
			"def_id": hero.def_id,
			"state": hero.state,
			"room_id": hero.room_id,
			"position": [hero.position_px.x, hero.position_px.y],
			"hp": hero.hp,
			"kills": hero.kills,
		})
	return JSON.stringify({
		"guard": guard,
		"summary": raid.call("summary"),
		"input_log": raid.get("input_log"),
		"heroes": heroes_state,
		"phase": state.phase,
		"gold": state.run.gold,
	})

