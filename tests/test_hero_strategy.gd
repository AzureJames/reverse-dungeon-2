extends SceneTree

## Headless check for the per-archetype pathing strategies (§10 PLAN.md):
## peasants and wizards roll seeded random routes, dwarves and Turtle Knights
## avoid guards, fighters charge them, and clerics copy a party member
## (random when alone).
## Run: godot --headless --path . --script res://tests/test_hero_strategy.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const PathfinderScript = preload("res://scripts/systems/pathfinder.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

## Equal-length entrance -> Hoard routes; only the room weights can decide.
const DIRECT: Array[int] = [0, 1, 2, 5, 8, 11]
const DETOUR: Array[int] = [0, 3, 6, 7, 10, 11]

var _failures: int = 0


func _initialize() -> void:
	_test_archetype_strategies()
	_test_seek_vs_avoid()
	_test_random_route()
	_test_follow_route()
	_test_sim_assigns_routes()
	if _failures == 0:
		print("Hero strategy checks passed (avoid/seek/random/follow, seeded routes).")
		quit(0)
	else:
		push_error("Hero strategy checks failed: %d" % _failures)
		quit(1)


func _test_archetype_strategies() -> void:
	_check(
		HeroStateScript.archetype(HeroStateScript.PEASANT).path_strategy
			== HeroStateScript.STRATEGY_RANDOM,
		"the peasant takes a random route"
	)
	_check(
		HeroStateScript.archetype(HeroStateScript.DWARF).path_strategy
			== HeroStateScript.STRATEGY_AVOID,
		"the dwarf avoids monsters"
	)
	_check(
		HeroStateScript.archetype(HeroStateScript.FIGHTER).path_strategy
			== HeroStateScript.STRATEGY_SEEK,
		"the fighter charges monsters"
	)
	_check(
		HeroStateScript.archetype(HeroStateScript.WIZARD).path_strategy
			== HeroStateScript.STRATEGY_RANDOM,
		"the wizard takes a random route"
	)
	_check(
		HeroStateScript.archetype(HeroStateScript.CLERIC).path_strategy
			== HeroStateScript.STRATEGY_FOLLOW,
		"the cleric follows the party"
	)
	_check(
		HeroStateScript.archetype(HeroStateScript.TURTLE_KNIGHT).path_strategy
			== HeroStateScript.STRATEGY_AVOID,
		"the Turtle Knight avoids guards"
	)
	var boss := HeroStateScript.boss(
		HeroStateScript.CLERIC, 5, 2, 2, "Cleric Boss"
	)
	_check(
		boss.path_strategy == HeroStateScript.STRATEGY_FOLLOW,
		"bosses inherit their archetype strategy"
	)


func _test_seek_vs_avoid() -> void:
	var graph: DungeonGraph = _detour_graph()
	graph.get_room(3).monsters.append(MonsterStateScript.new(_slime_def(), 3, 1))
	_check(
		PathfinderScript.find_path(graph, 0, 11) == DIRECT,
		"the default/avoiding route walks around the guard"
	)
	_check(
		PathfinderScript.find_path(
			graph, 0, 11, DungeonGraph.INVALID_EDGE, HeroState.STRATEGY_RANDOM
		) == DETOUR,
		"a baseline/random hero walks through the guard instead of detouring"
	)
	_check(
		PathfinderScript.priority_for(
			graph.get_room(3), HeroState.STRATEGY_RANDOM
		) == PathfinderScript.PRIORITY_MONSTER,
		"non-avoiding heroes use the mild guard priority"
	)
	_check(
		PathfinderScript.find_path(
			graph, 0, 11, DungeonGraph.INVALID_EDGE, HeroStateScript.STRATEGY_SEEK
		) == DETOUR,
		"a seeking fighter detours through the guard room, then heads for loot"
	)
	_check(
		PathfinderScript.priority_for(
			graph.get_room(3), HeroStateScript.STRATEGY_SEEK
		) == PathfinderScript.PRIORITY_SEEK_MONSTER,
		"seek flips the monster room into a lure"
	)
	_check(
		PathfinderScript.step_cost_for(
			graph.get_room(3), HeroStateScript.STRATEGY_SEEK
		) == 0,
		"a seeking hero enters a monster room for free"
	)
	_check(
		PathfinderScript.min_step_cost_for(HeroStateScript.STRATEGY_SEEK) == 0,
		"the seek heuristic stays admissible with a zero-cost entry"
	)
	_check(
		PathfinderScript.priority_for(graph.get_room(3))
			== PathfinderScript.PRIORITY_AVOID_MONSTER,
		"the plain graph query still reports the avoiding guard penalty"
	)


func _test_random_route() -> void:
	var graph: DungeonGraph = _full_graph()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 17
	var route_a: Array[int] = PathfinderScript.find_random_path(graph, 0, 11, rng)
	rng.seed = 17
	var route_b: Array[int] = PathfinderScript.find_random_path(graph, 0, 11, rng)
	rng.seed = 18
	var route_c: Array[int] = PathfinderScript.find_random_path(graph, 0, 11, rng)
	var shortest: Array[int] = PathfinderScript.find_path(graph, 0, 11)
	_check(route_a == route_b, "the same seed replays a random route")
	_check(route_a != route_c, "a different seed rolls a different route")
	_check(
		route_a.size() >= shortest.size()
			and route_a.size() <= shortest.size() + PathfinderScript.RANDOM_DETOUR_ROOMS,
		"the random walk is bounded to the shortest route plus the detour budget"
	)
	_check(_is_valid_route(graph, route_a, 0, 11), "the random walk stays on corridors and reaches the Hoard")
	graph.lock_edge = Vector2i(8, 11)
	var blocked: Array[int] = PathfinderScript.find_random_path(
		graph, 0, 11, rng, graph.lock_edge
	)
	_check(
		_is_valid_route(graph, blocked, 0, 11, graph.lock_edge),
		"a random-walk key-era route respects a blocked edge"
	)


func _test_follow_route() -> void:
	var graph: DungeonGraph = _full_graph()
	var peasant: HeroState = HeroStateScript.archetype(HeroStateScript.PEASANT)
	var cleric: HeroState = HeroStateScript.archetype(HeroStateScript.CLERIC)
	var sim = RaidSimScript.new(
		graph, DungeonRunScript.new(1, 120), LootSystemScript.new(7, 10),
		[peasant, cleric] as Array[HeroState]
	)
	_check(sim.start(), "a party with a leader and a cleric starts")
	_check(cleric.route == peasant.route, "the cleric copies the party member's route")

	var solo: HeroState = HeroStateScript.archetype(HeroStateScript.CLERIC)
	var solo_sim = RaidSimScript.new(
		graph, DungeonRunScript.new(1, 120), LootSystemScript.new(7, 10),
		[solo] as Array[HeroState]
	)
	_check(solo_sim.start(), "a lone cleric starts")
	_check(
		solo.route.size() > 5 and _is_valid_route(graph, solo.route, 0, 11),
		"a cleric with no party falls back to a random route"
	)


func _test_sim_assigns_routes() -> void:
	var graph: DungeonGraph = _detour_graph()
	graph.get_room(3).monsters.append(MonsterStateScript.new(_slime_def(), 3, 1))
	var peasant: HeroState = HeroStateScript.archetype(HeroStateScript.PEASANT)
	var dwarf: HeroState = HeroStateScript.archetype(HeroStateScript.DWARF)
	var fighter: HeroState = HeroStateScript.archetype(HeroStateScript.FIGHTER)
	var sim = RaidSimScript.new(
		graph, DungeonRunScript.new(7, 120), LootSystemScript.new(7, 10),
		[peasant, dwarf, fighter] as Array[HeroState]
	)
	_check(sim.start(), "a mixed party starts")
	_check(
		_is_valid_route(graph, peasant.route, 0, 11),
		"RaidSim gives the peasant a valid seeded random route"
	)
	_check(dwarf.route == DIRECT, "RaidSim gives the dwarf the same avoiding route")
	_check(fighter.route == DETOUR, "RaidSim gives the fighter the guard-charging route")


func _detour_graph() -> DungeonGraph:
	var graph: DungeonGraph = DungeonGraphScript.new()
	for edge in [[0, 3], [3, 6], [6, 7], [7, 10], [10, 11]]:
		graph.add_corridor(edge[0], edge[1])
	graph.get_room(3).unlocked = true
	return graph


func _full_graph() -> DungeonGraph:
	var graph: DungeonGraph = DungeonGraphScript.new()
	for room_id in graph.room_ids():
		for neighbor_id in graph.neighbors(room_id):
			if neighbor_id > room_id:
				graph.add_corridor(room_id, neighbor_id)
	return graph


func _slime_def() -> MonsterDef:
	return MonsterDefScript.from_dict({
		"id": "slime", "name": "Slime", "role": "growth", "hp": 25,
		"attack": 3, "speed": "slow", "attack_interval": 1.2,
		"trait": "splits", "cost": 15, "splits_when_alone": true, "regen": 0.0,
	})


func _is_valid_route(
	graph: DungeonGraph,
	route: Array[int],
	from_id: int,
	to_id: int,
	blocked_edge: Vector2i = DungeonGraph.INVALID_EDGE
) -> bool:
	if route.is_empty() or route[0] != from_id or route[route.size() - 1] != to_id:
		return false
	for index in range(1, route.size()):
		var a: int = route[index - 1]
		var b: int = route[index]
		if not graph.has_corridor(a, b):
			return false
		if blocked_edge == Vector2i(mini(a, b), maxi(a, b)):
			return false
	return true


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
