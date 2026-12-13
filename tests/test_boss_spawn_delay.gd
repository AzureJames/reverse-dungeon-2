extends SceneTree

## Headless boss-intro check: regular boss waves (L5/L10/L15/L20) hold the party
## at the entrance for six seconds (180 fixed ticks) so the boss track can
## establish itself before combat starts. Regular and endless waves never hold,
## and the hold advances only the deterministic tick.
## Run: godot --headless --path . --script res://tests/test_boss_spawn_delay.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")
const WaveSpawnerScript = preload("res://scripts/systems/wave_spawner.gd")

const BOSS_LEVELS: Array[int] = [5, 10, 15, 20]
const REGULAR_LEVELS: Array[int] = [1, 2, 3, 4, 6, 9, 14, 19]

var _failures: int = 0


func _initialize() -> void:
	_test_boss_helper()
	_test_boss_levels_hold()
	_test_regular_levels_start_moving()
	_test_endless_does_not_hold()
	if _failures == 0:
		print("Boss spawn-delay checks passed (6 s hold on L5/10/15/20, none elsewhere).")
		quit(0)
	else:
		push_error("Boss spawn-delay checks failed: %d" % _failures)
		quit(1)


func _test_boss_helper() -> void:
	for level in BOSS_LEVELS:
		_check(WaveSpawnerScript.is_boss_level(level), "L%d is a boss wave" % level)
	for level in range(1, DungeonRunScript.MAX_LEVEL + 1):
		if BOSS_LEVELS.has(level):
			continue
		_check(
			not WaveSpawnerScript.is_boss_level(level),
			"L%d is not a boss wave" % level
		)
	_check(
		not WaveSpawnerScript.is_boss_level(DungeonRunScript.ENDLESS_START_LEVEL),
		"the endless start level is not a boss wave"
	)


func _test_boss_levels_hold() -> void:
	var hold: int = RaidSimScript.BOSS_SPAWN_DELAY_TICKS
	_check(hold == 6 * RaidSimScript.TICKS_PER_SECOND, "the boss intro lasts six seconds")
	for level in BOSS_LEVELS:
		var sim: RaidSim = _raid_for_level(level)
		_check(sim.start(), "the L%d raid starts" % level)
		_check(
			sim.spawn_delay_ticks == hold,
			"L%d arms the six-second intro" % level
		)
		_check(sim.spawn_hold_active(), "L%d starts held" % level)
		_check(
			_heroes_all_in_state(sim, HeroStateScript.State.SPAWN),
			"L%d heroes wait in SPAWN" % level
		)
		var entrance: Vector2 = sim.graph.room_center_px(DungeonGraph.ENTRANCE_ID)
		for _tick in hold - 1:
			sim.step()
		_check(
			sim.spawn_hold_active(),
			"L%d is still held one tick before release" % level
		)
		_check(
			sim.tick == hold - 1,
			"L%d advances only the fixed tick while held" % level
		)
		var moved: bool = false
		for hero in sim.heroes:
			if hero.position_px.distance_to(entrance) > 0.01:
				moved = true
		_check(not moved, "L%d heroes stand still during the intro" % level)
		sim.step()
		_check(not sim.spawn_hold_active(), "L%d releases after six seconds" % level)
		_check(
			_heroes_all_in_state(sim, HeroStateScript.State.ADVANCE),
			"L%d heroes advance when the intro ends" % level
		)
		var position_before: Vector2 = sim.heroes[0].position_px
		sim.step()
		_check(
			sim.heroes[0].position_px.distance_to(position_before) > 0.01,
			"L%d heroes move on the first post-intro tick" % level
		)


func _test_regular_levels_start_moving() -> void:
	for level in REGULAR_LEVELS:
		var sim: RaidSim = _raid_for_level(level)
		_check(sim.start(), "the L%d raid starts" % level)
		_check(sim.spawn_delay_ticks == 0, "L%d has no boss intro" % level)
		_check(not sim.spawn_hold_active(), "L%d is never held" % level)
		_check(
			_heroes_all_in_state(sim, HeroStateScript.State.ADVANCE),
			"L%d heroes advance immediately" % level
		)


func _test_endless_does_not_hold() -> void:
	var run: DungeonRun = DungeonRunScript.new(5, 120)
	run.endless = true
	run.level = DungeonRunScript.ENDLESS_START_LEVEL
	var heroes: Array[HeroState] = WaveSpawnerScript.spawn_endless(run.level, run.run_seed)
	var sim = RaidSimScript.new(
		DungeonGraphScript.new(), run, LootSystemScript.new(6, 10), heroes
	)
	_check(sim.start(), "the endless raid starts")
	_check(sim.spawn_delay_ticks == 0, "endless waves have no boss intro")
	_check(not sim.spawn_hold_active(), "endless heroes never wait for boss music")


func _raid_for_level(level: int) -> RaidSim:
	var run: DungeonRun = DungeonRunScript.new(9, 120)
	run.level = level
	var heroes: Array[HeroState] = WaveSpawnerScript.spawn_for_level(level, run.run_seed)
	return RaidSimScript.new(
		DungeonGraphScript.new(), run, LootSystemScript.new(6, 10), heroes
	)


func _heroes_all_in_state(sim: RaidSim, state: int) -> bool:
	for hero in sim.heroes:
		if hero.state != state:
			return false
	return true


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
