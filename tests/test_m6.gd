extends SceneTree

## Headless M6 acceptance check: the one lock sits on a built corridor, the
## player-chosen Key Room must stay on the entrance side, wizards get a
## deterministic 25% pick, everyone else backtracks for the key and re-walks the
## gauntlet, the door regenerates every raid, corridor sale guards keep the
## board connected, and the Key Room follows the normal room content rules.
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

const STARTING_ROUTE: Array[int] = [0, 1, 5, 6, 10, 11, 15]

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
	_test_lock_state_helpers()
	_test_lock_purchase_and_key_room()
	_test_player_chosen_key_room()
	_test_key_room_content_rules()
	_test_corridor_sale_rules()
	_test_blocked_edge_pathfinding()
	_test_board_errors()
	_test_peasant_backtracks()
	_test_mid_corridor_reroute()
	_test_wizard_pick()
	_test_boss_cannot_pick()
	_test_lock_regenerates_each_raid()
	_finish()


# --- Tests ------------------------------------------------------------------


func _test_lock_state_helpers() -> void:
	var graph = DungeonGraphScript.new()
	_check(not graph.has_lock(), "a fresh board has no lock")
	_check(graph.key_room_id == -1, "a fresh board has no Key Room")
	_check(not graph.is_lock_edge(11, 15), "no edge is locked yet")
	_check(graph.set_lock(11, 15, 1), "install the one lock")
	_check(graph.has_lock(), "the lock state is set")
	_check(graph.is_lock_edge(11, 15) and graph.is_lock_edge(15, 11), "the lock is edge-order blind")
	_check(graph.is_key_room(1) and not graph.is_key_room(2), "only one Key Room is marked")
	_check(graph.lock_other_room(11) == 15, "the far room is known from one endpoint")
	_check(graph.lock_other_room(1) == -1, "a non-endpoint has no far room")
	_check(not graph.set_lock(1, 5, 1), "a second lock is refused")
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
	var gold_before: int = run.gold
	_check(not build.buy_lock(0, 1), "the Entrance's edge has no room to hide a key")
	_check(not build.last_error.is_empty(), "the refusal reports why the key side fails")
	_check(run.gold == gold_before, "a refused lock costs nothing")
	_check(build.buy_lock(11, 15), "the lock can sit on the starting zigzag's last corridor")
	_check(run.gold < gold_before, "the lock purchase spends gold")
	_check(graph.lock_edge == Vector2i(11, 15), "the lock edge is recorded sorted")
	_check(graph.key_room_id == 1, "the headless fallback key waits beside the entrance")
	_check(not graph.lock_open, "a fresh lock starts closed")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the purchased pair passes the board check")
	_check(not build.buy_lock(1, 5), "only one lock per dungeon")
	_check(not build.last_error.is_empty(), "the second-lock refusal reports the cap")

	var dead_end_graph = DungeonGraphScript.new()
	var dead_end_run = DungeonRunScript.new(0, 120)
	var dead_end_build = _build(dead_end_graph, dead_end_run)
	var dead_end_gold: int = dead_end_run.gold
	_check(not dead_end_build.buy_lock(0, 4), "a lock needs an already-built corridor")
	_check(not dead_end_build.last_error.is_empty(), "the refusal asks for the corridor first")
	_check(dead_end_run.gold == dead_end_gold, "a refused lock on a bare gap costs nothing")
	_check(dead_end_build.buy_corridor(0, 4), "buy the branch corridor")
	var branch_gold: int = dead_end_run.gold
	_check(
		dead_end_build.buy_lock(0, 4),
		"a branch lock is legal when the entrance side has a Key Room"
	)
	_check(dead_end_graph.key_room_id == 1, "the branch lock still hides its key on the entrance side")
	_check(dead_end_run.gold < branch_gold, "the branch lock spends gold after the corridor")

	var graph2 = DungeonGraphScript.new()
	var run2 = DungeonRunScript.new(0, 120)
	var build2 = _build(graph2, run2)
	_check(build2.buy_lock(1, 5), "a lock on a starting zigzag corridor is legal")
	_check(graph2.key_room_id == 1, "that lock hides its key in room 1")


## The key room is a player choice, not an auto-pick: the validator refuses
## fixed, sealed, and behind-the-door rooms and accepts any open entrance-side
## room. Headless callers may omit the room id to get the nearest legal fallback.
func _test_player_chosen_key_room() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(
		not RoomValidatorScript.key_room_error(graph, 11, 15, 0).is_empty(),
		"the fixed Entrance cannot hold the key"
	)
	_check(
		not RoomValidatorScript.key_room_error(graph, 11, 15, 3).is_empty(),
		"a sealed room cannot hold the key"
	)
	_check(
		not RoomValidatorScript.key_room_error(graph, 11, 15, 15).is_empty(),
		"the far side of the lock cannot hold the key"
	)
	_check(
		RoomValidatorScript.key_room_error(graph, 11, 15, 5).is_empty(),
		"an open entrance-side room can hold the key"
	)
	var gold_before: int = run.gold
	_check(not build.buy_lock(11, 15, 0), "a fixed key room is refused at purchase")
	_check(run.gold == gold_before, "a refused key room costs nothing")
	_check(build.buy_lock(11, 15, 5), "the player's chosen room holds the key")
	_check(graph.key_room_id == 5, "the clicked room is recorded, not the nearest one")
	_check(run.gold < gold_before, "the chosen pair spends gold")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the manually placed pair is legal")


## The key is a free marker: a Key Room keeps the normal content rules (<=4
## monster slots XOR one trap), so crowded and trapped rooms still qualify.
func _test_key_room_content_rules() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 200)
	var build = _build(graph, run)
	_check(build.buy_lock(11, 15), "buy the test lock")
	var key_room: RoomState = graph.get_room(1)
	_check(build.place_monster(1, "slime"), "the Key Room takes a guard")
	for _index in 3:
		_check(build.place_monster(1, "slime"), "the Key Room takes normal monster slots")
	_check(key_room.monsters.size() == 4, "the Key Room fills its normal four slots")
	_check(not build.place_monster(1, "slime"), "a fifth monster is refused")
	_check(not build.last_error.is_empty(), "the normal room cap reports a refusal")
	_check(not build.place_trap(1, "spike_pit"), "a monster room refuses a trap")
	_check(not build.last_error.is_empty(), "the normal XOR rule reports a refusal")
	_check(key_room.monsters.size() == 4 and key_room.trap == null, "the rejected trap changed nothing")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the crowded Key Room is legal")
	_check(not RoomValidatorScript.content_error(
		graph, 1, RoomValidatorScript.CONTENT_TRAP
	).is_empty(), "content_error applies the normal trap XOR rule")
	_check(RoomValidatorScript.is_key_room_candidate(key_room), "a crowded room still qualifies for the key")

	# A lone guard in the Key Room splits under the same cap as anywhere else.
	var split_graph = DungeonGraphScript.new()
	var split_run = DungeonRunScript.new(0, 120)
	var split_build = _build(split_graph, split_run)
	_check(split_build.buy_lock(11, 15), "the split test has its lock")
	_check(split_build.place_monster(1, "slime"), "the split test places a lone guard")
	var split_rooms: Array[int] = split_build.split_slimes()
	_check(
		split_rooms.size() == 1 and split_rooms[0] == 1,
		"a lone slime splits in the Key Room like any room"
	)
	_check(split_graph.get_room(1).monsters.size() == 2, "the Key Room ends with two slimes")
	_check(
		RoomValidatorScript.board_errors(split_graph).is_empty(),
		"the split pass leaves the Key Room legal"
	)


## Corridors are sellable in BUILD. A corridor carrying the one locked door
## cannot be sold as a link, but its lock + key pair sells back at 100% and
## leaves the corridor built so a new lock can be placed. A link that is the only
## route to the Hoard or the Key Room is refused. A starting corridor can go once
## a purchased cycle replaces its route.
func _test_corridor_sale_rules() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	var gold_before: int = run.gold
	_check(
		not RoomValidatorScript.corridor_sale_error(graph, 0, 1).is_empty(),
		"a starting cut edge is refused while it is the only Hoard route"
	)
	_check(not build.sell_corridor(0, 1), "the only Hoard route cannot be sold")
	_check(run.gold == gold_before and graph.has_corridor(0, 1), "the refused sale changes nothing")

	# 0-4-5-1 closes a cycle, so the starting 0-1 corridor becomes redundant.
	_check(build.buy_corridor(0, 4), "buy the 0-4 branch")
	_check(build.buy_corridor(4, 5), "buy the 4-5 shortcut that closes the cycle")
	_check(
		RoomValidatorScript.corridor_sale_error(graph, 0, 1).is_empty(),
		"a redundant starting corridor can be sold"
	)
	gold_before = run.gold
	_check(build.sell_corridor(0, 1), "sell the starting 0-1 corridor")
	_check(not graph.has_corridor(0, 1), "the sold corridor is gone")
	_check(run.gold > gold_before, "the corridor sale refunds gold")
	_check(graph.is_reachable(0, DungeonGraphScript.HOARD_ID), "the Hoard still has a route through the cycle")
	_check(
		RoomValidatorScript.board_errors(graph).is_empty(),
		"the board stays legal after selling a starting corridor"
	)

	# The locked corridor link itself stays unsellable, but the lock + key pair
	# sells back at 100%, clears the pair, and keeps the corridor built.
	var lock_graph = DungeonGraphScript.new()
	var lock_run = DungeonRunScript.new(0, 120)
	var lock_build = _build(lock_graph, lock_run)
	var lock_cost: int = int(_data.get_cost("lock_and_key"))
	_check(not lock_build.sell_lock(), "a board with no lock has nothing to sell back")
	_check(not lock_build.last_error.is_empty(), "the empty lock sale explains why")
	_check(lock_build.buy_lock(11, 15), "place the lock on the last starting zigzag corridor")
	_check(
		not RoomValidatorScript.corridor_sale_error(lock_graph, 11, 15).is_empty(),
		"the locked corridor link is refused"
	)
	_check(lock_build.lock_sell_refund() == lock_cost, "the lock refunds 100% of its price")
	_check(lock_build.can_sell_lock().is_empty(), "the placed lock can be sold back")
	_check(not lock_build.sell_corridor(11, 15), "BuildSystem refuses the locked corridor link")
	_check(
		lock_graph.has_corridor(11, 15) and lock_graph.has_lock(),
		"the locked corridor and door stay"
	)
	var gold_before_lock_sale: int = lock_run.gold
	_check(lock_build.sell_lock(), "the lock + key pair sells back")
	_check(
		not lock_graph.has_lock() and lock_graph.key_room_id == -1,
		"the lock and key marker clear"
	)
	_check(lock_graph.has_corridor(11, 15), "the corridor stays built after selling the lock")
	_check(
		lock_run.gold == gold_before_lock_sale + lock_cost,
		"the lock sale pays a 100% refund"
	)
	_check(
		RoomValidatorScript.board_errors(lock_graph).is_empty(),
		"the board stays legal after selling the lock"
	)
	_check(not lock_build.sell_lock(), "a sold lock cannot be sold twice")
	_check(
		lock_run.gold == gold_before_lock_sale + lock_cost,
		"the failed lock resale pays nothing"
	)
	_check(lock_build.buy_corridor(0, 4), "buy another corridor for the relocated lock")
	var gold_before_relock: int = lock_run.gold
	_check(lock_build.buy_lock(0, 4, 5), "the sold lock can be bought again on a new corridor")
	_check(
		lock_graph.lock_edge == Vector2i(0, 4) and lock_graph.key_room_id == 5,
		"the relocated lock records its new corridor and key room"
	)
	_check(
		lock_run.gold == gold_before_relock - lock_cost
			and lock_graph.has_corridor(11, 15),
		"the re-bought lock charges its price and leaves the old corridor built"
	)

	# A sale may not strand the Key Room on the far side of the door, even when
	# the Hoard has another route. Setup: remove 1-5 first, then build a detour.
	var key_graph = DungeonGraphScript.new()
	_check(key_graph.remove_corridor(1, 5), "the key-path setup removes 1-5")
	var key_run = DungeonRunScript.new(0, 120)
	var key_build = _build(key_graph, key_run)
	_check(key_build.buy_corridor(0, 4), "the key-path detour buys 0-4")
	_check(key_build.buy_corridor(4, 5), "the key-path detour buys 4-5")
	_check(key_build.buy_lock(11, 15), "the key-path test installs its lock")
	_check(key_graph.key_room_id == 1, "the key waits in room 1")
	_check(
		not RoomValidatorScript.corridor_sale_error(key_graph, 0, 1).is_empty(),
		"a corridor that strands the Key Room is refused"
	)
	_check(not key_build.sell_corridor(0, 1), "BuildSystem refuses the Key Room route")
	_check(key_graph.has_corridor(0, 1), "the Key Room keeps its only route")


func _test_blocked_edge_pathfinding() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(build.buy_lock(11, 15), "the path test has its lock")
	_check(
		PathfinderScript.find_path(graph, 0, DungeonGraphScript.HOARD_ID) == STARTING_ROUTE,
		"an unblocked query keeps the published starting route"
	)
	_check(
		PathfinderScript.find_path(graph, 0, DungeonGraphScript.HOARD_ID, graph.lock_edge).is_empty(),
		"the closed lock cuts the only route to the Hoard"
	)
	var backtrack: Array[int] = [11, 10, 6, 5, 1]
	_check(
		PathfinderScript.find_path(graph, 11, 1, graph.lock_edge) == backtrack,
		"the backtrack route avoids the locked edge"
	)


func _test_board_errors() -> void:
	var graph = DungeonGraphScript.new()
	_check(graph.set_lock(11, 15, 1), "install a legal lock")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "a legal lock has no board errors")
	graph.key_room_id = 0
	_check(
		not RoomValidatorScript.board_errors(graph).is_empty(),
		"the Entrance cannot be the Key Room"
	)
	graph.key_room_id = 15
	_check(
		not RoomValidatorScript.board_errors(graph).is_empty(),
		"the Hoard is on the wrong side of the lock"
	)
	graph.key_room_id = 1
	graph.get_room(1).trap = TrapStateScript.new(_data.get_trap_def("spike_pit"), 1)
	_check(
		RoomValidatorScript.board_errors(graph).is_empty(),
		"a trapped Key Room is legal; the key takes no slot"
	)
	graph.get_room(1).trap = null
	graph.lock_edge = Vector2i(0, 4)
	_check(
		not RoomValidatorScript.board_errors(graph).is_empty(),
		"a lock on a bare gap is a board error"
	)
	graph.clear_lock()
	graph.key_room_id = 1
	_check(
		not RoomValidatorScript.board_errors(graph).is_empty(),
		"a Key Room without a lock is a board error"
	)
	graph.clear_lock()
	graph.lock_edge = Vector2i(11, 15)
	_check(
		not RoomValidatorScript.board_errors(graph).is_empty(),
		"a lock without a Key Room is a board error"
	)


func _test_peasant_backtracks() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(build.buy_lock(11, 15), "the peasant test has its lock")
	var peasant = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [peasant]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(5, 10), heroes)
	_check(sim.start(), "the lock raid starts")
	_check(not graph.lock_open, "the door starts closed")
	_check(not graph.key_taken, "the key marker starts visible each raid")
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
	_check(
		_route_is_valid(graph, route_after_key, graph.key_room_id),
		"the key run resumes from the Key Room back to the Hoard"
	)
	_check(sim.lock_blocks_total >= 1, "the closed door stopped a hero")
	_check(sim.lock_picks_total == 0, "a peasant never picks the lock")
	_check(peasant.lock_attempts == 0, "non-wizards do not roll the pick")
	_check(sim.keys_fetched_total == 1, "one key opens the door for the raid")
	_check(graph.lock_open, "the door stays open after the key run")
	_check(graph.key_taken, "the grabbed key hides the Key Room marker")
	_check(sim.summary().get("keys_fetched", 0) == 1, "the summary reports the key run")
	_check(sim.summary().get("lock_picks", 0) == 0, "the summary reports no pick")
	_check(sim.summary().get("escaped", 0) == 1, "the peasant loots after the key run")
	graph.reset_lock()
	_check(not graph.key_taken, "the next build restores the key marker")
	_check(not graph.lock_open, "reset also re-locks the door")


## Regression: when one hero grabs the key, an ally already backtracking must
## not reroute mid-corridor. Rerouting from a point between two rooms points the
## hero diagonally across the board, straight through walls, instead of along
## corridors. Delaying the reroute until the next room centre keeps movement on
## the corridor graph (PLAN §4.1 key run).
func _test_mid_corridor_reroute() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = _build(graph, run)
	_check(build.buy_lock(11, 15), "the mid-corridor test has its lock")
	var fast = HeroStateScript.peasant(1)
	var slow = HeroStateScript.peasant(2)
	# Desync the pair so the slow hero is still between rooms 2 and 1 when the
	# fast hero reaches the Key Room and grabs the key.
	fast.speed_tiles = 1.4
	slow.speed_tiles = 1.27
	var heroes: Array[HeroState] = [fast, slow]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(5, 10), heroes)
	_check(sim.start(), "the mid-corridor raid starts")
	var key_hero: Array[int] = [-1]
	sim.key_retrieved.connect(func(hero_id: int, _room_id: int) -> void:
		key_hero[0] = hero_id
	)
	var mid_next: Dictionary = {}
	var checked: bool = false
	var guard: int = 0
	while not sim.is_finished() and guard < 20000:
		mid_next.clear()
		for hero in heroes:
			if hero.state != HeroStateScript.State.FETCH_KEY:
				continue
			if hero.position_px.distance_to(graph.room_center_px(hero.room_id)) <= 1.0:
				continue
			if hero.route_index + 1 < hero.route.size():
				mid_next[hero.id] = hero.route[hero.route_index + 1]
		sim.step()
		if not checked and sim.keys_fetched_total > 0:
			checked = true
			_check(key_hero[0] > 0, "the key-retrieval signal names the fetcher")
			var stayed: int = 0
			for hero in heroes:
				if hero.id == key_hero[0] or not mid_next.has(hero.id):
					continue
				_check(
					hero.state == HeroStateScript.State.FETCH_KEY,
					"a mid-corridor ally keeps backtracking until the next room"
				)
				_check(
					hero.route_index + 1 < hero.route.size()
					and hero.route[hero.route_index + 1] == int(mid_next[hero.id]),
					"a mid-corridor ally does not reroute before a room centre"
				)
				stayed += 1
			_check(stayed >= 1, "the key opens while an ally is still mid-corridor")
		guard += 1
	_check(guard < 20000, "the mid-corridor raid terminates")
	_check(checked, "the mid-corridor scenario reaches a key retrieval")
	_check(sim.keys_fetched_total == 1, "a delayed ally never counts a second key run")
	_check(sim.summary().get("escaped", 0) == 2, "both heroes still loot after the key")


func _test_wizard_pick() -> void:
	var pick_seed: int = _seed_for_first_roll(true)
	var miss_seed: int = _seed_for_first_roll(false)
	_check(pick_seed > 0 and miss_seed > 0, "found deterministic pick and miss seeds")

	var pick_graph = DungeonGraphScript.new()
	var pick_run = DungeonRunScript.new(0, 120)
	var pick_build = _build(pick_graph, pick_run)
	_check(pick_build.buy_lock(11, 15), "the wizard pick test has its lock")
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
	_check(miss_build.buy_lock(11, 15), "the failed pick test has its lock")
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
	_check(build.buy_lock(11, 15), "the boss test has its lock")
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
	_check(build.buy_lock(11, 15), "the regeneration test has its lock")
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


func _route_is_valid(
	graph: DungeonGraph, route: Array[int], from_id: int
) -> bool:
	if route.size() < 2:
		return false
	if route[0] != from_id or route[route.size() - 1] != DungeonGraphScript.HOARD_ID:
		return false
	for index in range(1, route.size()):
		if not graph.has_corridor(route[index - 1], route[index]):
			return false
	return true


func _finish() -> void:
	if _failures == 0:
		print("M6 logic checks passed (lock pair, explicit/fallback entrance-side Key Room, content rules, corridor sales, blocked path, wizard pick, key backtrack, regeneration).")
		quit(0)
	else:
		push_error("M6 logic checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
