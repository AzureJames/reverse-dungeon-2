extends SceneTree

## Headless M5 acceptance check: the four-row egg pool, configured-discount egg
## prices, fragile damageable eggs, slot sharing with guards, incubation counted
## in completed raids, the free reserve, and the no-hatch-on-loss / no-hatch-on-
## destruction rules wired through GameState. There is no deterministic offer
## machine and no level gate: every egg row carries its own Buy Egg card in the
## Monsters tab's egg section.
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
	var monster_defs: Dictionary = data.get_monster_defs()
	_check(
		eggs.size() == 4 and eggs.has("bat_egg") and eggs.has("skeleton_egg")
		and eggs.has("zombie_egg") and eggs.has("dragon_whelp_egg"),
		"the egg pool is the four-row Monsters-tab section"
	)
	_check(
		not eggs.has("slime_egg") and not eggs.has("golem_egg"),
		"dropped egg rows are gone"
	)
	var price_ratio: float = float(data.get_egg_price_percent()) / 100.0
	_check(price_ratio > 0.0 and price_ratio <= 1.0, "egg prices scale from the roster")
	var hatched_ids: Dictionary = {}
	for egg_id in eggs:
		var egg: EggDef = eggs[egg_id]
		_check(egg.id == egg_id, "the egg id is its monster plus _egg")
		_check(not hatched_ids.has(egg.monster_id), "each monster has one egg row")
		hatched_ids[egg.monster_id] = true
		var monster: MonsterDef = monster_defs.get(egg.monster_id, null)
		_check(monster != null, "%s hatches a roster monster" % egg_id)
		if monster != null:
			var expected: int = maxi(1, roundi(float(monster.cost) * price_ratio))
			_check(
				egg.price == expected,
				"%s price follows the configured share of %s" % [egg_id, monster.id]
			)
			_check(egg.monster_name == monster.display_name, "the egg carries the hatch name")
			_check(
				egg.hatch_hp > 0 and egg.hatch_hp <= monster.max_hp,
				"%s HP is a fragile fraction of the hatch monster" % egg_id
			)
		_check(egg.incubation_raids == 1 or egg.incubation_raids == 2, "incubation is 1 or 2 raids")
		_check(egg.is_offered_at(1), "eggs have no level gate")
		var egg_state: EggState = EggStateScript.new(egg, 1, 900)
		_check(
			egg_state.hp == egg.hatch_hp and egg_state.max_hp == egg.hatch_hp,
			"a placed egg starts at its full hatch HP"
		)
		_check(egg_state.is_alive(), "a fresh egg is alive")
	var bat_egg: EggDef = data.get_egg_def("bat_egg")
	var skeleton_egg: EggDef = data.get_egg_def("skeleton_egg")
	var whelp_egg: EggDef = data.get_egg_def("dragon_whelp_egg")
	_check(
		bat_egg != null and skeleton_egg != null and whelp_egg != null,
		"named pool rows exist"
	)
	if bat_egg != null:
		_check(
			bat_egg.price == _egg_price_for(data, "bat"),
			"the bat egg follows its roster price"
		)
	if skeleton_egg != null:
		_check(
			skeleton_egg.price == _egg_price_for(data, "skeleton"),
			"the skeleton egg follows its roster price"
		)
	if whelp_egg != null:
		_check(
			whelp_egg.price == _egg_price_for(data, "dragon_whelp"),
			"the whelp egg follows its roster price"
		)
		_check(whelp_egg.display_name == "Red Dragon Egg", "the whelp egg keeps its special name")
	var zombie_egg: EggDef = data.get_egg_def("zombie_egg")
	_check(
		data.get_monster_def("zombie").display_name == "Frank"
		and zombie_egg != null and zombie_egg.display_name == "Frank Egg"
		and zombie_egg.monster_name == "Frank",
		"the zombie row is named Frank and its egg reads Frank Egg"
	)
	if bat_egg != null and zombie_egg != null:
		_check(
			zombie_egg.incubation_raids > bat_egg.incubation_raids,
			"deeper eggs take more raids"
		)
	_check(data.get_egg_def("missing_egg") == null, "an unknown egg id returns null")

	var tiny: EggDef = EggDef.new()
	tiny.id = "tiny_egg"
	tiny.hatch_hp = 3
	var tiny_state: EggState = EggStateScript.new(tiny, 1, 901)
	_check(
		tiny_state.max_hp > tiny.hatch_hp and tiny_state.hp == tiny_state.max_hp,
		"egg HP has a floor"
	)
	_check(not tiny_state.take_damage(0), "a zero-damage hit does nothing")
	var hurt: EggState = EggStateScript.new(bat_egg, 1, 902)
	_check(not hurt.take_damage(hurt.max_hp - 1) and hurt.is_alive(), "a wounded egg is still a defender")
	_check(hurt.take_damage(1) and not hurt.is_alive() and hurt.hp == 0, "a lethal hit destroys an egg")
	_check(not hurt.take_damage(5), "a destroyed egg cannot be damaged again")

	# The offer/depth-roll machinery is gone; every egg row is offered.
	var parts: Array = _new_build(0, 1, maxi(0, data.get_start_gold()))
	var build = parts[2]
	_check(not TestHelpers.has_property(build, "egg_offer"), "BuildSystem has no egg_offer")
	_check(not TestHelpers.has_property(build, "egg_offer_level"), "BuildSystem has no offer level")
	_check(not build.has_method("refresh_egg_offer"), "the deterministic offer roll is gone")
	_check(build.place_egg(1, "bat_egg"), "a bat egg is directly buyable at level 1")
	_check(not build.place_egg(1, "golem_egg"), "a removed egg row is refused")
	_check(not build.last_error.is_empty(), "an unknown egg row reports an error")


func _test_egg_placement_and_slots() -> void:
	var egg_def: EggDef = _data.get_egg_def("bat_egg")
	_check(egg_def != null, "the bat egg row is available")
	if egg_def == null:
		return
	var funds: int = maxi(
		_data.get_start_gold(), egg_def.price * RoomValidatorScript.MONSTER_CAP
	)
	var parts: Array = _new_build(0, 1, funds)
	var graph = parts[0]
	var run = parts[1]
	var build = parts[2]
	var start_gold: int = run.gold
	_check(not build.place_egg(0, "bat_egg"), "the entrance cannot hold an egg")
	_check(not build.last_error.is_empty(), "fixed-room refusal reports an error")
	_check(not build.place_egg(3, "bat_egg"), "a sealed room cannot hold an egg")
	_check(run.gold == start_gold, "refused eggs cost nothing")

	var path_before: Array[int] = PathfinderScript.find_path(
		graph, DungeonGraph.ENTRANCE_ID, DungeonGraph.HOARD_ID
	)
	var priority_before: int = PathfinderScript.priority_for(graph.get_room(1))
	_check(build.place_egg(1, "bat_egg"), "an affordable egg is placed in an open room")
	_check(
		run.gold == start_gold - egg_def.price,
		"the egg deducts its configured price"
	)
	var room: RoomState = graph.get_room(1)
	_check(room.eggs.size() == 1, "the room tracks one egg")
	_check(room.content_slot_count() == 1, "the egg uses one monster slot")
	_check(not room.is_content_empty(), "an egg makes the room non-empty")
	_check(not room.content_label().is_empty(), "the room labels the egg")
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
		not RoomValidatorScript.content_error(
			graph, 1, RoomValidatorScript.CONTENT_TRAP
		).is_empty(),
		"an egg room rejects a trap"
	)
	var gold_before_refills: int = run.gold
	for index in 3:
		_check(build.place_egg(1, "bat_egg"), "repeat purchases fill the room")
	_check(room.content_slot_count() == RoomValidatorScript.MONSTER_CAP, "eggs fill all monster slots")
	_check(
		run.gold == gold_before_refills - 3 * egg_def.price,
		"each refill deducts the configured price"
	)
	_check(not build.place_egg(1, "bat_egg"), "a fifth egg is rejected")
	_check(not build.last_error.is_empty(), "the slot cap reports an error")
	_check(not build.place_monster(1, "slime"), "a guard cannot join a full egg room")
	_check(run.gold == gold_before_refills - 3 * egg_def.price, "rejected content costs nothing")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "a room full of eggs is legal")
	_check(not room.content_label().is_empty(), "the repeated eggs stay labelled")

	var fifth: EggState = EggStateScript.new(egg_def, 1, 903)
	room.eggs.append(fifth)
	_check(not RoomValidatorScript.board_errors(graph).is_empty(), "one egg past the cap trips validation")
	room.eggs.erase(fifth)

	var trap_graph = DungeonGraphScript.new()
	var trap_run = DungeonRunScript.new(0, maxi(0, _data.get_start_gold()))
	var trap_build = BuildSystemScript.new(
		trap_graph, trap_run, _data.get_costs(), _data.get_monster_defs(),
		_data.get_trap_defs(), _data.get_item_defs(), _data.get_egg_defs()
	)
	_check(trap_build.place_trap(1, "spike_pit"), "the trap test arms a spike pit")
	_check(not trap_build.place_egg(1, "bat_egg"), "a trap room rejects an egg")
	_check(not trap_build.last_error.is_empty(), "the XOR rule reports an error")
	trap_graph.get_room(1).eggs.append(EggStateScript.new(egg_def, 1, 904))
	_check(
		not RoomValidatorScript.board_errors(trap_graph).is_empty(),
		"an egg plus a trap is a board error"
	)

	var split_graph = DungeonGraphScript.new()
	var split_run = DungeonRunScript.new(0, maxi(0, _data.get_start_gold()))
	var split_build = BuildSystemScript.new(
		split_graph, split_run, _data.get_costs(), _data.get_monster_defs(),
		_data.get_trap_defs(), _data.get_item_defs(), _data.get_egg_defs()
	)
	_check(split_build.place_monster(1, "slime"), "the split test places a slime")
	for index in 3:
		_check(split_build.place_egg(1, "bat_egg"), "the split room fills with eggs")
	_check(split_build.split_slimes().is_empty(), "a slime sharing slots with eggs does not split")


func _test_incubation_and_hatch() -> void:
	var bat_egg_def: EggDef = _data.get_egg_def("bat_egg")
	var zombie_def: EggDef = _data.get_egg_def("zombie_egg")
	_check(bat_egg_def != null and zombie_def != null, "the incubation rows exist")
	if bat_egg_def == null or zombie_def == null:
		return
	var bat_def = _data.get_monster_def("bat")
	var bat_cost: int = 0 if bat_def == null else bat_def.cost
	var funds: int = maxi(
		_data.get_start_gold(),
		bat_egg_def.price + zombie_def.price + 3 * bat_cost + 1
	)
	var parts: Array = _new_build(5, 4, funds)
	var graph = parts[0]
	var run = parts[1]
	var build = parts[2]
	var start_gold: int = run.gold
	_check(build.place_egg(1, "bat_egg"), "the incubation test buys a short egg")
	_check(build.place_egg(6, "zombie_egg"), "the incubation test buys a deeper egg")
	_check(build.incubating_count() == 2, "two eggs are incubating")
	var bat_egg: EggState = graph.get_room(1).eggs[0]
	var zombie_egg: EggState = graph.get_room(6).eggs[0]
	_check(bat_egg.hp == bat_egg.max_hp, "the cheap egg is untouched at full HP")
	_check(zombie_egg.hp == zombie_egg.max_hp, "the deep egg is untouched at full HP")
	_check(
		zombie_egg.raids_left == zombie_def.incubation_raids,
		"the deep egg starts with its configured raids"
	)
	_check(
		zombie_def.incubation_raids > bat_egg_def.incubation_raids,
		"the deep egg takes longer to hatch"
	)

	var first: Array[Dictionary] = build.advance_eggs()
	_check(
		first.size() == 1
			and str(first[0].get("monster_id", "")) == bat_egg.def.monster_id,
		"one completed raid hatches the cheap egg"
	)
	_check(graph.get_room(1).eggs.is_empty(), "the hatched egg leaves its room")
	_check(
		bat_egg.hp == bat_egg.max_hp and not graph.get_room(1).eggs.has(bat_egg),
		"the untouched egg is removed whole at hatch"
	)
	_check(
		zombie_egg.raids_left == zombie_def.incubation_raids - 1,
		"the deep egg needs another completed raid"
	)
	_check(build.reserve.size() == 1, "the hatched monster waits in the reserve")
	var hatched: MonsterState = build.reserve[0]
	_check(hatched.def_id == bat_egg.def.monster_id, "the reserve holds the hatch monster")
	_check(hatched.is_alive() and hatched.hp == hatched.max_hp, "a hatch arrives at full HP")
	_check(hatched.home_room_id == -1 and hatched.room_id == -1, "a reserve monster has no room")
	_check(build.find_reserve(hatched.instance_id) == hatched, "the reserve is searchable by id")
	_check(build.find_reserve(-5) == null, "an unknown reserve id returns null")

	var second: Array[Dictionary] = build.advance_eggs()
	_check(
		second.size() == 1
			and str(second[0].get("monster_id", "")) == zombie_egg.def.monster_id,
		"the second raid hatches the deep egg"
	)
	_check(
		zombie_egg.hp == zombie_egg.max_hp and not graph.get_room(6).eggs.has(zombie_egg),
		"the untouched deep egg also hatches whole"
	)
	_check(build.incubating_count() == 0, "no eggs are left incubating")
	_check(build.reserve.size() == 2, "two monsters wait in the reserve")
	_check(build.advance_eggs().is_empty(), "hatching again changes nothing")
	_check(
		run.level == 4
			and run.gold == start_gold - bat_egg_def.price - zombie_def.price,
		"eggs were the only spending"
	)

	var frank: MonsterState = build.reserve[1]
	var hatched_id: int = hatched.instance_id
	var frank_id: int = frank.instance_id
	_check(hatched_id != frank_id, "each hatch gets its own instance")
	var gold_before_deploy: int = run.gold
	_check(build.place_reserve(hatched_id, 5), "a reserve monster deploys into an open room")
	_check(build.reserve.size() == 1, "deployment removes it from the reserve")
	_check(graph.get_room(5).monsters.size() == 1, "the deployed monster joins the room")
	var deployed: MonsterState = graph.get_room(5).monsters[0]
	_check(deployed.instance_id == hatched_id, "the deployed instance is the hatched one")
	_check(deployed.home_room_id == 5 and deployed.room_id == 5, "deployment sets the new home")
	_check(deployed.position_px == graph.room_center_px(5), "deployment centers the token")
	_check(run.gold == gold_before_deploy, "reserve deployment is free")
	_check(not build.place_reserve(hatched_id, 5), "the same reserve id cannot deploy twice")
	_check(not build.place_reserve(99999, 5), "an unknown reserve id is refused")

	var trap_room: RoomState = graph.get_room(8)
	var trap_def: TrapDef = _data.get_trap_def("spike_pit")
	_check(trap_def != null, "the trap row is available")
	if trap_def != null:
		trap_room.trap = TrapStateScript.new(trap_def, 8)
	_check(not build.place_reserve(frank_id, 8), "a trap room rejects a reserve monster")
	_check(build.reserve.size() == 1, "the refused deployment keeps the reserve")
	trap_room.trap = null

	for index in 3:
		_check(build.place_monster(5, "bat"), "the deployment room fills under the cap")
	_check(not build.place_reserve(frank_id, 5), "a full room rejects a reserve monster")
	_check(build.reserve.size() == 1, "the full-room refusal keeps the reserve")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "the post-deploy board is legal")


func _test_egg_damage_and_no_credit() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(11, maxi(0, _data.get_start_gold()))
	var build = BuildSystemScript.new(
		graph, run, _data.get_costs(), _data.get_monster_defs(),
		_data.get_trap_defs(), _data.get_item_defs(), _data.get_egg_defs()
	)
	_check(build.place_egg(1, "bat_egg"), "the combat test buys an egg")
	var room: RoomState = graph.get_room(1)
	var egg: EggState = room.eggs[0]
	var egg_id: int = egg.instance_id
	var hero = HeroStateScript.peasant(1)
	hero.hp = 9999
	hero.max_hp = 9999
	hero.attack = 5
	hero.attack_interval_s = 0.1
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, _loot(), heroes)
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
	_check(state.run.gold == _data.get_start_gold(), "the run starts with the configured Hoard")
	# Top up from the live prices so the cleanup scenario can still field three
	# guards and an egg without changing its content assertions.
	var cleanup_egg: EggDef = _data.get_egg_def("bat_egg")
	var cleanup_cost: int = 0 if cleanup_egg == null else cleanup_egg.price
	for monster_id in ["slime", "bat", "skeleton"]:
		var monster_def = _data.get_monster_def(str(monster_id))
		if monster_def != null:
			cleanup_cost += monster_def.cost
	state.run.gold = cleanup_cost + 1
	_check(state.build.place_egg(1, "bat_egg"), "the run buys a level-1 egg")
	_check(state.build.place_monster(5, "slime"), "a lone slime waits in room 5")
	_check(state.build.place_monster(6, "bat"), "a bat waits in room 6")
	_check(state.build.place_monster(10, "skeleton"), "a downed guard waits in room 10")
	var skeleton: MonsterState = state.graph.get_room(10).monsters[0]
	skeleton.take_damage(skeleton.max_hp)
	var bat: MonsterState = state.graph.get_room(6).monsters[0]
	state.graph.get_room(6).monsters.erase(bat)
	state.graph.get_room(5).monsters.append(bat)
	bat.room_id = 5
	_check(state.graph.set_lock(1, 5, 1), "the cleanup test installs the one lock")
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
	var level_before: int = state.run.level

	_check(state.finish_results(), "results finish directly into build")
	_check(state.phase == state.Phase.BUILD, "the run returns to build")
	_check(state.run.level == level_before + 1, "cleanup advances the run level")
	_check(state.raid == null, "the finished raid is cleared")
	_check(not state.graph.lock_open, "cleanup re-locks the door first")
	_check(
		bat.room_id == bat.home_room_id
		and state.graph.get_room(6).monsters.has(bat)
		and not state.graph.get_room(5).monsters.has(bat),
		"roaming bats return to their lair"
	)
	_check(state.last_split_rooms.has(5) and state.graph.get_room(5).monsters.size() == 2, "the lone living slime splits")
	_check(room.eggs.is_empty() and state.build.reserve.size() == 1, "the surviving egg hatches")
	var reserve_id: String = "" if state.build.reserve.is_empty() else state.build.reserve[0].def_id
	_check(
		state.last_hatched.size() == 1
			and str(state.last_hatched[0].get("monster_id", "")) == reserve_id,
		"the hatch records the reserve monster"
	)
	_check(skeleton.is_alive() and skeleton.hp == skeleton.max_hp, "downed guards restore after hatching")

	# Top up so the wipe-test egg is affordable at its configured price.
	var wipe_egg: EggDef = _data.get_egg_def("bat_egg")
	state.run.gold = wipe_egg.price + 1 if wipe_egg != null else 0
	_check(state.build.place_egg(6, "bat_egg"), "the post-build run buys another egg")
	_check(state.build.incubating_count() == 1, "the wipe-test egg incubates")
	var level_before_wipe: int = state.run.level
	state.run.gold = 0
	_check(state.start_raid(), "the broke run still starts a raid")
	for hero in state.raid.heroes:
		hero.state = HeroStateScript.State.DOWNED
		hero.hp = 0
	state.raid.step()
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check(state.end_reason == "hoard_empty", "the run ends on the Hoard loss")
	_check(state.graph.get_room(6).eggs.size() == 1, "a lost run never hatches its eggs")
	_check(state.build.reserve.size() == 1, "the loss leaves the old reserve alone")
	_check(state.last_hatched.is_empty(), "a lost run clears the hatch record")
	_check(state.run.level == level_before_wipe, "a loss never advances the level")

	state.new_run(4)
	_check(state.phase == state.Phase.BUILD, "a fresh run returns to build")
	_check(state.run.level == 1, "a fresh run restarts at level 1")
	_check(state.run.gold == _data.get_start_gold(), "a fresh run refills the Hoard")
	_check(state.build.incubating_count() == 0, "a fresh run drops unhatched eggs")
	_check(state.build.reserve.is_empty(), "a fresh run drops the reserve")
	_check(not TestHelpers.has_property(state.build, "egg_offer"), "a fresh run has no offer card state")


func _egg_price_for(data, monster_id: String) -> int:
	var monster: MonsterDef = data.get_monster_defs().get(monster_id, null)
	if monster == null:
		return -1
	return maxi(1, roundi(float(monster.cost) * float(data.get_egg_price_percent()) / 100.0))


func _loot() -> LootSystem:
	if _data == null:
		return LootSystemScript.new(0, 0)
	return LootSystemScript.new(
		_data.get_theft_per_hero_level(),
		_data.get_bounty_per_hero_level(),
		_data.get_bounty_reduced_from_level(),
		_data.get_late_bounty_per_hero_level()
	)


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
		_data.get_egg_defs()
	)
	return [graph, run, build]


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
