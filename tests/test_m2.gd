extends SceneTree

## Headless M2 acceptance check: monster placement + room caps, priority
## pathfinding, combat that can kill a hero, roaming bats, and the rhythm
## ultimate's circle x bar multipliers (perfect 175%).
## Run: godot --headless --path . --script res://tests/test_m2.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const TrapDefScript = preload("res://scripts/model/trap_def.gd")
const TrapStateScript = preload("res://scripts/model/trap_state.gd")
const ItemDefScript = preload("res://scripts/model/item_def.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")
const PathfinderScript = preload("res://scripts/systems/pathfinder.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const TrapSystemScript = preload("res://scripts/systems/trap_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")
const RhythmUltimateScript = preload("res://scripts/systems/rhythm_ultimate.gd")

const COSTS := {"corridor": 15}

var _failures: int = 0


func _initialize() -> void:
	_test_roster_and_windows()
	_test_placement_and_caps()
	_test_trap_burst_flags()
	_test_traps_reset_when_raid_ends()
	_test_priority_pathfinding()
	_test_monster_regen()
	_test_combat_kills_hero()
	_test_hero_can_clear_a_bat()
	_test_bat_roaming()
	_test_slime_split()
	_test_perfect_ultimate()
	_test_single_ult()
	_test_ultimate_lapse_and_determinism()
	if _failures == 0:
		print("M2 logic checks passed (monsters, regen, caps, trap bursts, priority routing, combat, roaming bats, slime split, circle x bar and bar-only ultimates).")
		quit(0)
	else:
		push_error("M2 logic checks failed: %d" % _failures)
		quit(1)


func _test_roster_and_windows() -> void:
	var defs: Dictionary = _defs()
	_check(defs.size() == 6, "the test roster has six monsters")
	var slime: MonsterDef = defs["slime"]
	var skeleton: MonsterDef = defs["skeleton"]
	_check(slime.max_hp == 25 and slime.attack == 3 and slime.cost == 15, "slime statline")
	_check(skeleton.max_hp == 30 and skeleton.attack == 5 and skeleton.cost == 35, "skeleton statline")
	_check(slime.regen == 0.5 and skeleton.regen == 1.0, "roster rows carry regen per second")
	_check(defs["bat"].regen == 0.0, "a bat does not regenerate")
	_check(RhythmUltimateScript.damage_for(3, RhythmUltimateScript.BAND_PERFECT) == 16, "slime perfect hits for 16")
	_check(RhythmUltimateScript.damage_for(5, RhythmUltimateScript.BAND_PERFECT) == 26, "skeleton perfect hits for 26")
	_check(RhythmUltimateScript.damage_for(5, RhythmUltimateScript.BAND_GOOD) == 17, "good band is 115%")
	_check(RhythmUltimateScript.damage_for(5, RhythmUltimateScript.BAND_BASELINE) == 15, "baseline is 100%")
	_check(RhythmUltimateScript.damage_for(5, RhythmUltimateScript.BAND_MISS) == 0, "a miss deals nothing")
	_check(
		RhythmUltimateScript.damage_for(
			5, RhythmUltimateScript.BAND_PERFECT, 2.5
		) == 66,
		"peak circle x perfect bar multiplies to 66"
	)
	_check(
		is_equal_approx(
			RhythmUltimateScript.total_multiplier(
				RhythmUltimateScript.BAND_BASELINE
			),
			3.0
		),
		"a bar-only baseline is 3x a normal monster attack"
	)
	_check(
		is_equal_approx(
			RhythmUltimateScript.total_multiplier(
				RhythmUltimateScript.BAND_PERFECT
			),
			5.25
		),
		"a bar-only perfect is 5.25x a normal monster attack"
	)
	_check(
		is_equal_approx(
			RhythmUltimateScript.total_multiplier(
				RhythmUltimateScript.BAND_PERFECT, 2.5
			),
			13.125
		),
		"peak circle x perfect bar is 13.125x a normal monster attack"
	)
	_check(
		is_zero_approx(
			RhythmUltimateScript.total_multiplier(
				RhythmUltimateScript.BAND_MISS, 2.5
			)
		),
		"a miss has no multiplier"
	)
	_check(RhythmUltimateScript.circle_band_for(0.0) == RhythmUltimateScript.CIRCLE_EARLY, "an empty ring is early")
	_check(RhythmUltimateScript.circle_band_for(0.49) == RhythmUltimateScript.CIRCLE_EARLY, "0-50% is 1x")
	_check(RhythmUltimateScript.circle_band_for(0.5) == RhythmUltimateScript.CIRCLE_STEADY, "50% is 1.5x")
	_check(RhythmUltimateScript.circle_band_for(0.749) == RhythmUltimateScript.CIRCLE_STEADY, "50-75% is 1.5x")
	_check(RhythmUltimateScript.circle_band_for(0.75) == RhythmUltimateScript.CIRCLE_STRONG, "75% is 2x")
	_check(RhythmUltimateScript.circle_band_for(0.949) == RhythmUltimateScript.CIRCLE_STRONG, "75-95% is 2x")
	_check(RhythmUltimateScript.circle_band_for(0.95) == RhythmUltimateScript.CIRCLE_PEAK, "95% is 2.5x")
	_check(
		RhythmUltimateScript.circle_band_for(0.999) == RhythmUltimateScript.CIRCLE_PEAK,
		"the green peak pays 2.5x right up to the late boundary"
	)
	_check(RhythmUltimateScript.circle_band_for(1.0) == RhythmUltimateScript.CIRCLE_LATE, "100% is too late")
	_check(
		RhythmUltimateScript.circle_multiplier_for(RhythmUltimateScript.CIRCLE_LATE) == 1.0,
		"a late circle still gives the 1x baseline"
	)
	_check(
		RhythmUltimateScript.circle_label(RhythmUltimateScript.CIRCLE_PEAK) == "PERFECT! x2.5"
			and RhythmUltimateScript.circle_label(RhythmUltimateScript.CIRCLE_LATE) == "TOO LATE",
		"the circle labels keep the committed band copy"
	)
	_check(
		int(RhythmUltimateScript.PERFECT_WINDOW_MS["chaff"]) == 200,
		"the easy chaff perfect window is halved"
	)
	_check(RhythmUltimateScript.perfect_half_ticks(15) == 3, "chaff perfect half is 3 ticks")
	_check(RhythmUltimateScript.perfect_half_ticks(35) == 3, "mid perfect window is unchanged")
	_check(RhythmUltimateScript.perfect_half_ticks(110) == 1, "elite perfect window is narrow")
	_check(RhythmUltimateScript.good_half_ticks(15) == 12, "chaff good band")
	_check(RhythmUltimateScript.good_half_ticks(35) == 7, "mid good band")
	_check(RhythmUltimateScript.good_half_ticks(110) == 4, "elite good band")


func _test_placement_and_caps() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(not build.place_monster(0, "slime"), "the entrance cannot hold a monster")
	_check(not build.last_error.is_empty(), "fixed-room refusal explains itself")
	_check(not build.place_monster(3, "slime"), "a sealed room cannot hold a monster")
	_check(run.gold == 120, "refused placements cost nothing")

	# A room can stay unlocked after its last corridor is sold, but isolation
	# must still refuse new content until a corridor reconnects it.
	var orphan_graph = DungeonGraphScript.new()
	orphan_graph.get_room(3).unlocked = true
	var orphan_run = DungeonRunScript.new(0, 120)
	var orphan_build = BuildSystemScript.new(orphan_graph, orphan_run, COSTS, _defs())
	_check(orphan_graph.corridor_neighbors(3).is_empty(), "room 3 is unlocked but isolated")
	for content in [
		RoomValidatorScript.CONTENT_MONSTER,
		RoomValidatorScript.CONTENT_EGG,
		RoomValidatorScript.CONTENT_TRAP,
	]:
		_check(
			not RoomValidatorScript.content_error(orphan_graph, 3, content).is_empty(),
			"an isolated room rejects %s" % content
		)
	_check(not orphan_build.place_monster(3, "slime"), "an isolated room cannot buy a monster")
	_check(orphan_run.gold == 120, "the isolated refusal costs nothing")
	_check("corridor" in orphan_build.last_error, "the isolation refusal explains the fix")
	orphan_graph.add_corridor(0, 3)
	_check(
		RoomValidatorScript.content_error(
			orphan_graph, 3, RoomValidatorScript.CONTENT_MONSTER
		).is_empty(),
		"reconnecting the room reopens placements"
	)

	_check(RoomValidatorScript.MONSTER_CAP == 4, "a room holds four monster slots")
	_check(build.place_monster(1, "slime"), "place a slime in the open room 1")
	_check(run.gold == 105, "the slime costs 15g")
	_check(build.place_monster(1, "skeleton"), "place a skeleton beside it")
	_check(run.gold == 70, "the skeleton costs 35g")
	_check(build.place_monster(1, "slime"), "a third monster fits under the cap")
	_check(build.place_monster(1, "slime"), "a fourth monster fills the room")
	_check(run.gold == 40, "the two extra slimes cost 30g")
	_check(graph.get_room(1).monsters.size() == 4, "room 1 holds four monsters")
	_check(graph.get_room(1).content_label() == "Slime ×3 + Skeleton", "the label collapses repeats")
	_check(not build.place_monster(1, "bat"), "a fifth monster is rejected")
	_check(run.gold == 40, "the rejected fifth monster costs nothing")
	_check("already holds 4 monster slots" in build.last_error, "the cap is explained")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "placed content passes the board check")
	_check(not build.place_monster(2, "dragon_whelp"), "egg-only monsters cannot be bought directly")

	var graph2 = DungeonGraphScript.new()
	graph2.get_room(1).trap = TrapStateScript.new(_trap_def("spike_pit"), 1)
	_check(RoomValidatorScript.content_error(
		graph2, 1, RoomValidatorScript.CONTENT_MONSTER
	).contains("trap"), "a trap room rejects monsters")
	_check(RoomValidatorScript.content_error(
		graph2, 1, RoomValidatorScript.CONTENT_TRAP
	).contains("already holds a trap"), "a trap room rejects a second trap")
	_check(RoomValidatorScript.board_errors(graph2).is_empty(), "a lone trap is legal")
	var slime_def: MonsterDef = _defs()["slime"]
	graph2.get_room(1).monsters.append(MonsterStateScript.new(slime_def, 1, 99))
	_check(not RoomValidatorScript.board_errors(graph2).is_empty(), "monsters + trap is a board error")

	var graph3 = DungeonGraphScript.new()
	var bat_def: MonsterDef = _defs()["bat"]
	for index in 4:
		graph3.get_room(1).monsters.append(MonsterStateScript.new(bat_def, 1, 100 + index))
	_check(RoomValidatorScript.board_errors(graph3).is_empty(), "four monsters are legal")
	for index in 4:
		graph3.get_room(1).monsters.append(MonsterStateScript.new(bat_def, 1, 200 + index))
	var errors: PackedStringArray = RoomValidatorScript.board_errors(graph3)
	_check(TestHelpers.errors_contain(errors, "cap 4"), "eight monsters trip the room cap")


func _test_trap_burst_flags() -> void:
	var graph = DungeonGraphScript.new()
	var plain_def: TrapDef = _trap_def("spike_pit")
	plain_def.damage = 20
	graph.get_room(1).trap = TrapStateScript.new(plain_def, 1)
	var plain_hero := HeroStateScript.archetype(HeroStateScript.FIGHTER, 1)
	plain_hero.detect = 0.0
	plain_hero.room_id = 1
	var plain_traps = TrapSystemScript.new()
	plain_traps.begin_raid(graph, 1)
	plain_traps.on_hero_entered(plain_hero)
	_check(plain_traps.trap_damage_total == 20, "a plain burst deals its flat damage")

	var double_def: TrapDef = _trap_def("skullsplitter")
	_check(
		not TestHelpers.has_property(double_def, "uses_per_raid"),
		"masterwork defs have no uses-per-raid counter"
	)
	double_def.damage = 20
	double_def.double_damage = true
	var double_state: TrapState = TrapStateScript.new(double_def, 2)
	_check(
		not TestHelpers.has_property(double_state, "uses_left"),
		"placed traps have no spent-use counter"
	)
	graph.get_room(2).trap = double_state
	var double_hero := HeroStateScript.archetype(HeroStateScript.FIGHTER, 1)
	double_hero.detect = 0.0
	double_hero.room_id = 2
	double_hero.max_hp = 1000
	double_hero.hp = 1000
	var double_traps = TrapSystemScript.new()
	double_traps.begin_raid(graph, 1)
	double_traps.on_hero_entered(double_hero)
	_check(double_traps.trap_damage_total == 40, "Skullsplitter doubles the burst")
	double_traps.begin_raid(graph, 2)
	double_traps.on_hero_entered(double_hero)
	_check(double_state.trigger_count == 2, "a permanent masterwork fires again next raid")
	_check(double_traps.trap_damage_total == 40, "the next raid resets raid-only trap totals")


func _test_traps_reset_when_raid_ends() -> void:
	var graph = DungeonGraphScript.new()
	graph.get_room(1).trap = TrapStateScript.new(_trap_def("spike_pit"), 1)
	var run = DungeonRunScript.new(0, 200)
	var hero := HeroStateScript.archetype(HeroStateScript.DWARF, 1)
	hero.detect = 1.0
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), [hero])
	_check(sim.start(), "the trap-reset raid starts")
	hero.room_id = 1
	sim.traps.on_hero_entered(hero)
	var trap: TrapState = graph.get_room(1).trap
	_check(trap.revealed, "a successful detect reveals the trap during the raid")
	_check(int(sim.summary()["traps_revealed"]) == 1, "the reveal is counted for the raid")
	hero.state = HeroState.State.EXIT
	sim.step()
	_check(sim.is_finished(), "the exit hero ends the raid")
	_check(not trap.revealed, "the raid end clears shared trap detection")
	_check(
		int(sim.summary()["traps_revealed"]) == 1,
		"the reveal count survives the reset"
	)


func _test_priority_pathfinding() -> void:
	var graph = DungeonGraphScript.new()
	# An equal-length alternate route: 0-3-6-7-10-11. Equal length means only
	# room priorities can decide which way the hero goes.
	for edge in [[0, 3], [3, 6], [6, 7], [7, 10], [10, 11]]:
		graph.add_corridor(edge[0], edge[1])
	graph.get_room(3).unlocked = true
	var direct: Array[int] = [0, 1, 2, 5, 8, 11]
	var detour: Array[int] = [0, 3, 6, 7, 10, 11]
	var run = DungeonRunScript.new(0, 200)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())

	_check(
		PathfinderScript.find_path(graph, 0, 11) == direct,
		"equal-cost routes prefer the lower-id path"
	)
	_check(
		PathfinderScript.priority_for(graph.get_room(1)) == PathfinderScript.PRIORITY_EMPTY,
		"nothing has a -0.1 priority"
	)
	_check(build.place_monster(3, "slime"), "place a slime on the detour")
	var slime: MonsterState = graph.get_room(3).monsters[0]
	_check(
		PathfinderScript.priority_for(graph.get_room(3)) == PathfinderScript.PRIORITY_MONSTER,
		"a monster has a -1 priority"
	)
	_check(
		PathfinderScript.find_path(graph, 0, 11) == direct,
		"heroes avoid a monster room on an equal-length route"
	)

	slime.item_id = "hero_bait"
	slime.item_effect = ItemDefScript.EFFECT_HERO_BAIT
	_check(
		PathfinderScript.priority_for(graph.get_room(3)) == PathfinderScript.PRIORITY_BAITED_MONSTER,
		"a baited monster has a +0.2 priority"
	)
	_check(
		PathfinderScript.step_cost_for(graph.get_room(3)) == PathfinderScript.MIN_STEP_COST,
		"a baited monster room is the cheapest entry"
	)
	_check(
		PathfinderScript.find_path(graph, 0, 11) == detour,
		"bait bends the hero route onto the detour"
	)
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(
		graph, DungeonRunScript.new(1, 120), LootSystemScript.new(7, 10), heroes
	)
	_check(sim.start(), "a priority-routed raid starts")
	# Peasants now roll a seeded random route, so the baited A* detour is only
	# the pure pathfinder answer; seed 1's random walk lands on the direct hall.
	_check(hero.route == direct, "RaidSim assigns the seeded random route to the peasant")

	slime.state = MonsterStateScript.State.DOWNED
	_check(
		PathfinderScript.priority_for(graph.get_room(3)) == PathfinderScript.PRIORITY_EMPTY,
		"a downed baited monster stops luring"
	)
	_check(
		PathfinderScript.find_path(graph, 0, 11) == direct,
		"a dead baited monster does not bend the route"
	)

	# The Mimic's innate chest lure uses the same bait weight without an item.
	graph.get_room(3).monsters.clear()
	var mimic: MonsterState = MonsterStateScript.new(_defs()["mimic"], 3, 420)
	graph.get_room(3).monsters.append(mimic)
	_check(
		mimic.draws_heroes and mimic.is_baited() and mimic.item_id.is_empty(),
		"a mimic lures without consuming an item slot"
	)
	_check(
		PathfinderScript.priority_for(graph.get_room(3))
			== PathfinderScript.PRIORITY_BAITED_MONSTER,
		"a mimic room reads as baited for A*"
	)
	_check(
		PathfinderScript.find_path(graph, 0, 11) == detour,
		"the innate lure bends the hero route like hero bait"
	)
	mimic.state = MonsterStateScript.State.DOWNED
	_check(
		PathfinderScript.find_path(graph, 0, 11) == direct,
		"a downed mimic stops luring"
	)

	graph.get_room(3).monsters.clear()
	graph.get_room(3).trap = TrapStateScript.new(_trap_def("spike_pit"), 3)
	_check(
		PathfinderScript.priority_for(graph.get_room(3)) == PathfinderScript.PRIORITY_TRAP,
		"a trap has a -0.1 priority"
	)
	_check(
		PathfinderScript.find_path(graph, 0, 11) == direct,
		"trap avoidance stays local instead of rerouting the graph"
	)


func _test_monster_regen() -> void:
	var slime_def: MonsterDef = _defs()["slime"]
	var slime: MonsterState = MonsterStateScript.new(slime_def, 1, 40)
	slime.hp = 10
	_check(slime.apply_regen_second() == 0, "half a point of regen banks instead of rounding up")
	_check(slime.hp == 10, "the banked half point has not healed yet")
	_check(slime.apply_regen_second() == 1, "two half-second banks heal one HP")
	_check(slime.hp == 11, "0.5 HP/s nets one HP after two seconds")
	slime.hp = slime.max_hp
	_check(slime.apply_regen_second() == 0, "a full-health monster does not overheal")
	slime.take_damage(slime.max_hp)
	_check(slime.apply_regen_second() == 0, "a downed monster does not regenerate")
	var bat: MonsterState = MonsterStateScript.new(_defs()["bat"], 1, 41)
	bat.hp = 5
	_check(bat.apply_regen_second() == 0, "a zero-regen monster never heals")

	# Integration: one second of sim time (30 ticks) applies exactly one tick of
	# regen. The hero is pinned at the entrance so room 8's guard stays untouched.
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(8, "skeleton"), "the regen test places a skeleton in room 8")
	var skeleton: MonsterState = graph.get_room(8).monsters[0]
	skeleton.hp = 20
	var hero = HeroStateScript.peasant(1)
	hero.speed_tiles = 0.0
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	var regen_events: Array = []
	var on_regen := func(unit_id: int, event_room: int, amount: int) -> void:
		regen_events.append([unit_id, event_room, amount])
	sim.monster_regenerated.connect(on_regen)
	_check(sim.start(), "the regen raid starts")
	for _index in RaidSimScript.TICKS_PER_SECOND - 1:
		sim.step()
	_check(skeleton.hp == 20, "regen waits for the one-second boundary")
	_check(regen_events.is_empty(), "the sim emits no regen fact before the one-second boundary")
	sim.step()
	_check(skeleton.hp == 21, "1 HP/s heals one HP after a full second")
	_check(regen_events == [[skeleton.instance_id, 8, 1]], "regen emits the monster's instance id")
	_check(int(sim.summary().get("monster_regen", -1)) == 1, "the summary counts regenerated HP")
	skeleton.hp = skeleton.max_hp - 1
	for _index in RaidSimScript.TICKS_PER_SECOND:
		sim.step()
	_check(skeleton.hp == skeleton.max_hp, "regen caps at max HP")
	for _index in RaidSimScript.TICKS_PER_SECOND:
		sim.step()
	_check(skeleton.hp == skeleton.max_hp, "a full-health guard stays capped")
	_check(int(sim.summary().get("monster_regen", -1)) == 2, "capped healing is not counted")


func _test_combat_kills_hero() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, "slime"), "combat room gets a slime")
	_check(build.place_monster(1, "skeleton"), "combat room gets a skeleton")
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the slime + skeleton raid starts")
	var guard: int = 0
	while not sim.is_finished() and guard < 3000:
		sim.step()
		guard += 1
	_check(sim.is_finished(), "the room fight ends the raid")
	_check(guard < 3000, "the fight does not stall")
	_check(hero.state == HeroStateScript.State.DOWNED, "slime + skeleton kill the peasant")
	_check(hero.hp == 0, "the downed hero has no HP")
	_check(sim.kills == 1, "the sim records one hero kill")
	_check(sim.escaped_total == 0, "a downed hero never loots")
	_check(sim.theft_total == 0, "a downed hero steals nothing")
	_check(sim.bounty_total == 10, "the kill pays the 10g level-1 bounty")
	_check(run.gold == 80, "the 35g skeleton and the 10g bounty net out")
	_check(int(sim.summary().get("downed", 0)) == 1, "the summary reports the kill")
	_check(int(sim.summary().get("bounty", 0)) == 10, "the summary reports the bounty")
	_check(int(sim.summary().get("theft", -1)) == 0, "the summary reports no theft")
	_check(graph.get_room(1).has_living_monsters(), "the guards survive the peasant")
	# Every monster returns at full HP: a living wound closes and a downed guard
	# returns.
	var restore_room: RoomState = graph.get_room(1)
	restore_room.monsters.clear()
	var living: MonsterState = MonsterStateScript.new(_defs()["slime"], 1, 7001)
	living.hp = 9
	restore_room.monsters.append(living)
	var beaten: MonsterState = MonsterStateScript.new(_defs()["skeleton"], 1, 7002)
	beaten.take_damage(beaten.max_hp)
	restore_room.monsters.append(beaten)
	restore_room.restore_monsters()
	_check(living.is_alive() and living.hp == living.max_hp, "a living monster heals to full HP")
	_check(
		beaten.is_alive() and beaten.hp == beaten.max_hp,
		"a downed monster restores at full HP"
	)


func _test_hero_can_clear_a_bat() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, "bat"), "place a lone bat")
	# Keep this check stationary: the roaming path is exercised separately.
	graph.get_room(1).monsters[0].roams_between_rooms = false
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the bat raid starts")
	var guard: int = 0
	while not sim.is_finished() and guard < 4000:
		sim.step()
		guard += 1
	_check(sim.is_finished(), "the bat raid finishes")
	_check(hero.state == HeroStateScript.State.EXIT, "the peasant survives and loots")
	_check(not graph.get_room(1).has_living_monsters(), "the peasant kills the bat")
	_check(sim.monsters_downed_total == 1, "the bat is recorded as downed")
	_check(run.gold == 93, "20g bat + 7g theft leave 93g")
	_check(sim.theft_total == 7, "the surviving hero steals its share")


func _test_bat_roaming() -> void:
	var first: Array = _roam_trace(7)
	var second: Array = _roam_trace(7)
	_check(first == second, "the same run seed produces the same bat path")
	_check(first.size() >= 3, "the traced bat visits multiple rooms")
	_check(int(first[0]) == 5 and int(first[1]) != 5, "the traced bat leaves its lair")

	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(7, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(5, "bat"), "the roam test places a bat in room 5")
	var bat: MonsterState = graph.get_room(5).monsters[0]
	_check(bat.roams_between_rooms, "the bat carries the roaming trait")
	_check(bat.home_room_id == 5, "the bat remembers its lair")
	_check(bat.position_px == graph.room_center_px(5), "the bat starts at its lair centre")

	var hero = HeroStateScript.peasant(1)
	hero.speed_tiles = 0.0
	hero.attack = 0
	hero.max_hp = 9999
	hero.hp = 9999
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the roam raid starts")
	var saw_flight: bool = false
	var moved: bool = false
	var last_position: Vector2 = bat.position_px
	var visited: Array[int] = [bat.room_id]
	var guard: int = 0
	while guard < 400:
		sim.step()
		guard += 1
		if bat.is_roaming():
			saw_flight = true
			_check(
				not graph.get_room(bat.room_id).has_living_monsters(),
				"a flying bat is untargetable"
			)
			if bat.position_px != last_position:
				moved = true
		if visited[visited.size() - 1] != bat.room_id:
			visited.append(bat.room_id)
		last_position = bat.position_px
	_check(saw_flight, "the bat spends time in flight")
	_check(moved, "the bat token moves between rooms")
	_check(visited.size() >= 3, "the bat visits multiple unlocked rooms")
	for index in range(1, visited.size()):
		_check(
			graph.has_corridor(visited[index - 1], visited[index]),
			"each roam hop follows a corridor"
		)
	_check(graph.get_room(bat.room_id).unlocked, "the bat only settles in unlocked rooms")

	build.return_roamers()
	_check(graph.get_room(5).monsters.has(bat), "return_roamers sends the bat home")
	_check(bat.room_id == 5, "the returned bat is assigned to its lair")
	_check(bat.position_px == graph.room_center_px(5), "the returned bat sits at the lair centre")
	_check(not bat.is_roaming(), "the returned bat is settled")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the board is legal after the return")
	for room_id in graph.room_ids():
		if room_id == 5:
			continue
		_check(
			not graph.get_room(room_id).monsters.has(bat),
			"the returned bat left room %d" % room_id
		)


func _roam_trace(run_seed: int) -> Array:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(run_seed, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	build.place_monster(5, "bat")
	var bat: MonsterState = graph.get_room(5).monsters[0]
	var hero = HeroStateScript.peasant(1)
	hero.speed_tiles = 0.0
	hero.attack = 0
	hero.max_hp = 9999
	hero.hp = 9999
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	sim.start()
	var trace: Array = [bat.room_id]
	for _index in 400:
		sim.step()
		if trace[trace.size() - 1] != bat.room_id:
			trace.append(bat.room_id)
	return trace


func _test_slime_split() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, "slime"), "the split test places a lone slime")
	var alone: MonsterState = graph.get_room(1).monsters[0]
	_check(alone.splits_when_alone, "the slime carries the split trait")
	var split_rooms: Array[int] = build.split_slimes()
	_check(split_rooms.size() == 1 and split_rooms[0] == 1, "a lone slime splits in its room")
	_check(graph.get_room(1).monsters.size() == 2, "the split adds a second slime")
	var child: MonsterState = graph.get_room(1).monsters[1]
	_check(child.def_id == "slime", "the child is a slime")
	_check(child.hp == child.max_hp, "the child arrives at full HP")
	_check(child.instance_id != alone.instance_id, "the child is a separate instance")
	_check(run.gold == 105, "the split costs nothing")
	_check(build.split_slimes().is_empty(), "two slimes do not split again")

	var pair_graph = DungeonGraphScript.new()
	var pair_run = DungeonRunScript.new(0, 120)
	var pair_build = BuildSystemScript.new(pair_graph, pair_run, COSTS, _defs())
	_check(pair_build.place_monster(1, "slime"), "the pair test places a slime")
	_check(pair_build.place_monster(1, "skeleton"), "the pair test adds a skeleton")
	_check(pair_build.split_slimes().is_empty(), "a slime sharing its room does not split")
	_check(pair_graph.get_room(1).monsters.size() == 2, "the paired room stays at two")

	var downed_graph = DungeonGraphScript.new()
	var downed_run = DungeonRunScript.new(0, 120)
	var downed_build = BuildSystemScript.new(downed_graph, downed_run, COSTS, _defs())
	_check(downed_build.place_monster(1, "slime"), "the downed test places a slime")
	var downed: MonsterState = downed_graph.get_room(1).monsters[0]
	downed.take_damage(downed.max_hp)
	_check(not downed.is_alive(), "the test slime is downed")
	_check(downed_build.split_slimes().is_empty(), "a downed slime does not split")
	_check(downed_graph.get_room(1).monsters.size() == 1, "the downed room stays at one")

	var bat_graph = DungeonGraphScript.new()
	var bat_run = DungeonRunScript.new(0, 120)
	var bat_build = BuildSystemScript.new(bat_graph, bat_run, COSTS, _defs())
	_check(bat_build.place_monster(1, "bat"), "the non-slime split test places a bat")
	_check(bat_build.split_slimes().is_empty(), "a lone bat does not split")

	var raid_graph = DungeonGraphScript.new()
	var raid_run = DungeonRunScript.new(0, 120)
	var raid_build = BuildSystemScript.new(raid_graph, raid_run, COSTS, _defs())
	_check(raid_build.place_monster(1, "slime"), "the survivor test places a lone slime")
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(raid_graph, raid_run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the survivor raid starts")
	var guard: int = 0
	while not sim.is_finished() and guard < 4000:
		sim.step()
		guard += 1
	_check(sim.is_finished(), "the survivor raid finishes")
	_check(hero.state == HeroStateScript.State.DOWNED, "the peasant dies to the slime")
	var survivor: MonsterState = raid_graph.get_room(1).monsters[0]
	_check(survivor.is_alive(), "the lone slime survives the raid")
	_check(raid_build.split_slimes().size() == 1, "a slime that survives a level splits")
	_check(raid_graph.get_room(1).monsters.size() == 2, "the survivor leaves two slimes")


func _test_perfect_ultimate() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, "skeleton"), "ultimate room gets a skeleton")
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the ultimate raid starts")
	var guard: int = 0
	while sim.ultimate.ready_room() != 1 and guard < 500:
		sim.step()
		guard += 1
	_check(sim.ultimate.ready_room() == 1, "the room charges when the hero enters")
	_check(sim.ultimate.state_for(1) == RhythmUltimateScript.RoomState.READY, "the ready signal is live")
	var activation_tick: int = sim.tick
	_check(sim.activate_ultimate(1), "Space/click opens the circle")
	_check(sim.ultimate.active_room() == 1, "the room is active")
	_check(
		sim.ultimate.state_for(1) == RhythmUltimateScript.RoomState.CIRCLE,
		"the circle runs before the bar"
	)
	var circle_length: int = sim.ultimate.circle_ticks(1)
	_check(
		circle_length >= RhythmUltimateScript.CIRCLE_MIN_TICKS
			and circle_length <= RhythmUltimateScript.CIRCLE_MAX_TICKS,
		"the seeded circle stays within 0.67-1 s"
	)
	_check(
		sim.ultimate.circle_progress(activation_tick) == 0.0,
		"the ring starts empty at activation"
	)
	_check(
		sim.ultimate.is_circle_leading(activation_tick),
		"the ring holds still for a 0.5 s lead-in"
	)
	_check(
		not sim.ultimate.is_circle_leading(
			activation_tick + RhythmUltimateScript.CIRCLE_LEAD_TICKS
		),
		"the lead-in ends after 15 ticks"
	)
	_check(
		sim.ultimate.circle_progress(
			activation_tick + RhythmUltimateScript.CIRCLE_LEAD_TICKS - 1
		) == 0.0,
		"the ring stays empty for the whole lead-in"
	)
	_check(
		sim.ultimate.is_circling(),
		"the circle is drawn during the lead-in so its colours can be read"
	)
	_check(
		sim.ultimate.circle_progress(
			activation_tick + RhythmUltimateScript.CIRCLE_LEAD_TICKS + circle_length
		) == 1.0,
		"the ring fills at 100% after the lead-in"
	)
	_check(
		not sim.ultimate.is_circle_hint_visible(activation_tick),
		"the tap cue is hidden in the lead-in"
	)
	var hint_tick: int = ceili(float(circle_length) * RhythmUltimateScript.CIRCLE_HINT_PROGRESS)
	_check(
		sim.ultimate.is_circle_hint_visible(
			activation_tick + RhythmUltimateScript.CIRCLE_LEAD_TICKS + hint_tick
		),
		"the tap cue appears halfway through"
	)
	var peak_ticks: int = ceili(0.95 * float(circle_length))
	for _index in RhythmUltimateScript.CIRCLE_LEAD_TICKS + peak_ticks:
		sim.step()
	_check(sim.ultimate.is_circling(), "the circle is still live in the peak band")
	var circle_result: Dictionary = sim.tap_ultimate()
	_check(str(circle_result.get("type", "")) == "circle", "the first tap resolves the circle")
	_check(
		str(circle_result.get("circle_band", "")) == RhythmUltimateScript.CIRCLE_PEAK,
		"a tap at 95% locks the peak band"
	)
	_check(float(circle_result.get("circle_mult", 0.0)) == 2.5, "peak pays x2.5")
	_check(not circle_result.has("damage"), "the circle tap carries no damage yet")
	_check(
		sim.ultimate.hits == 0 and sim.ultimate.misses == 0,
		"a circle tap is neither a bar hit nor a miss"
	)
	_check(sim.ultimate.is_previewing(), "the circle hands off to the preview")
	var preview_started: int = int(sim.ultimate.room_info(1).get("meter_tick", -1))
	_check(
		preview_started == activation_tick + RhythmUltimateScript.CIRCLE_LEAD_TICKS + peak_ticks,
		"the preview starts at the circle tap, not at full fill"
	)
	_check(sim.ultimate.meter_progress(sim.tick) == 0.0, "the meter stays hidden in preview")
	_check(sim.input_log.size() == 2, "activation and circle tap are logged")
	_check(str(sim.input_log[1].get("type", "")) == "circle", "the circle tap has its own log row")
	_check(
		sim.ultimate.preview_progress(preview_started) == 0.0,
		"the preview hold starts parked at the left edge"
	)
	_check(
		sim.ultimate.preview_progress(
			preview_started + RhythmUltimateScript.PREVIEW_TICKS - 1
		) > 0.9,
		"the preview hold advances without starting the sweep"
	)
	for _index in RhythmUltimateScript.PREVIEW_TICKS - 1:
		sim.step()
	_check(sim.ultimate.is_previewing(), "the preview lasts 0.6 s")
	_check(sim.tap_ultimate().is_empty(), "a tap during the preview is ignored")
	_check(sim.input_log.size() == 2, "an ignored tap is not logged")
	sim.step()
	_check(not sim.ultimate.is_previewing(), "the sweep starts after the preview")
	_check(
		sim.ultimate.state_for(1) == RhythmUltimateScript.RoomState.METER,
		"the room moves from preview to meter"
	)
	for _index in RhythmUltimateScript.METER_CENTER_TICKS:
		sim.step()
	var result: Dictionary = sim.tap_ultimate()
	_check(str(result.get("band", "")) == RhythmUltimateScript.BAND_PERFECT, "a centre tap lands 175%")
	_check(float(result.get("circle_mult", 0.0)) == 2.5, "the bar result carries the circle multiplier")
	_check(int(result.get("damage", 0)) == 66, "skeleton peak x perfect is 66")
	_check(int(result.get("room_id", -1)) == 1, "the hit resolves in room 1")
	_check(hero.state == HeroStateScript.State.DOWNED, "the 66-damage ultimate kills the peasant")
	_check(sim.ultimate.perfects == 1, "one perfect is recorded")
	_check(sim.ultimate.hits == 1, "one ultimate hit is recorded")
	_check(sim.ultimate.misses == 0, "two good taps are not a miss")
	_check(sim.input_log.size() == 3, "activate, circle tap and bar tap are logged")
	_check(
		int(sim.input_log[2].get("tick", -1)) == preview_started
			+ RhythmUltimateScript.PREVIEW_TICKS
			+ RhythmUltimateScript.METER_CENTER_TICKS,
		"the bar tap logs its tick after circle + preview + sweep"
	)
	_check(str(sim.input_log[2].get("band", "")) == RhythmUltimateScript.BAND_PERFECT, "the log carries the band")
	_check(float(sim.input_log[2].get("circle_mult", 0.0)) == 2.5, "the log carries the circle multiplier")
	_check(not sim.activate_ultimate(1), "a room fires once per raid")
	sim.step()
	_check(sim.is_finished(), "the ultimate's kill ends the raid")
	_check(int(sim.summary().get("perfects", 0)) == 1, "the summary records the perfect")
	_check(int(sim.summary().get("theft", -1)) == 0, "the ultimate prevents the theft")


## Weak-ult monsters (Slime/Bat/Goblin in the live roster) skip the circle but
## keep the same bar preview, bands, and damage as every other defender.
func _test_single_ult() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var defs: Dictionary = _defs()
	defs["skeleton"] = MonsterDefScript.from_dict({
		"id": "skeleton", "name": "Skeleton", "role": "tank", "hp": 30,
		"attack": 5, "speed": "med", "attack_interval": 1.0,
		"trait": "revives", "cost": 35, "regen": 1.0, "single_ult": true,
	})
	var build = BuildSystemScript.new(graph, run, COSTS, defs)
	_check(build.place_monster(1, "skeleton"), "weak-ult room gets a skeleton")
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the weak-ult raid starts")
	var guard: int = 0
	while sim.ultimate.ready_room() != 1 and guard < 500:
		sim.step()
		guard += 1
	_check(sim.ultimate.ready_room() == 1, "the weak-ult room charges")
	_check(not sim.ultimate.uses_circle(1), "a weak-ult room skips the circle")
	_check(sim.ultimate.uses_circle(999), "unknown rooms still hint a circle")
	_check(sim.activate_ultimate(1), "the weak ult activates")
	_check(
		sim.ultimate.state_for(1) == RhythmUltimateScript.RoomState.PREVIEW,
		"activation opens the bar preview directly"
	)
	_check(not sim.ultimate.is_circling(), "no circle phase runs")
	_check(sim.ultimate.circle_ticks(1) == 0, "no circle RNG is rolled")
	_check(sim.ultimate.circle_progress(sim.tick) == 0.0, "the ring stays empty")
	_check(sim.input_log.size() == 1, "only activation is logged so far")
	for _index in RhythmUltimateScript.PREVIEW_TICKS - 1:
		sim.step()
	_check(sim.tap_ultimate().is_empty(), "the first tap is ignored in preview")
	sim.step()
	for _index in RhythmUltimateScript.METER_CENTER_TICKS:
		sim.step()
	var result: Dictionary = sim.tap_ultimate()
	_check(
		str(result.get("band", "")) == RhythmUltimateScript.BAND_PERFECT,
		"the bar still resolves as a normal band"
	)
	_check(float(result.get("circle_mult", 0.0)) == 1.0, "a weak ult carries no circle bonus")
	_check(int(result.get("damage", 0)) == 26, "weak-ult perfect is ATK x3 x1 x1.75")
	_check(bool(result.get("single_ult", false)), "the bar result is flagged single_ult")
	_check(sim.input_log.size() == 2, "activation and bar tap are logged")
	for row in sim.input_log:
		_check(str(row.get("type", "")) != "circle", "a weak ult never logs a circle row")
	_check(hero.state == HeroStateScript.State.DOWNED, "the weak ult can still kill")
	_check(sim.ultimate.hits == 1 and sim.ultimate.misses == 0, "the bar is a normal hit")


func _test_ultimate_lapse_and_determinism() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, "slime"), "lapse test places a slime")
	var ultimate = RhythmUltimateScript.new(graph)
	_check(ultimate.charge(1, 0), "the slime room charges")
	var events: Array[Dictionary] = ultimate.advance(RhythmUltimateScript.READY_TICKS)
	_check(events.size() == 1, "an unused ready window expires once")
	_check(ultimate.state_for(1) == RhythmUltimateScript.RoomState.SPENT, "the room is spent after a lapse")
	_check(ultimate.ready_room() == -1, "a lapsed room is not ready")
	_check(ultimate.misses == 1, "a lapse is a miss")

	var preview_graph = DungeonGraphScript.new()
	var preview_run = DungeonRunScript.new(0, 120)
	var preview_build = BuildSystemScript.new(preview_graph, preview_run, COSTS, _defs())
	_check(preview_build.place_monster(1, "slime"), "preview test places a slime")
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 4242
	rng_b.seed = 4242
	var preview = RhythmUltimateScript.new(preview_graph, rng_a)
	var twin = RhythmUltimateScript.new(preview_graph, rng_b)
	_check(preview.charge(1, 0), "the preview room charges")
	_check(twin.charge(1, 0), "the twin room charges")
	_check(preview.activate(1, 0), "activation opens the circle")
	_check(twin.activate(1, 0), "twin activation opens the circle")
	var circle: int = preview.circle_ticks(1)
	_check(circle == twin.circle_ticks(1), "the same seed rolls the same circle")
	_check(
		circle >= RhythmUltimateScript.CIRCLE_MIN_TICKS
			and circle <= RhythmUltimateScript.CIRCLE_MAX_TICKS,
		"the seeded circle stays within 0.67-1 s"
	)
	_check(preview.is_circling(), "the active room is circling")
	_check(preview.state_for(1) == RhythmUltimateScript.RoomState.CIRCLE, "the bar is not up yet")
	_check(preview.meter_progress(0) == 0.0, "the meter stays hidden during the circle")
	var lead_tap: Dictionary = twin.tap(0)
	_check(lead_tap.is_empty(), "a tap during the lead-in is ignored")
	_check(twin.is_circling(), "an ignored lead-in tap leaves the circle running")
	var early_tap: Dictionary = twin.tap(RhythmUltimateScript.CIRCLE_LEAD_TICKS)
	_check(str(early_tap.get("type", "")) == "circle", "a tap after the lead-in is tappable")
	_check(
		str(early_tap.get("circle_band", "")) == RhythmUltimateScript.CIRCLE_EARLY,
		"an immediate tap once the ring moves is 1x"
	)
	_check(twin.is_previewing(), "an early tap still opens the preview")
	var circle_events: Array[Dictionary] = preview.advance(
		RhythmUltimateScript.CIRCLE_LEAD_TICKS + circle
	)
	_check(circle_events.size() == 1, "a filled circle reports once")
	_check(
		str(circle_events[0].get("type", "")) == "circle",
		"the timeout is a circle event, not a miss"
	)
	_check(
		str(circle_events[0].get("circle_band", "")) == RhythmUltimateScript.CIRCLE_LATE,
		"100% is too late"
	)
	_check(preview.misses == 0, "a late circle is not a miss")
	_check(preview.is_previewing(), "the bar still appears after a late circle")
	_check(
		str(preview.room_info(1).get("circle_band", "")) == RhythmUltimateScript.CIRCLE_LATE,
		"the room remembers the late circle"
	)
	_check(
		preview.tap(RhythmUltimateScript.CIRCLE_LEAD_TICKS + circle).is_empty(),
		"a tap during preview is ignored"
	)
	_check(
		preview.state_for(1) == RhythmUltimateScript.RoomState.PREVIEW,
		"an ignored tap leaves the preview running"
	)
	var sweep_events: Array[Dictionary] = preview.advance(
		RhythmUltimateScript.CIRCLE_LEAD_TICKS + circle + RhythmUltimateScript.PREVIEW_TICKS
	)
	_check(sweep_events.is_empty(), "the preview transitions without a miss")
	_check(
		preview.state_for(1) == RhythmUltimateScript.RoomState.METER,
		"the sweep starts after the shortened preview"
	)
	var expiry_events: Array[Dictionary] = preview.advance(
		RhythmUltimateScript.CIRCLE_LEAD_TICKS + circle
			+ RhythmUltimateScript.PREVIEW_TICKS + RhythmUltimateScript.METER_TICKS
	)
	_check(expiry_events.size() == 1, "an unused sweep expires once")
	_check(preview.misses == 1, "the expired sweep is a miss")

	var first: Dictionary = _run_ultimate_raid()
	var second: Dictionary = _run_ultimate_raid()
	_check(first["summary"] == second["summary"], "same actions produce the same summary")
	_check(first["log"] == second["log"], "same actions produce the same input log")
	_check(int(first["summary"].get("perfects", 0)) == 1, "the scripted raid lands one perfect")


func _run_ultimate_raid() -> Dictionary:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	build.place_monster(1, "skeleton")
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	sim.start()
	var guard: int = 0
	while sim.ultimate.ready_room() != 1 and guard < 500:
		sim.step()
		guard += 1
	sim.activate_ultimate(1)
	var circle_length: int = sim.ultimate.circle_ticks(1)
	for _index in (
		RhythmUltimateScript.CIRCLE_LEAD_TICKS + ceili(0.95 * float(circle_length))
	):
		sim.step()
	sim.tap_ultimate()  # peak circle
	for _index in (
		RhythmUltimateScript.PREVIEW_TICKS
			+ RhythmUltimateScript.METER_CENTER_TICKS
	):
		sim.step()
	sim.tap_ultimate()  # perfect bar

	while not sim.is_finished() and guard < 3000:
		sim.step()
		guard += 1
	return {
		"summary": sim.summary(),
		"log": sim.input_log.duplicate(true),
	}


func _trap_def(trap_id: String) -> TrapDef:
	return TrapDefScript.from_dict({
		"id": trap_id, "name": "Spike Pit", "target": "single",
		"trigger": "step", "damage": 25, "cooldown": 1.5,
		"tier": "cheap", "trait": "spikes",
	})


## Compact synthetic fixtures for the mechanics checks. They are deliberately
## smaller than the live §5 roster (data/monsters.json); the scene tests validate
## the real numbers, while stable fixtures keep these unit checks about behavior.
func _defs() -> Dictionary:
	var defs: Dictionary = {}
	defs["slime"] = MonsterDefScript.from_dict({
		"id": "slime", "name": "Slime", "role": "growth", "hp": 25,
		"attack": 3, "speed": "slow", "attack_interval": 1.2,
		"trait": "splits", "cost": 15, "splits_when_alone": true,
		"regen": 0.5,
	})
	defs["bat"] = MonsterDefScript.from_dict({
		"id": "bat", "name": "Bat", "role": "harasser", "hp": 12,
		"attack": 2, "speed": "fast", "attack_interval": 0.7,
		"trait": "flies", "cost": 20, "roams_between_rooms": true,
		"regen": 0.0,
	})
	defs["skeleton"] = MonsterDefScript.from_dict({
		"id": "skeleton", "name": "Skeleton", "role": "tank", "hp": 30,
		"attack": 5, "speed": "med", "attack_interval": 1.0,
		"trait": "revives", "cost": 35, "regen": 1.0,
	})
	defs["golem"] = MonsterDefScript.from_dict({
		"id": "golem", "name": "Golem", "role": "tank", "hp": 70,
		"attack": 8, "speed": "slow", "attack_interval": 1.2,
		"trait": "blocks", "cost": 110, "regen": 0.5,
	})
	defs["mimic"] = MonsterDefScript.from_dict({
		"id": "mimic", "name": "Mimic", "role": "trap", "hp": 80,
		"attack": 8, "speed": "med", "attack_interval": 1.0,
		"trait": "chest lure", "cost": 110, "regen": 1.5,
		"draws_heroes": true,
	})
	defs["dragon_whelp"] = MonsterDefScript.from_dict({
		"id": "dragon_whelp", "name": "Dragon Whelp", "role": "artillery",
		"hp": 50, "attack": 10, "speed": "med", "attack_interval": 1.0,
		"trait": "egg-only", "cost": 150, "egg_only": true,
		"regen": 1.0,
	})
	return defs


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
