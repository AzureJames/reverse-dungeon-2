extends SceneTree

## Headless M6 acceptance check: the one lock sits on a built corridor, the Key
## Room is the entrance-side room farthest from the lock, wizards get a
## deterministic 25% pick, everyone else backtracks for the key and re-walks the
## gauntlet, the door regenerates every raid, and the Key Room content cap holds.
## Run: godot --headless --path . --script res://tests/test_m6.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const TrapStateScript = preload("res://scripts/model/trap_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")
const PathfinderScript = preload("res://scripts/systems/pathfinder.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

const STARTING_ROUTE: Array[int] = [0, 1, 2, 5, 8, 11]

var _failures: int = 0
var _data: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_data = root.get_node_or_null("DataDB")
	_check(_data != null, "DataDB autoload exists")
	if _data == null:
		_finish()
		return
	_check(_data.get_cost("lock_and_key") == 60, "the lock + key pair costs 60g")
	_test_lock_state_helpers()
	_test_lock_purchase_and_key_room()
	_test_key_room_content_cap()
	_test_blocked_edge_pathfinding()
	_test_board_errors()
	_test_peasant_backtracks()
	_test_wizard_pick()
	_test_boss_cannot_pick()
	_test_lock_regenerates_each_raid()
	_finish()


# --- Tests ------------------------------------------------------------------


func _test_lock_state_helpers() -> void:
	var graph = DungeonGraphScript.new()
	_check(not graph.has_lock(), "a fresh board has no lock")
	_check(graph.key_room_id == -1, "a fresh board has no Key Room")
	_check(not graph.is_lock_edge(8, 11), "no edge is locked yet")
	_check(graph.set_lock(8, 11, 1), "install the one lock")
	_check(graph.has_lock(), "the lock state is set")
	_check(graph.is_lock_edge(8, 11) and graph.is_lock_edge(11, 8), "the lock is edge-order blind")
	_check(graph.is_key_room(1) and not graph.is_key_room(2), "only one Key Room is marked")
	_check(graph.lock_other_room(8) == 11, "the far room is known from one endpoint")
	_check(graph.lock_other_room(1) == -1, "a non-endpoint has no far room")
	_check(not graph.set_lock(1, 2, 1), "a second lock is refused")
	graph.lock_open = true
	graph.reset_lock()
	_check(not graph.lock_open, "reset_lock closes the door for the next raid")
	_check(graph.has_lock() and graph.is_key_room(1), "reset keeps the pair in place")
	graph.clear_lock()
	_check(not graph.has_lock(), "clear_lock removes the pair")
	_check(graph.key_room_id == -1 and not graph.lock_open, "clear_lock clears every field")


func _test_lock_purchase_and_key_room() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(not build.buy_lock(0, 1), "the Entrance's edge has no room to hide a key")
	_check("No room on the entrance side" in build.last_error, "the refusal explains the key side")
	_check(run.gold == 120, "a refused lock costs nothing")
	_check(build.buy_lock(8, 11), "the lock can sit on the starting L's last corridor")
	_check(run.gold == 60, "the lock + key pair costs 60g")
	_check(graph.lock_edge == Vector2i(8, 11), "the lock edge is recorded sorted")
	_check(graph.key_room_id == 1, "the key waits farthest from the lock, beside the entrance")
	_check(not graph.lock_open, "a fresh lock starts closed")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the purchased pair passes the board check")
	_check(not build.buy_lock(1, 2), "only one lock per dungeon")
	_check("already has its one lock" in build.last_error, "the second-lock refusal explains the cap")

	var dead_end_graph = DungeonGraphScript.new()
	var dead_end_run = DungeonRunScript.new(0, 120)
	var dead_end_build = _build(dead_end_graph, dead_end_run)
	_check(not dead_end_build.buy_lock(0, 3), "a lock needs an already-built corridor")
	_check("Buy the corridor" in dead_end_build.last_error, "the refusal asks for the corridor first")
	_check(dead_end_build.buy_corridor(0, 3), "buy the branch corridor")
	_check(
		dead_end_build.buy_lock(0, 3),
		"a branch lock is legal when the entrance side has a Key Room"
	)
	_check(dead_end_graph.key_room_id == 1, "the branch lock still hides its key on the entrance side")
	_check(dead_end_run.gold == 45, "the branch lock spends the corridor + pair")

	var graph2 = DungeonGraphScript.new()
	var run2 = DungeonRunScript.new(0, 120)
	var build2 = _build(graph2, run2)
	_check(build2.buy_lock(1, 2), "a lock on the top row is legal")
	_check(graph2.key_room_id == 1, "the top-row lock hides its key in room 1")


func _test_key_room_content_cap() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 200)
	var build = _build(graph, run)
	_check(build.buy_lock(8, 11), "buy the test lock")
	var key_room: RoomState = graph.get_room(1)
	_check(build.place_monster(1, "slime"), "the Key Room takes one monster")
	_check(key_room.content_slot_count() == 1, "the guard uses the Key Room's one slot")
	_check(not build.place_monster(1, "slime"), "a second monster is refused")
	_check("holds the key and one monster slot" in build.last_error, "the Key Room cap is explained")
	_check(not build.place_trap(1, "spike_pit"), "the Key Room refuses a trap")
	_check("cannot take a trap" in build.last_error, "the trap refusal explains the key")
	_check(key_room.monsters.size() == 1 and key_room.trap == null, "the rejected trap changed nothing")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the guarded Key Room is legal")
	_check(not RoomValidatorScript.content_error(
		graph, 1, RoomValidatorScript.CONTENT_TRAP
	).is_empty(), "content_error agrees with the Key Room trap rule")
	_check(build.split_slimes().is_empty(), "the Key Room slime does not split past its cap")
	_check(key_room.monsters.size() == 1, "the Key Room stays at one slot after the split pass")
	_check(
		RoomValidatorScript.board_errors(graph).is_empty(),
		"the split pass leaves the guarded Key Room legal"
	)
	_check(build.place_monster(2, "slime"), "a normal room still takes guards")
	var split_rooms: Array[int] = build.split_slimes()
	_check(
		split_rooms.size() == 1 and split_rooms[0] == 2,
		"the Key Room cap does not block normal splits"
	)
	_check(graph.get_room(2).monsters.size() == 2, "the normal room's lone slime still splits")


func _test_blocked_edge_pathfinding() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(build.buy_lock(8, 11), "the path test has its lock")
	_check(
		PathfinderScript.find_path(graph, 0, 11) == STARTING_ROUTE,
		"an open lock does not change the route"
	)
	_check(
		PathfinderScript.find_path(graph, 0, 11, graph.lock_edge).is_empty(),
		"the closed lock cuts the only route to the Hoard"
	)
	var backtrack: Array[int] = [8, 5, 2, 1]
	_check(
		PathfinderScript.find_path(graph, 8, 1, graph.lock_edge) == backtrack,
		"the backtrack route avoids the locked edge"
	)
	_check(
		not PathfinderScript.find_path(graph, 8, 1, graph.lock_edge).has(11),
		"the key run does not tunnel through the door"
	)


func _test_board_errors() -> void:
	var graph = DungeonGraphScript.new()
	_check(graph.set_lock(8, 11, 1), "install a legal lock")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "a legal lock has no board errors")
	graph.key_room_id = 0
	_check(
		_errors_contain(RoomValidatorScript.board_errors(graph), "entrance or hoard"),
		"the Entrance cannot be the Key Room"
	)
	graph.key_room_id = 11
	_check(
		_errors_contain(RoomValidatorScript.board_errors(graph), "without crossing the lock"),
		"the Hoard is on the wrong side of the lock"
	)
	graph.key_room_id = 1
	graph.get_room(1).trap = TrapStateScript.new(_data.get_trap_def("spike_pit"), 1)
	_check(
		_errors_contain(RoomValidatorScript.board_errors(graph), "holds a trap"),
		"a trapped Key Room is a board error"
	)
	graph.get_room(1).trap = null
	graph.lock_edge = Vector2i(0, 3)
	_check(
		_errors_contain(RoomValidatorScript.board_errors(graph), "not on a built corridor"),
		"a lock on a bare gap is a board error"
	)
	graph.clear_lock()
	graph.key_room_id = 1
	_check(
		_errors_contain(RoomValidatorScript.board_errors(graph), "without a lock"),
		"a Key Room without a lock is a board error"
	)
	graph.clear_lock()
	graph.lock_edge = Vector2i(8, 11)
	_check(
		_errors_contain(RoomValidatorScript.board_errors(graph), "no Key Room"),
		"a lock without a Key Room is a board error"
	)


func _test_peasant_backtracks() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(build.buy_lock(8, 11), "the peasant test has its lock")
	var peasant = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [peasant]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(5, 10), heroes)
	_check(sim.start(), "the lock raid starts")
	_check(not graph.lock_open, "the door starts closed")
	var saw_fetch: bool = false
	var saw_key: bool = false
	var key_room_at_retrieval: int = -1
	var route_after_key: Array[int] = []
	var guard: int = 0
	while not sim.is_finished() and guard < 5000:
		sim.step()
		if peasant.state == HeroStateScript.State.FETCH_KEY:
			saw_fetch = true
		if sim.keys_fetched_total > 0 and not saw_key:
			saw_key = true
			key_room_at_retrieval = peasant.room_id
			route_after_key = peasant.route.duplicate()
		guard += 1
	_check(guard < 5000, "the lock raid terminates")
	_check(saw_fetch, "a peasant backtracks for the key")
	_check(saw_key, "the peasant retrieves the key")
	_check(key_room_at_retrieval == graph.key_room_id, "the key is grabbed in the Key Room")
	var expected_resume: Array[int] = [1, 2, 5, 8, 11]
	_check(route_after_key == expected_resume, "the key run re-walks the gauntlet to the Hoard")
	_check(sim.lock_blocks_total >= 1, "the closed door stopped a hero")
	_check(sim.lock_picks_total == 0, "a peasant never picks the lock")
	_check(peasant.lock_attempts == 0, "non-wizards do not roll the pick")
	_check(sim.keys_fetched_total == 1, "one key opens the door for the raid")
	_check(graph.lock_open, "the door stays open after the key run")
	_check(sim.summary().get("keys_fetched", 0) == 1, "the summary reports the key run")
	_check(sim.summary().get("lock_picks", 0) == 0, "the summary reports no pick")
	_check(sim.summary().get("escaped", 0) == 1, "the peasant loots after the key run")


func _test_wizard_pick() -> void:
	var pick_seed: int = _seed_for_first_roll(true)
	var miss_seed: int = _seed_for_first_roll(false)
	_check(pick_seed > 0 and miss_seed > 0, "found deterministic pick and miss seeds")

	var pick_graph = DungeonGraphScript.new()
	var pick_run = DungeonRunScript.new(0, 120)
	var pick_build = _build(pick_graph, pick_run)
	_check(pick_build.buy_lock(8, 11), "the wizard pick test has its lock")
	var wizard = HeroStateScript.archetype(HeroStateScript.WIZARD, 1)
	var pick_heroes: Array[HeroState] = [wizard]
	var pick_sim = RaidSimScript.new(
		pick_graph, pick_run, LootSystemScript.new(5, 10), pick_heroes
	)
	_check(pick_sim.start(), "the wizard raid starts")
	pick_sim._lock_rng.seed = pick_seed
	var guard: int = 0
	while not pick_sim.is_finished() and guard < 5000:
		pick_sim.step()
		guard += 1
	_check(guard < 5000, "the successful pick raid terminates")
	_check(pick_sim.lock_picks_total == 1, "a wizard can pick the lock")
	_check(wizard.lock_attempts == 1, "the wizard rolls once at the door")
	_check(pick_sim.keys_fetched_total == 0, "a successful pick needs no key run")
	_check(pick_graph.lock_open, "a successful pick opens the door")
	_check(pick_sim.summary().get("lock_picks", 0) == 1, "the summary reports the pick")
	_check(pick_sim.summary().get("escaped", 0) == 1, "the wizard loots through the picked door")

	var miss_graph = DungeonGraphScript.new()
	var miss_run = DungeonRunScript.new(0, 120)
	var miss_build = _build(miss_graph, miss_run)
	_check(miss_build.buy_lock(8, 11), "the failed pick test has its lock")
	var unlucky_wizard = HeroStateScript.archetype(HeroStateScript.WIZARD, 1)
	var miss_heroes: Array[HeroState] = [unlucky_wizard]
	var miss_sim = RaidSimScript.new(
		miss_graph, miss_run, LootSystemScript.new(5, 10), miss_heroes
	)
	_check(miss_sim.start(), "the failed pick raid starts")
	miss_sim._lock_rng.seed = miss_seed
	guard = 0
	while not miss_sim.is_finished() and guard < 5000:
		miss_sim.step()
		guard += 1
	_check(guard < 5000, "the failed pick raid terminates")
	_check(miss_sim.lock_picks_total == 0, "a failed wizard pick does not open the door")
	_check(unlucky_wizard.lock_attempts == 1, "a failed wizard still spent the attempt")
	_check(miss_sim.keys_fetched_total == 1, "a failed wizard backtracks for the key")
	_check(miss_graph.lock_open, "the key still opens the door after a failed pick")
	_check(miss_sim.summary().get("escaped", 0) == 1, "the unlucky wizard loots after the key run")


func _test_boss_cannot_pick() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(build.buy_lock(8, 11), "the boss test has its lock")
	var boss = HeroStateScript.boss(HeroStateScript.WIZARD, 1, 2.0, 2.0)
	var heroes: Array[HeroState] = [boss]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(5, 10), heroes)
	_check(sim.start(), "the boss raid starts")
	# Force a pick-success roll: the boss must still ignore it.
	sim._lock_rng.seed = _seed_for_first_roll(true)
	var guard: int = 0
	while not sim.is_finished() and guard < 5000:
		sim.step()
		guard += 1
	_check(guard < 5000, "the boss raid terminates")
	_check(sim.lock_picks_total == 0, "a wizard-archetype boss never picks the lock")
	_check(boss.lock_attempts == 0, "a boss does not even roll")
	_check(sim.keys_fetched_total == 1, "a boss backtracks for the key like everyone else")
	_check(sim.summary().get("escaped", 0) == 1, "the boss loots after the key run")


func _test_lock_regenerates_each_raid() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(build.buy_lock(8, 11), "the regeneration test has its lock")
	graph.lock_open = true
	var peasant = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [peasant]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(5, 10), heroes)
	_check(sim.start(), "a new raid starts with the lock in place")
	_check(not graph.lock_open, "start() re-locks the door")
	_check(graph.has_lock() and graph.key_room_id == 1, "start() keeps the lock and Key Room")


# --- Helpers ----------------------------------------------------------------


func _build(graph: DungeonGraph, run: DungeonRun) -> BuildSystem:
	return BuildSystemScript.new(
		graph,
		run,
		_data.get_costs(),
		_data.get_monster_defs(),
		_data.get_trap_defs(),
		_data.get_item_defs(),
		_data.get_rearm_costs(),
		_data.get_egg_defs()
	)


## Finds a seed whose first `randi_range(1, 100)` lands inside (or outside) the
## wizard's 25% pick band, so the test can force a deterministic roll.
func _seed_for_first_roll(want_pick: bool) -> int:
	var rng := RandomNumberGenerator.new()
	for candidate in range(1, 2000):
		rng.seed = candidate
		var roll: int = rng.randi_range(1, 100)
		if (roll <= RaidSimScript.LOCK_PICK_PERCENT) == want_pick:
			return candidate
	return -1


func _errors_contain(errors: PackedStringArray, needle: String) -> bool:
	for error in errors:
		if needle in error:
			return true
	return false


func _finish() -> void:
	if _failures == 0:
		print("M6 logic checks passed (lock pair, entrance-side Key Room farthest from the lock, cap, blocked path, wizard pick, key backtrack, regeneration).")
		quit(0)
	else:
		push_error("M6 logic checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
