extends SceneTree

## Headless M1 acceptance check: deterministic A*, the L1-L20 wave table, loot,
## and the raid sim where a hero walks Entrance -> Hoard, steals its level-scaled
## share, and teleports out.
## Run: godot --headless --path . --script res://tests/test_m1.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const PathfinderScript = preload("res://scripts/systems/pathfinder.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")
const WaveSpawnerScript = preload("res://scripts/systems/wave_spawner.gd")

const STARTING_ROUTE := [0, 1, 5, 6, 10, 11, 15]

var _failures: int = 0
var _data: Node = null


func _initialize() -> void:
	_data = root.get_node_or_null("DataDB")
	_check(_data != null, "DataDB autoload supplies the economy rates")
	_test_corridor_neighbors()
	_test_pathfinder()
	_test_tie_break()
	_test_waves()
	_test_early_weaken()
	_test_loot()
	_test_raid()
	_test_unreachable()
	if _failures == 0:
		print("M1 logic checks passed (A*, wave table, loot, raid teleport-out).")
		quit(0)
	else:
		push_error("M1 logic checks failed: %d" % _failures)
		quit(1)


func _test_corridor_neighbors() -> void:
	var graph = DungeonGraphScript.new()
	_check(graph.corridor_neighbors(0) == [1], "room 0 links only to room 1 at start")
	_check(graph.corridor_neighbors(6) == [5, 10], "room 6 links to 5 and 10 on the zigzag")
	_check(graph.corridor_neighbors(15) == [11], "the hoard links back to room 11")
	_check(graph.corridor_neighbors(4).is_empty(), "room 4 has no corridor yet")
	_check(graph.is_reachable(0, 15), "the hoard is reachable at start")
	_check(not graph.is_reachable(0, 4), "room 4 is not reachable at start")
	graph.add_corridor(0, 4)
	_check(graph.is_reachable(0, 4), "a bought corridor makes room 4 reachable")


func _test_pathfinder() -> void:
	var graph = DungeonGraphScript.new()
	var path: Array[int] = PathfinderScript.find_path(graph, 0, 15)
	_check(path == STARTING_ROUTE, "A* follows the starting zigzag to the hoard")
	var reverse: Array[int] = PathfinderScript.find_path(graph, 15, 0)
	_check(reverse == [15, 11, 10, 6, 5, 1, 0], "A* walks the route backwards too")
	var same: Array[int] = PathfinderScript.find_path(graph, 4, 4)
	_check(same == [4], "a room paths to itself")
	_check(PathfinderScript.find_path(graph, 0, 99).is_empty(), "missing target has no path")
	graph.add_corridor(0, 4)
	graph.get_room(4).unlocked = true
	var opened: Array[int] = PathfinderScript.find_path(graph, 4, 15)
	_check(opened == [4, 0, 1, 5, 6, 10, 11, 15], "a new corridor extends the hero route")


func _test_tie_break() -> void:
	var graph = DungeonGraphScript.new()
	graph.add_corridor(0, 4)
	graph.add_corridor(1, 5)
	graph.add_corridor(4, 5)
	var path: Array[int] = PathfinderScript.find_path(graph, 0, 5)
	_check(path == [0, 1, 5], "equal-cost routes resolve to the lowest room id")


func _test_waves() -> void:
	var l1: Array[HeroState] = WaveSpawnerScript.spawn_for_level(1)
	_check(l1.size() == 2, "L1 sends two heroes")
	_check(
		TestHelpers.ids(l1) == [HeroStateScript.PEASANT, HeroStateScript.PEASANT],
		"L1 is peasants only"
	)
	_check(_stats_match_archetype(l1[0]), "L1 uses the base peasant statline")
	_check(l1[0].level == 1, "L1 heroes carry level 1 for theft")

	var l2: Array[HeroState] = WaveSpawnerScript.spawn_for_level(2)
	_check(l2.size() == 3, "L2 adds one body")
	_check(
		l2[0].def_id == HeroStateScript.PEASANT
			and l2[2].def_id == HeroStateScript.PEASANT,
		"L2 is still peasants only"
	)
	_check(_stats_match_archetype(l2[0]), "L2 stays in the base onboarding window")

	var l3: Array[HeroState] = WaveSpawnerScript.spawn_for_level(3)
	_check(l3.size() == 2, "L3 is a two-hero party")
	_check(
		l3[0].def_id == HeroStateScript.DWARF
			and l3[1].def_id == HeroStateScript.PEASANT,
		"L3 is dwarf + peasant"
	)
	_check(_stats_match_archetype(l3[0]), "the L3 dwarf uses its base statline")
	_check(l3[0].detect > l1[0].detect, "the dwarf is the dedicated trap detector")

	var l4: Array[HeroState] = WaveSpawnerScript.spawn_for_level(4)
	_check(l4.size() == 3, "L4 grows back to three heroes")
	_check(l4[0].def_id == HeroStateScript.FIGHTER, "L4 introduces the fighter")
	_check(
		l4[1].def_id == HeroStateScript.PEASANT
			and l4[2].def_id == HeroStateScript.PEASANT,
		"L4 fields a fighter plus peasants"
	)
	_check(_stats_match_archetype(l4[0]), "L4 scales the fighter from its archetype statline")
	# The scalar is behavioural rather than a frozen number: flat through the
	# onboarding window, then rising at each tier boundary.
	_check(
		is_equal_approx(
			HeroStateScript.scale_for(WaveSpawnerScript.MIN_LEVEL),
			HeroStateScript.scale_for(HeroStateScript.ONBOARDING_LAST_LEVEL)
		),
		"the onboarding window has no level scalar"
	)
	_check(
		HeroStateScript.scale_for(HeroStateScript.ONBOARDING_LAST_LEVEL + 1)
			> HeroStateScript.scale_for(HeroStateScript.ONBOARDING_LAST_LEVEL),
		"the scalar starts after the onboarding window"
	)
	var last_scale: float = HeroStateScript.scale_for(WaveSpawnerScript.MIN_LEVEL)
	for level in range(WaveSpawnerScript.MIN_LEVEL + 1, DungeonRunScript.MAX_LEVEL + 1):
		var scale: float = HeroStateScript.scale_for(level)
		_check(scale >= last_scale, "the level scalar never shrinks")
		last_scale = scale
	_check(
		HeroStateScript.scale_for(HeroStateScript.TIER_EARLY_LAST_LEVEL + 1)
			> HeroStateScript.scale_for(HeroStateScript.TIER_EARLY_LAST_LEVEL),
		"the late tier ramps up after L10"
	)
	_check(
		HeroStateScript.scale_for(DungeonRunScript.MAX_LEVEL)
			> HeroStateScript.scale_for(DungeonRunScript.MAX_LEVEL - 1),
		"the final level still steps up"
	)

	var l5: Array[HeroState] = WaveSpawnerScript.spawn_for_level(5)
	_check(l5.size() == 3, "L5 is the boss and two fighters")
	var boss: HeroState = l5[0]
	_check(boss.is_boss, "L5 leads with a boss")
	_check(boss.def_id == HeroStateScript.PEASANT, "the L5 boss is the peasant boss")
	_check(_beats_baseline_stats(boss), "the boss trades the scalar for its table multipliers")
	_check(
		l5[1].def_id == HeroStateScript.FIGHTER
			and l5[2].def_id == HeroStateScript.FIGHTER,
		"the L5 escorts are fighters"
	)
	_check(_stats_match_archetype(l5[1]), "L5 escorts use the level scalar")

	var l6: Array[HeroState] = WaveSpawnerScript.spawn_for_level(6)
	_check(l6.size() == WaveSpawnerScript.PARTY_SIZES[6], "L6 opens the full-roster window")
	_check(_all_known_archetypes(l6), "L6 draws from the known Â§10 archetypes")
	_check(TestHelpers.all_at_level(l6, 6) and not l6[0].is_boss, "L6 draws are scaled non-boss heroes")
	_check(
		TestHelpers.ids(WaveSpawnerScript.spawn_for_level(6, 12345))
			== TestHelpers.ids(WaveSpawnerScript.spawn_for_level(6, 12345)),
		"the same run seed repeats the L6 draw"
	)

	var l10: Array[HeroState] = WaveSpawnerScript.spawn_for_level(10)
	_check(l10.size() == WaveSpawnerScript.PARTY_SIZES[10], "L10 is a boss wave")
	_check(
		l10[0].is_boss and l10[0].def_id == HeroStateScript.WIZARD,
		"L10 promotes the wizard"
	)
	_check(_beats_baseline_stats(l10[0]), "the wizard boss takes its table multipliers")
	_check(_all_known_archetypes(l10) and TestHelpers.all_at_level(l10, 10), "L10 escorts are scaled draws")
	_check(not l10[1].is_boss and not l10[4].is_boss, "L10 has exactly one boss")
	_check(not l10[0].elite, "bosses are never elite variants")

	var l15: Array[HeroState] = WaveSpawnerScript.spawn_for_level(15)
	_check(l15.size() == WaveSpawnerScript.PARTY_SIZES[15], "L15 is a boss wave")
	_check(
		l15[0].is_boss and l15[0].def_id == HeroStateScript.DWARF,
		"L15 promotes the dwarf"
	)
	_check(_beats_baseline_stats(l15[0]), "the dwarf boss takes its table multipliers")

	var l20: Array[HeroState] = WaveSpawnerScript.spawn_for_level(20)
	_check(l20.size() == WaveSpawnerScript.PARTY_SIZES[20], "L20 is the final wave")
	_check(
		l20[0].is_boss and l20[0].def_id == HeroStateScript.FIGHTER,
		"L20 ends on the fighter final boss"
	)
	_check(_beats_baseline_stats(l20[0]), "the final boss takes its table multipliers")

	var repeat: Array[HeroState] = WaveSpawnerScript.spawn_for_level(4)
	var deterministic: bool = repeat.size() == l4.size()
	for index in mini(repeat.size(), l4.size()):
		deterministic = deterministic \
			and repeat[index].def_id == l4[index].def_id \
			and repeat[index].level == l4[index].level \
			and repeat[index].is_boss == l4[index].is_boss
	_check(deterministic, "the same level always spawns the same party")
	_check(
		WaveSpawnerScript.spawn_for_level(WaveSpawnerScript.MIN_LEVEL - 1).size()
			== WaveSpawnerScript.spawn_for_level(WaveSpawnerScript.MIN_LEVEL).size(),
		"levels below the minimum clamp to the first wave"
	)
	_check(
		WaveSpawnerScript.spawn_for_level(WaveSpawnerScript.MAX_LEVEL + 1).size()
			== WaveSpawnerScript.spawn_for_level(WaveSpawnerScript.MAX_LEVEL).size(),
		"levels above the maximum clamp to the final wave"
	)

	var run = DungeonRunScript.new(0, 0)
	_check(run.advance_level() == 2, "advancing leaves level 1 for level 2")
	run.level = DungeonRunScript.MAX_LEVEL
	_check(run.advance_level() == DungeonRunScript.MAX_LEVEL, "the level advance caps at 20")


func _test_early_weaken() -> void:
	# Levels 1-10 field 10% weaker HP/ATK; L11+ and Turtle Knight are untouched.
	_check(
		is_equal_approx(HeroStateScript.early_weaken_for(1), 0.9),
		"L1 enemies take the 10% weaken"
	)
	_check(
		is_equal_approx(HeroStateScript.early_weaken_for(10), 0.9),
		"L10 enemies take the 10% weaken"
	)
	_check(
		is_equal_approx(HeroStateScript.early_weaken_for(11), 1.0),
		"L11 enemies are no longer weakened"
	)
	var l1_peasant: HeroState = HeroStateScript.peasant(1)
	_check(
		l1_peasant.max_hp == 18 and l1_peasant.attack == 2,
		"L1 peasants are 10% weaker (18 HP; ATK rounds back to 2)"
	)
	var l4_fighter: HeroState = HeroStateScript.archetype(HeroStateScript.FIGHTER, 4)
	_check(
		l4_fighter.max_hp == roundi(45.0 * 1.08 * 0.9),
		"L4 fighters keep the level scalar plus the weaken"
	)
	var l11_peasant: HeroState = HeroStateScript.peasant(11)
	_check(
		l11_peasant.max_hp == roundi(20.0 * HeroStateScript.scale_for(11)),
		"L11 peasants are not weakened"
	)
	var turtle: HeroState = HeroStateScript.archetype(HeroStateScript.TURTLE_KNIGHT, 1)
	_check(
		turtle.max_hp == 80 and turtle.attack == 5,
		"Turtle Knight is exempt from the weaken"
	)
	var l5_boss: HeroState = WaveSpawnerScript.spawn_for_level(5)[0]
	_check(
		l5_boss.max_hp == 70 and l5_boss.attack == 4,
		"the L5 boss is weakened with its level, then takes the boss buff (70 HP)"
	)
	var l15_boss: HeroState = WaveSpawnerScript.spawn_for_level(15)[0]
	_check(
		l15_boss.max_hp == 439 and l15_boss.attack == 6,
		"L15 bosses are not weakened but do take the boss buff (439 HP / 6 ATK)"
	)
	var l20_boss: HeroState = WaveSpawnerScript.spawn_for_level(20)[0]
	_check(
		l20_boss.max_hp == 395 and l20_boss.attack == 39,
		"the final boss takes the +30% HP / +15% ATK boss buff (395 HP / 39 ATK)"
	)


func _loot() -> LootSystem:
	if _data == null:
		return LootSystemScript.new(0, 0)
	return LootSystemScript.new(
		_data.get_theft_per_hero_level(), _data.get_bounty_per_hero_level()
	)


func _theft_rate() -> int:
	return 0 if _data == null else _data.get_theft_per_hero_level()


func _test_loot() -> void:
	var run = DungeonRunScript.new(0, 120)
	var loot = _loot()
	var rate: int = _theft_rate()
	var gold_start: int = run.gold
	var one_share: int = loot.theft_for(1)
	_check(one_share == rate, "level 1 steals one level-rate")
	_check(loot.theft_for(4) == rate * 4, "theft scales with hero level")
	_check(loot.theft_for(0) == 0, "level 0 steals nothing")
	_check(loot.steal(run, 1) == one_share, "a looting hero takes its share")
	_check(run.gold == gold_start - one_share, "the hoard pays the theft")
	var poor_gold: int = mini(loot.theft_for(4), maxi(0, gold_start - one_share))
	var poor = DungeonRunScript.new(0, poor_gold)
	_check(loot.steal(poor, 4) == mini(loot.theft_for(4), poor_gold), "theft is capped by the hoard")
	_check(poor.gold == 0, "an empty hoard cannot go negative")
	_check(loot.steal(poor, 1) == 0, "looting an empty hoard steals nothing")


func _test_raid() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var gold_start: int = run.gold
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var loot: LootSystem = _loot()
	var sim = RaidSimScript.new(graph, run, loot, heroes)
	var finished_count := [0]
	var final_summary := [{}]
	sim.raid_finished.connect(func(summary: Dictionary) -> void:
		finished_count[0] += 1
		final_summary[0] = summary
	)
	_check(sim.start(), "the raid starts on the starting L")
	_check(hero.route.size() >= 2 and hero.route.front() == 0, "the hero gets an initial fog route from the entrance")
	_check(hero.state == HeroStateScript.State.ADVANCE, "the hero starts advancing")
	_check(hero.position_px == graph.room_center_px(0), "the hero spawns at the entrance")

	sim.step()
	_check(sim.tick == 1, "the sim advances one tick")
	_check(not sim.is_finished(), "the hero does not teleport on tick one")
	_check(hero.route_index == 0, "the hero is still walking to the next room")

	var ticks: int = 1
	while hero.route_index < 1 and ticks < 2000:
		sim.step()
		ticks += 1
	_check(hero.room_id == hero.route[1], "the hero walks into the next room")
	_check(
		hero.position_px.distance_to(graph.room_center_px(hero.room_id)) < 0.01,
		"room arrival lands on the room centre"
	)

	while not sim.is_finished() and ticks < 2000:
		sim.step()
		ticks += 1
	_check(sim.is_finished(), "the raid finishes when the hero exits")
	_check(ticks > 100 and ticks < 900, "the walk takes a sensible number of ticks")
	var expected_theft: int = loot.theft_for(hero.level)
	_check(run.gold == gold_start - expected_theft, "the hoard pays the level-1 theft")
	_check(hero.room_id == 15, "the hero reaches the hoard")
	_check(hero.state == HeroStateScript.State.EXIT, "the hero teleports out")
	_check(hero.theft_gold == expected_theft, "the hero's theft is recorded")
	_check(sim.theft_total == expected_theft, "the raid totals the stolen share")
	_check(sim.escaped_total == 1, "one hero escaped with loot")
	_check(finished_count[0] == 1, "the raid emits exactly one end signal")
	_check(
		int(final_summary[0].get("theft", -1)) == expected_theft,
		"the summary reports the theft"
	)
	_check(int(final_summary[0].get("tick", -1)) == ticks, "the summary reports the end tick")

	var graph2 = DungeonGraphScript.new()
	var run2 = DungeonRunScript.new(0, 120)
	var hero2 = HeroStateScript.peasant(1)
	var heroes2: Array[HeroState] = [hero2]
	var sim2 = RaidSimScript.new(graph2, run2, _loot(), heroes2)
	_check(sim2.start(), "a second identical raid starts")
	var ticks2: int = 0
	while not sim2.is_finished() and ticks2 < 2000:
		sim2.step()
		ticks2 += 1
	_check(ticks2 == ticks, "same board and speed produce the same tick count")
	_check(sim2.summary() == sim.summary(), "same board and speed produce the same summary")


func _test_unreachable() -> void:
	var graph = DungeonGraphScript.new()
	graph.corridors.clear()
	var run = DungeonRunScript.new(0, 120)
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, _loot(), heroes)
	_check(not sim.start(), "a sealed board refuses to start the raid")
	_check(not sim.is_finished(), "a refused raid stays unstarted")
	_check(not sim.last_error.is_empty(), "the refusal explains the missing route")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)


func _all_known_archetypes(wave: Array[HeroState]) -> bool:
	var known: Array[String] = [
		HeroStateScript.PEASANT, HeroStateScript.FIGHTER, HeroStateScript.WIZARD,
		HeroStateScript.CLERIC, HeroStateScript.DWARF, HeroStateScript.TURTLE_KNIGHT
	]
	for hero in wave:
		if hero == null or not known.has(hero.def_id):
			return false
	return true


func _stats_match_archetype(hero: HeroState) -> bool:
	if hero == null:
		return false
	var baseline: HeroState = HeroStateScript.archetype(hero.def_id, hero.level)
	return hero.max_hp == baseline.max_hp and hero.attack == baseline.attack


func _beats_baseline_stats(hero: HeroState) -> bool:
	if hero == null:
		return false
	var baseline: HeroState = HeroStateScript.archetype(hero.def_id, WaveSpawnerScript.MIN_LEVEL)
	return hero.max_hp > baseline.max_hp and hero.attack >= baseline.attack
