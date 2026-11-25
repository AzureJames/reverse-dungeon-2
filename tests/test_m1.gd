extends SceneTree

## Headless M1 acceptance check: deterministic A*, the L1-L20 wave table, loot,
## and the raid sim where a hero walks Entrance -> Hoard, steals `7g x level`,
## and teleports out.
## Run: godot --headless --path . --script res://tests/test_m1.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const PathfinderScript = preload("res://scripts/systems/pathfinder.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")
const WaveSpawnerScript = preload("res://scripts/systems/wave_spawner.gd")

const STARTING_ROUTE := [0, 1, 2, 5, 8, 11]

var _failures: int = 0


func _initialize() -> void:
	_test_corridor_neighbors()
	_test_pathfinder()
	_test_tie_break()
	_test_waves()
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
	_check(graph.corridor_neighbors(2) == [1, 5], "room 2 links to 1 and 5")
	_check(graph.corridor_neighbors(11) == [8], "the hoard links back to room 8")
	_check(graph.corridor_neighbors(3).is_empty(), "room 3 has no corridor yet")
	_check(graph.is_reachable(0, 11), "the hoard is reachable at start")
	_check(not graph.is_reachable(0, 3), "room 3 is not reachable at start")
	graph.add_corridor(0, 3)
	_check(graph.is_reachable(0, 3), "a bought corridor makes room 3 reachable")


func _test_pathfinder() -> void:
	var graph = DungeonGraphScript.new()
	var path: Array[int] = PathfinderScript.find_path(graph, 0, 11)
	_check(path == STARTING_ROUTE, "A* follows the starting L to the hoard")
	var reverse: Array[int] = PathfinderScript.find_path(graph, 11, 0)
	_check(reverse == [11, 8, 5, 2, 1, 0], "A* walks the route backwards too")
	var same: Array[int] = PathfinderScript.find_path(graph, 5, 5)
	_check(same == [5], "a room paths to itself")
	_check(PathfinderScript.find_path(graph, 0, 99).is_empty(), "missing target has no path")
	graph.add_corridor(0, 3)
	graph.get_room(3).unlocked = true
	var opened: Array[int] = PathfinderScript.find_path(graph, 3, 11)
	_check(opened == [3, 0, 1, 2, 5, 8, 11], "a new corridor extends the hero route")


func _test_tie_break() -> void:
	var graph = DungeonGraphScript.new()
	graph.add_corridor(0, 3)
	graph.add_corridor(1, 4)
	graph.add_corridor(3, 4)
	var path: Array[int] = PathfinderScript.find_path(graph, 0, 4)
	_check(path == [0, 1, 4], "equal-cost routes resolve to the lowest room id")


func _test_waves() -> void:
	var l1: Array[HeroState] = WaveSpawnerScript.spawn_for_level(1)
	_check(l1.size() == 2, "L1 sends two heroes")
	_check(l1[0].def_id == "h1" and l1[1].def_id == "h1", "L1 is peasants only")
	_check(l1[0].display_name == "Peasant", "the L1 raider is named")
	_check(l1[0].max_hp == 20 and l1[0].attack == 2, "L1 uses the base peasant statline")
	_check(l1[0].level == 1, "L1 heroes carry level 1 for theft")

	var l2: Array[HeroState] = WaveSpawnerScript.spawn_for_level(2)
	_check(l2.size() == 3, "L2 adds one body")
	_check(l2[0].def_id == "h1" and l2[2].def_id == "h1", "L2 is still peasants only")
	_check(l2[0].max_hp == 20 and l2[0].attack == 2, "L2 stays in the base onboarding window")

	var l3: Array[HeroState] = WaveSpawnerScript.spawn_for_level(3)
	_check(l3.size() == 2, "L3 is a two-hero party")
	_check(l3[0].def_id == "h5" and l3[1].def_id == "h1", "L3 is dwarf + peasant")
	_check(l3[0].max_hp == 65 and l3[0].attack == 4, "the L3 dwarf is the tank statline")
	_check(is_equal_approx(l3[0].detect, 0.75), "the dwarf is the dedicated trap detector")

	var l4: Array[HeroState] = WaveSpawnerScript.spawn_for_level(4)
	_check(l4.size() == 3, "L4 grows back to three heroes")
	_check(l4[0].def_id == "h2", "L4 introduces the fighter")
	_check(l4[1].def_id == "h1" and l4[2].def_id == "h1", "L4 fields a fighter plus peasants")
	_check(l4[0].max_hp == 49 and l4[0].attack == 5, "the L4 fighter uses the x1.08 scalar")
	_check(
		is_equal_approx(HeroStateScript.scale_for(4), 1.08),
		"the level scalar starts at 1.08 on L4"
	)
	_check(
		is_equal_approx(HeroStateScript.scale_for(5), 1.16),
		"the early tier leaves the L5 scalar at x1.16"
	)
	_check(
		is_equal_approx(HeroStateScript.scale_for(6), 1.364),
		"the early tier adds 10% from L6"
	)
	_check(
		is_equal_approx(HeroStateScript.scale_for(10), 1.716),
		"L10 shares the early tier"
	)
	_check(
		is_equal_approx(HeroStateScript.scale_for(11), 2.46),
		"the mid tier adds 50% from L11"
	)
	_check(
		is_equal_approx(HeroStateScript.scale_for(19), 3.42),
		"the mid tier holds through L19"
	)

	var l5: Array[HeroState] = WaveSpawnerScript.spawn_for_level(5)
	_check(l5.size() == 3, "L5 is the boss and two fighters")
	var boss: HeroState = l5[0]
	_check(boss.is_boss, "L5 leads with a boss")
	_check(boss.display_name == "Peasant Boss", "the L5 boss is the peasant boss")
	_check(boss.max_hp == 60 and boss.attack == 4, "the boss trades the scalar for 3x HP / 2x ATK")
	_check(l5[1].def_id == "h2" and l5[2].def_id == "h2", "the L5 escorts are fighters")
	_check(l5[1].max_hp == 52 and l5[1].attack == 6, "L5 escorts use the x1.16 scalar")

	var l6: Array[HeroState] = WaveSpawnerScript.spawn_for_level(6)
	_check(l6.size() == 3, "L6 opens the full-roster window")
	_check(_all_known_archetypes(l6), "L6 draws from the five §10 archetypes")
	_check(_all_at_level(l6, 6) and not l6[0].is_boss, "L6 draws are scaled non-boss heroes")
	_check(
		_ids(WaveSpawnerScript.spawn_for_level(6, 12345))
		== _ids(WaveSpawnerScript.spawn_for_level(6, 12345)),
		"the same run seed repeats the L6 draw"
	)

	var l10: Array[HeroState] = WaveSpawnerScript.spawn_for_level(10)
	_check(l10.size() == 5, "L10 is a five-hero boss wave")
	_check(l10[0].display_name == "Fighter Boss", "L10 promotes the fighter")
	_check(
		l10[0].max_hp == 99 and l10[0].attack == 11,
		"the L10 boss takes the 10% early tier after its 2x/2x multipliers"
	)
	_check(_all_known_archetypes(l10) and _all_at_level(l10, 10), "L10 escorts are scaled draws")
	_check(not l10[1].is_boss and not l10[4].is_boss, "L10 has exactly one boss")
	_check(not l10[0].elite, "bosses are never elite variants")

	var l15: Array[HeroState] = WaveSpawnerScript.spawn_for_level(15)
	_check(l15.size() == 6, "L15 is a six-hero boss wave")
	_check(l15[0].display_name == "Dwarf Boss", "L15 promotes the dwarf")
	_check(
		l15[0].max_hp == 390 and l15[0].attack == 6,
		"the L15 boss takes the 50% mid tier after its 4x HP multiplier"
	)

	var l20: Array[HeroState] = WaveSpawnerScript.spawn_for_level(20)
	_check(l20.size() == 7, "L20 is the final seven-hero wave")
	_check(l20[0].display_name == "Wizard Final Boss", "L20 ends on the wizard final boss")
	_check(
		l20[0].max_hp == 95 and l20[0].attack == 53,
		"the final boss takes the 75% tier after its 3x/3x multipliers"
	)
	_check(
		is_equal_approx(HeroStateScript.scale_for(20), 4.13),
		"the level scalar reaches x4.13 at L20"
	)

	var repeat: Array[HeroState] = WaveSpawnerScript.spawn_for_level(4)
	var deterministic: bool = repeat.size() == l4.size()
	for index in mini(repeat.size(), l4.size()):
		deterministic = deterministic \
			and repeat[index].def_id == l4[index].def_id \
			and repeat[index].display_name == l4[index].display_name \
			and repeat[index].max_hp == l4[index].max_hp \
			and repeat[index].attack == l4[index].attack
	_check(deterministic, "the same level always spawns the same party")
	_check(WaveSpawnerScript.spawn_for_level(0).size() == 2, "levels below 1 clamp to L1")
	_check(WaveSpawnerScript.spawn_for_level(99).size() == 7, "levels above 20 clamp to L20")

	var run = DungeonRunScript.new(0, 0)
	_check(run.advance_level() == 2, "advancing leaves level 1 for level 2")
	run.level = DungeonRunScript.MAX_LEVEL
	_check(run.advance_level() == DungeonRunScript.MAX_LEVEL, "the level advance caps at 20")


func _test_loot() -> void:
	var run = DungeonRunScript.new(0, 120)
	var loot = LootSystemScript.new(7, 10)
	_check(loot.theft_for(1) == 7, "level 1 steals 7g")
	_check(loot.theft_for(4) == 28, "level 4 steals 28g")
	_check(loot.theft_for(0) == 0, "level 0 steals nothing")
	_check(loot.steal(run, 1) == 7, "a looting hero takes 7g")
	_check(run.gold == 113, "the hoard drops to 113g")
	var poor = DungeonRunScript.new(0, 3)
	_check(loot.steal(poor, 4) == 3, "theft is capped by the hoard")
	_check(poor.gold == 0, "an empty hoard cannot go negative")
	_check(loot.steal(poor, 1) == 0, "looting an empty hoard steals nothing")


func _test_raid() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var loot = LootSystemScript.new(7, 10)
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, loot, heroes)
	var finished_count := [0]
	var final_summary := [{}]
	sim.raid_finished.connect(func(summary: Dictionary) -> void:
		finished_count[0] += 1
		final_summary[0] = summary
	)
	_check(sim.start(), "the raid starts on the starting L")
	_check(hero.route == STARTING_ROUTE, "the hero is routed entrance -> hoard")
	_check(hero.state == HeroStateScript.State.ADVANCE, "the hero starts advancing")
	_check(hero.position_px == graph.room_center_px(0), "the hero spawns at the entrance")

	sim.step()
	_check(sim.tick == 1, "the sim advances one tick")
	_check(not sim.is_finished(), "the hero does not teleport on tick one")
	_check(hero.route_index == 0, "the hero is still walking to room 1")

	var ticks: int = 1
	while hero.route_index < 1 and ticks < 2000:
		sim.step()
		ticks += 1
	_check(hero.room_id == 1, "the hero walks into room 1")
	_check(
		hero.position_px.distance_to(graph.room_center_px(1)) < 0.01,
		"room arrival lands on the room centre"
	)

	while not sim.is_finished() and ticks < 2000:
		sim.step()
		ticks += 1
	_check(sim.is_finished(), "the raid finishes when the hero exits")
	_check(ticks > 100 and ticks < 900, "the walk takes a sensible number of ticks")
	_check(run.gold == 113, "the hoard pays 7g for the level-1 theft")
	_check(hero.room_id == 11, "the hero reaches the hoard")
	_check(hero.state == HeroStateScript.State.EXIT, "the hero teleports out")
	_check(hero.theft_gold == 7, "the hero's theft is recorded")
	_check(sim.theft_total == 7, "the raid totals 7g stolen")
	_check(sim.escaped_total == 1, "one hero escaped with loot")
	_check(finished_count[0] == 1, "the raid emits exactly one end signal")
	_check(int(final_summary[0].get("theft", -1)) == 7, "the summary reports the theft")
	_check(int(final_summary[0].get("tick", -1)) == ticks, "the summary reports the end tick")

	var graph2 = DungeonGraphScript.new()
	var run2 = DungeonRunScript.new(0, 120)
	var hero2 = HeroStateScript.peasant(1)
	var heroes2: Array[HeroState] = [hero2]
	var sim2 = RaidSimScript.new(graph2, run2, LootSystemScript.new(7, 10), heroes2)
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
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(not sim.start(), "a sealed board refuses to start the raid")
	_check(not sim.is_finished(), "a refused raid stays unstarted")
	_check(not sim.last_error.is_empty(), "the refusal explains the missing route")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)


func _ids(wave: Array[HeroState]) -> Array[String]:
	var ids: Array[String] = []
	for hero in wave:
		ids.append(hero.def_id)
	return ids


func _all_known_archetypes(wave: Array[HeroState]) -> bool:
	for hero in wave:
		if not ["h1", "h2", "h3", "h4", "h5"].has(hero.def_id):
			return false
	return true


func _all_at_level(wave: Array[HeroState], level: int) -> bool:
	for hero in wave:
		if hero.level != level:
			return false
	return true
