extends SceneTree

## Headless M5 acceptance check: the depth-gated egg pool, half-price eggs,
## fragile damageable eggs, slot sharing with guards, incubation counted in
## completed raids, the free reserve, and the no-hatch-on-loss / no-hatch-on-
## destruction rules wired through GameState. There is no deterministic offer
## machine: every monster row carries its own Buy Egg button.
## Run: godot --headless --path . --script res://tests/test_m5.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const EggStateScript = preload("res://scripts/model/egg_state.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const TrapStateScript = preload("res://scripts/model/trap_state.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")
const PathfinderScript = preload("res://scripts/systems/pathfinder.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

var _failures: int = 0
var _data: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data = root.get_node_or_null("DataDB")
	_check(data != null, "DataDB autoload exists")
	if data == null:
		_finish()
		return
	_data = data
	_check(not data.has_errors(), "DataDB loads eggs without errors")
	_test_egg_data(data)
	_test_egg_placement_and_slots()
	_test_incubation_and_hatch()
	_test_egg_damage_and_no_credit()
	_test_game_state_cleanup_and_loss()
	_finish()


func _test_egg_data(data) -> void:
	var eggs: Dictionary = data.get_egg_defs()
	_check(eggs.size() == 12, "the egg pool has 12 rows")
	_check(data.get_egg_price_percent() == 50, "eggs cost half the hatch monster")
	var monster_defs: Dictionary = data.get_monster_defs()
	for egg_id in eggs:
		var egg: EggDef = eggs[egg_id]
		_check(egg.id == egg_id, "the egg id is its monster plus _egg")
		var monster: MonsterDef = monster_defs.get(egg.monster_id, null)
		_check(monster != null, "%s hatches a roster monster" % egg_id)
		if monster != null:
			var expected: int = maxi(1, roundi(float(monster.cost) * 0.5))
			_check(egg.price == expected, "%s price is half of %d" % [egg_id, monster.cost])
			_check(egg.monster_name == monster.display_name, "the egg carries the hatch name")
			var expected_hp: int = maxi(5, roundi(float(monster.max_hp) * 0.5))
			_check(egg.hatch_hp == expected_hp, "%s HP is half the hatch monster" % egg_id)
		_check(egg.min_level >= 1 and egg.min_level <= DungeonRun.MAX_LEVEL, "the depth gate is a level")
		_check(egg.weight > 0, "the pool weight is positive")
		_check(egg.incubation_raids == 1 or egg.incubation_raids == 2, "incubation is 1 or 2 raids")
		_check(egg.is_offered_at(egg.min_level), "a row is offered at its own min level")
		if egg.min_level > 1:
			_check(not egg.is_offered_at(egg.min_level - 1), "a row is hidden one level earlier")
		var egg_state: EggState = EggStateScript.new(egg, 1, 900)
		_check(
			egg_state.hp == egg.hatch_hp and egg_state.max_hp == egg.hatch_hp,
			"a placed egg starts at its full hatch HP"
		)
		_check(egg_state.is_alive(), "a fresh egg is alive")
	_check(data.get_egg_def("slime_egg").price == 10, "a 20g slime egg costs 10g")
	_check(data.get_egg_def("skeleton_egg").price == 30, "a 60g skeleton egg costs 30g")
	_check(data.get_egg_def("dragon_whelp_egg").price == 200, "a 400g whelp egg costs 200g")
	_check(data.get_egg_def("slime_egg").raids_text() == "1 raid", "a one-raid egg reads singular")
	_check(data.get_egg_def("zombie_egg").raids_text() == "2 raids", "a deep egg reads plural")
	_check(data.get_egg_def("dragon_whelp_egg").min_level == 12, "the whelp egg waits for level 12")
	_check(data.get_egg_def("zombie_egg").min_level == 4, "the zombie egg waits for level 4")
	_check(data.get_egg_def("missing_egg") == null, "an unknown egg id returns null")

	var tiny: EggDef = EggDef.new()
	tiny.id = "tiny_egg"
	tiny.hatch_hp = 3
	var tiny_state: EggState = EggStateScript.new(tiny, 1, 901)
	_check(tiny_state.max_hp == 5 and tiny_state.hp == 5, "egg HP has a 5 HP floor")
	_check(not tiny_state.take_damage(0), "a zero-damage hit does nothing")
	var slime_egg: EggDef = data.get_egg_def("slime_egg")
	var hurt: EggState = EggStateScript.new(slime_egg, 1, 902)
	_check(not hurt.take_damage(hurt.max_hp - 1) and hurt.is_alive(), "a wounded egg is still a defender")
	_check(hurt.take_damage(1) and not hurt.is_alive() and hurt.hp == 0, "a lethal hit destroys an egg")
	_check(not hurt.take_damage(5), "a destroyed egg cannot be damaged again")

	# The offer/depth-roll machinery is gone; min_level gates direct Buy Egg only.
	var parts: Array = _new_build(0, 1, 120)
	var build = parts[2]
	_check(not _has_property(build, "egg_offer"), "BuildSystem has no egg_offer")
	_check(not _has_property(build, "egg_offer_level"), "BuildSystem has no offer level")
	_check(not build.has_method("refresh_egg_offer"), "the deterministic offer roll is gone")
	_check(build.place_egg(1, "slime_egg"), "a level-1 egg is directly buyable")
	_check(not build.place_egg(1, "dragon_whelp_egg"), "a level-12 egg is gated at level 1")
	_check("not available at level 1" in build.last_error, "the depth gate explains itself")


func _test_egg_placement_and_slots() -> void:
	var parts: Array = _new_build(0, 1, 120)
	var graph = parts[0]
	var run = parts[1]
	var build = parts[2]
	var egg_def: EggDef = _data.get_egg_def("slime_egg")
	_check(not build.place_egg(0, "slime_egg"), "the entrance cannot hold an egg")
	_check("cannot hold" in build.last_error, "fixed-room refusal explains itself")
	_check(not build.place_egg(3, "slime_egg"), "a sealed room cannot hold an egg")
	_check(run.gold == 120, "refused eggs cost nothing")

	var path_before: Array[int] = PathfinderScript.find_path(
		graph, DungeonGraph.ENTRANCE_ID, DungeonGraph.HOARD_ID
	)
	var priority_before: int = PathfinderScript.priority_for(graph.get_room(1))
	_check(build.place_egg(1, "slime_egg"), "an affordable egg is placed in an open room")
	_check(run.gold == 110, "the slime egg costs 10g")
	var room: RoomState = graph.get_room(1)
	_check(room.eggs.size() == 1, "the room tracks one egg")
	_check(room.content_slot_count() == 1, "the egg uses one monster slot")
	_check(not room.is_content_empty(), "an egg makes the room non-empty")
	_check(room.content_label() == "Slime Egg", "the room label names the egg")
	_check(
		PathfinderScript.priority_for(room) == priority_before
		and PathfinderScript.priority_for(room) == PathfinderScript.PRIORITY_EMPTY,
		"eggs do not change A* room priority"
	)
	_check(
		PathfinderScript.step_cost_for(room)
		== PathfinderScript.STEP_COST - PathfinderScript.PRIORITY_EMPTY,
		"an egg room keeps the empty-room step cost"
	)
	_check(
		PathfinderScript.find_path(graph, DungeonGraph.ENTRANCE_ID, DungeonGraph.HOARD_ID)
		== path_before,
		"eggs do not reroute heroes"
	)
	_check(
		RoomValidatorScript.content_error(graph, 1, RoomValidatorScript.CONTENT_TRAP)
		.contains("already holds eggs"),
		"an egg room rejects a trap"
	)
	for index in 3:
		_check(build.place_egg(1, "slime_egg"), "repeat purchases fill the room")
	_check(room.content_slot_count() == 4, "four eggs fill all four slots")
	_check(run.gold == 80, "four slime eggs cost 40g")
	_check(not build.place_egg(1, "slime_egg"), "a fifth egg is rejected")
	_check("already holds 4 monster slots" in build.last_error, "the slot cap is explained")
	_check(not build.place_monster(1, "slime"), "a guard cannot join a full egg room")
	_check(run.gold == 80, "rejected content costs nothing")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "four eggs are a legal board")
	_check(room.content_label() == "Slime Egg ×4", "the label collapses repeated eggs")

	var fifth: EggState = EggStateScript.new(egg_def, 1, 903)
	room.eggs.append(fifth)
	_check(_errors_contain(RoomValidatorScript.board_errors(graph), "cap 4"), "five eggs trip the cap")
	room.eggs.erase(fifth)

	var trap_graph = DungeonGraphScript.new()
	var trap_run = DungeonRunScript.new(0, 120)
	var trap_build = BuildSystemScript.new(
		trap_graph, trap_run, _data.get_costs(), _data.get_monster_defs(),
		_data.get_trap_defs(), _data.get_item_defs(), _data.get_rearm_costs(),
		_data.get_egg_defs()
	)
	_check(trap_build.place_trap(1, "spike_pit"), "the trap test arms a spike pit")
	_check(not trap_build.place_egg(1, "slime_egg"), "a trap room rejects an egg")
	_check("already holds a trap" in trap_build.last_error, "the XOR rule is explained")
	trap_graph.get_room(1).eggs.append(EggStateScript.new(egg_def, 1, 904))
	_check(
		not RoomValidatorScript.board_errors(trap_graph).is_empty(),
		"an egg plus a trap is a board error"
	)

	var split_graph = DungeonGraphScript.new()
	var split_run = DungeonRunScript.new(0, 120)
	var split_build = BuildSystemScript.new(
		split_graph, split_run, _data.get_costs(), _data.get_monster_defs(),
		_data.get_trap_defs(), _data.get_item_defs(), _data.get_rearm_costs(),
		_data.get_egg_defs()
	)
	_check(split_build.place_monster(1, "slime"), "the split test places a slime")
	for index in 3:
		_check(split_build.place_egg(1, "slime_egg"), "the split room fills with eggs")
	_check(split_build.split_slimes().is_empty(), "a slime sharing slots with eggs does not split")


func _test_incubation_and_hatch() -> void:
	var parts: Array = _new_build(5, 4, 500)
	var graph = parts[0]
	var run = parts[1]
	var build = parts[2]
	_check(build.place_egg(1, "slime_egg"), "the incubation test buys a one-raid egg")
	_check(build.place_egg(2, "zombie_egg"), "the incubation test buys a two-raid egg")
	_check(build.incubating_count() == 2, "two eggs are incubating")
	var slime_egg: EggState = graph.get_room(1).eggs[0]
	var zombie_egg: EggState = graph.get_room(2).eggs[0]
	_check(slime_egg.hp == slime_egg.max_hp, "the cheap egg is untouched at full HP")
	_check(zombie_egg.hp == zombie_egg.max_hp, "the deep egg is untouched at full HP")
	_check(zombie_egg.raids_left == 2, "the deep egg starts with two raids left")

	var first: Array[Dictionary] = build.advance_eggs()
	_check(
		first.size() == 1 and str(first[0].get("name", "")) == "Slime",
		"one completed raid hatches the cheap egg"
	)
	_check(graph.get_room(1).eggs.is_empty(), "the hatched egg leaves its room")
	_check(
		slime_egg.hp == slime_egg.max_hp and not graph.get_room(1).eggs.has(slime_egg),
		"the untouched egg is removed whole at hatch"
	)
	_check(zombie_egg.raids_left == 1, "the deep egg needs a second raid")
	_check(build.reserve.size() == 1, "the hatched slime waits in the reserve")
	var slime: MonsterState = build.reserve[0]
	_check(slime.def_id == "slime", "the reserve holds the hatch monster")
	_check(slime.is_alive() and slime.hp == slime.max_hp, "a hatch arrives at full HP")
	_check(slime.home_room_id == -1 and slime.room_id == -1, "a reserve monster has no room")
	_check(build.find_reserve(slime.instance_id) == slime, "the reserve is searchable by id")
	_check(build.find_reserve(-5) == null, "an unknown reserve id returns null")

	var second: Array[Dictionary] = build.advance_eggs()
	_check(
		second.size() == 1 and str(second[0].get("name", "")) == "Zombie",
		"the second raid hatches the deep egg"
	)
	_check(
		zombie_egg.hp == zombie_egg.max_hp and not graph.get_room(2).eggs.has(zombie_egg),
		"the untouched deep egg also hatches whole"
	)
	_check(build.incubating_count() == 0, "no eggs are left incubating")
	_check(build.reserve.size() == 2, "two monsters wait in the reserve")
	_check(build.advance_eggs().is_empty(), "hatching again changes nothing")
	_check(
		run.level == 4
		and run.gold == 500
			- _data.get_egg_def("slime_egg").price
			- _data.get_egg_def("zombie_egg").price,
		"eggs were the only spending"
	)

	var zombie: MonsterState = build.reserve[1]
	var slime_id: int = slime.instance_id
	var zombie_id: int = zombie.instance_id
	_check(slime_id != zombie_id, "each hatch gets its own instance")
	var gold_before_deploy: int = run.gold
	_check(build.place_reserve(slime_id, 5), "a reserve monster deploys into an open room")
	_check(build.reserve.size() == 1, "deployment removes it from the reserve")
	_check(graph.get_room(5).monsters.size() == 1, "the deployed monster joins the room")
	var deployed: MonsterState = graph.get_room(5).monsters[0]
	_check(deployed.instance_id == slime_id, "the deployed instance is the hatched one")
	_check(deployed.home_room_id == 5 and deployed.room_id == 5, "deployment sets the new home")
	_check(deployed.position_px == graph.room_center_px(5), "deployment centers the token")
	_check(run.gold == gold_before_deploy, "reserve deployment is free")
	_check(not build.place_reserve(slime_id, 5), "the same reserve id cannot deploy twice")
	_check(not build.place_reserve(99999, 5), "an unknown reserve id is refused")

	var trap_room: RoomState = graph.get_room(8)
	trap_room.trap = TrapStateScript.new(_data.get_trap_def("spike_pit"), 8)
	_check(not build.place_reserve(zombie_id, 8), "a trap room rejects a reserve monster")
	_check(build.reserve.size() == 1, "the refused deployment keeps the reserve")
	trap_room.trap = null

	for index in 3:
		_check(build.place_monster(5, "bat"), "the deployment room fills under the cap")
	_check(not build.place_reserve(zombie_id, 5), "a full room rejects a reserve monster")
	_check(build.reserve.size() == 1, "the full-room refusal keeps the reserve")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the post-deploy board is legal")


func _test_egg_damage_and_no_credit() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(11, 120)
	var build = BuildSystemScript.new(
		graph, run, _data.get_costs(), _data.get_monster_defs(),
		_data.get_trap_defs(), _data.get_item_defs(), _data.get_rearm_costs(),
		_data.get_egg_defs()
	)
	_check(build.place_egg(1, "slime_egg"), "the combat test buys an egg")
	var room: RoomState = graph.get_room(1)
	var egg: EggState = room.eggs[0]
	var egg_id: int = egg.instance_id
	var hero = HeroStateScript.peasant(1)
	hero.hp = 9999
	hero.max_hp = 9999
	hero.attack = 5
	hero.attack_interval_s = 0.1
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(
		graph, run, LootSystemScript.new(7, 10), heroes
	)
	var destroyed: Array = []
	sim.egg_destroyed.connect(func(id: int, room_id: int) -> void: destroyed.append([id, room_id]))
	_check(sim.start(), "the egg raid starts")
	var saw_damage: bool = false
	var guard: int = 0
	while not sim.is_finished() and guard < 4000:
		sim.step()
		if egg.hp > 0 and egg.hp < egg.max_hp:
			saw_damage = true
		guard += 1
	_check(sim.is_finished(), "the egg raid finishes")
	_check(saw_damage, "heroes damage the egg before destroying it")
	_check(destroyed.size() == 1, "the sim emits one egg_destroyed signal")
	_check(
		destroyed.size() == 1 and destroyed[0][0] == egg_id and destroyed[0][1] == 1,
		"the signal carries the egg id and room id"
	)
	_check(room.eggs.is_empty(), "a destroyed egg is erased from its room at once")
	_check(room.content_slot_count() == 0, "erasing the egg frees the monster slot")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the board is legal before validation")
	_check(sim.eggs_destroyed_total == 1, "the sim counts the destroyed egg")
	_check(int(sim.summary().get("eggs_destroyed", 0)) == 1, "the summary reports eggs_destroyed")
	_check(sim.kills == 0 and hero.kills == 0, "the smashed egg credits no hero kill")
	_check(sim.monsters_downed_total == 0, "the smashed egg is not a monster down")
	_check(int(sim.summary().get("bounty", -1)) == 0, "the smashed egg pays no bounty")
	_check(run.heroes_killed == 0 and run.monsters_spawned == 0, "no run totals are credited")
	_check(build.advance_eggs().is_empty() and build.reserve.is_empty(), "a destroyed egg never hatches")
	_check(
		sim.ultimate.ready_rooms().is_empty() and sim.ultimate.hits == 0,
		"eggs never charge the rhythm ultimate"
	)


func _test_game_state_cleanup_and_loss() -> void:
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		return
	_check(
		state.has_method("finish_results")
		and not state.has_method("enter_store")
		and not state.has_method("leave_store"),
		"results finish straight into build"
	)
	state.new_run(3)
	_check(state.phase == state.Phase.BUILD, "the M5 run starts in build")
	_check(state.run.gold == 120, "the M5 run starts with 120g")
	_check(state.build.place_egg(1, "slime_egg"), "the run buys a level-1 egg")
	_check(state.build.place_monster(5, "slime"), "a lone slime waits in room 5")
	_check(state.build.place_monster(2, "bat"), "a bat waits in room 2")
	_check(state.build.place_monster(8, "skeleton"), "a downed guard waits in room 8")
	var skeleton: MonsterState = state.graph.get_room(8).monsters[0]
	skeleton.take_damage(skeleton.max_hp)
	var bat: MonsterState = state.graph.get_room(2).monsters[0]
	state.graph.get_room(2).monsters.erase(bat)
	state.graph.get_room(5).monsters.append(bat)
	bat.room_id = 5
	_check(state.graph.set_lock(1, 2, 1), "the cleanup test installs the one lock")
	_check(state.start_raid(), "the egg raid starts")
	# start() re-locks the door; open it now so cleanup has to reset it.
	state.graph.lock_open = true
	for hero in state.raid.heroes:
		hero.state = HeroStateScript.State.DOWNED
		hero.hp = 0
	state.raid.step()
	_check(state.phase == state.Phase.RESULTS, "the egg raid reaches results")
	var room: RoomState = state.graph.get_room(1)
	_check(room.eggs.size() == 1, "an egg does not hatch during results")
	_check(state.build.reserve.is_empty(), "no reserve monster exists before cleanup")
	_check(state.graph.lock_open, "the door stays open until cleanup")
	_check(
		state.graph.get_room(5).monsters.size() == 2
		and state.graph.get_room(5).monsters.has(bat),
		"the bat still roosts with the slime; neither has split or returned yet"
	)
	_check(not skeleton.is_alive(), "the downed guard waits for cleanup")

	_check(state.finish_results(), "results finish directly into build")
	_check(state.phase == state.Phase.BUILD, "the run returns to build")
	_check(state.run.level == 2, "cleanup advances the run level")
	_check(state.raid == null, "the finished raid is cleared")
	_check(not state.graph.lock_open, "cleanup re-locks the door first")
	_check(
		bat.room_id == bat.home_room_id
		and state.graph.get_room(2).monsters.has(bat)
		and not state.graph.get_room(5).monsters.has(bat),
		"roaming bats return to their lair"
	)
	_check(state.last_split_rooms.has(5) and state.graph.get_room(5).monsters.size() == 2, "the lone living slime splits")
	_check(room.eggs.is_empty() and state.build.reserve.size() == 1, "the surviving egg hatches")
	_check(
		state.last_hatched.size() == 1
		and str(state.last_hatched[0].get("name", "")) == "Slime",
		"the hatch is recorded"
	)
	_check(skeleton.is_alive() and skeleton.hp == skeleton.max_hp, "downed guards restore after hatching")

	# The §5 roster is expensive; top up so the wipe-test egg is affordable.
	state.run.gold = 40
	_check(state.build.place_egg(2, "slime_egg"), "the post-build run buys another egg")
	_check(state.build.incubating_count() == 1, "the wipe-test egg incubates")
	state.run.gold = 0
	_check(state.start_raid(), "the broke run still starts a raid")
	for hero in state.raid.heroes:
		hero.state = HeroStateScript.State.DOWNED
		hero.hp = 0
	state.raid.step()
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check(state.end_reason == "hoard_empty", "the run ends on the Hoard loss")
	_check(state.graph.get_room(2).eggs.size() == 1, "a lost run never hatches its eggs")
	_check(state.build.reserve.size() == 1, "the loss leaves the old reserve alone")
	_check(state.last_hatched.is_empty(), "a lost run clears the hatch record")
	_check(state.run.level == 2, "a loss never advances the level")

	state.new_run(4)
	_check(state.phase == state.Phase.BUILD, "a fresh run returns to build")
	_check(state.run.level == 1, "a fresh run restarts at level 1")
	_check(state.run.gold == 120, "a fresh run refills the hoard")
	_check(state.build.incubating_count() == 0, "a fresh run drops unhatched eggs")
	_check(state.build.reserve.is_empty(), "a fresh run drops the reserve")
	_check(not _has_property(state.build, "egg_offer"), "a fresh run has no offer card state")


func _new_build(run_seed: int, level: int, gold: int) -> Array:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(run_seed, gold)
	run.level = level
	var build = BuildSystemScript.new(
		graph,
		run,
		_data.get_costs(),
		_data.get_monster_defs(),
		_data.get_trap_defs(),
		_data.get_item_defs(),
		_data.get_rearm_costs(),
		_data.get_egg_defs()
	)
	return [graph, run, build]


func _has_property(obj: Object, property_name: String) -> bool:
	for info in obj.get_property_list():
		if str(info.get("name", "")) == property_name:
			return true
	return false


func _errors_contain(errors: PackedStringArray, text: String) -> bool:
	for message in errors:
		if text in message:
			return true
	return false


func _finish() -> void:
	if _failures == 0:
		print("M5 logic checks passed (egg pool, HP, slot sharing, incubation, reserve, no hatch on loss or destruction).")
		quit(0)
	else:
		push_error("M5 logic checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
