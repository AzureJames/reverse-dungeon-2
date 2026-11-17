extends SceneTree

## Headless M5 acceptance check: the depth-weighted egg pool, prices, slot
## sharing with guards, incubation counted in completed raids, the reserve, and
## the "no hatch on a lost run" rule wired through GameState.
## Run: godot --headless --path . --script res://tests/test_m5.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const EggStateScript = preload("res://scripts/model/egg_state.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const TrapStateScript = preload("res://scripts/model/trap_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")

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
	_test_offer_depth_and_determinism()
	_test_egg_placement_and_slots()
	_test_incubation_and_hatch()
	_test_game_state_hatch_and_loss()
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
		_check(egg.min_level >= 1 and egg.min_level <= DungeonRun.MAX_LEVEL, "the depth gate is a level")
		_check(egg.weight > 0, "the pool weight is positive")
		_check(egg.incubation_raids == 1 or egg.incubation_raids == 2, "incubation is 1 or 2 raids")
		_check(egg.is_offered_at(egg.min_level), "a row is offered at its own min level")
		if egg.min_level > 1:
			_check(not egg.is_offered_at(egg.min_level - 1), "a row is hidden one level earlier")
	_check(data.get_egg_def("slime_egg").price == 8, "a 15g slime egg costs 8g")
	_check(data.get_egg_def("skeleton_egg").price == 18, "a 35g skeleton egg costs 18g")
	_check(data.get_egg_def("dragon_whelp_egg").price == 75, "a 150g whelp egg costs 75g")
	_check(data.get_egg_def("slime_egg").raids_text() == "1 raid", "a one-raid egg reads singular")
	_check(data.get_egg_def("zombie_egg").raids_text() == "2 raids", "a deep egg reads plural")
	_check(data.get_egg_def("dragon_whelp_egg").min_level == 12, "the whelp egg waits for level 12")
	_check(data.get_egg_def("zombie_egg").min_level == 4, "the zombie egg waits for level 4")
	_check(data.get_egg_def("missing_egg") == null, "an unknown egg id returns null")


func _test_offer_depth_and_determinism() -> void:
	var first: String = _offer_for(11, 1)
	_check(first == _offer_for(11, 1), "the same seed and level roll the same egg")
	var distinct: Dictionary = {}
	for run_seed in 24:
		var offer_id: String = _offer_for(run_seed, 1)
		distinct[offer_id] = true
		var offer: EggDef = _data.get_egg_def(offer_id)
		_check(offer != null and offer.min_level == 1, "level 1 only offers level-1 rows")
	_check(distinct.size() >= 2, "different seeds vary the level-1 offer")

	var parts: Array = _new_build(0, 1, 120)
	var run = parts[1]
	var build = parts[2]
	var offer: EggDef = build.refresh_egg_offer()
	_check(offer != null, "a fresh run rolls an egg offer")
	_check(build.egg_offer_level == 1, "the offer remembers its level")
	run.gold = 999
	_check(build.refresh_egg_offer() == offer, "spending gold does not reroll the offer")
	run.level = 20
	var deep_offer: EggDef = build.refresh_egg_offer()
	_check(build.egg_offer_level == 20, "a level advance rerolls the offer")
	_check(deep_offer != null and deep_offer.min_level <= 20, "the level-20 offer is legal")
	var level_one_seen: bool = false
	for run_seed in 64:
		var rolled_id: String = _offer_for(run_seed, 20)
		var rolled: EggDef = _data.get_egg_def(rolled_id)
		_check(rolled != null and rolled.min_level <= 20, "every deep offer is legal")
		if rolled != null and rolled.min_level == 1:
			level_one_seen = true
	_check(level_one_seen, "the pool stays weighted toward cheap rows at depth")


func _test_egg_placement_and_slots() -> void:
	var parts: Array = _new_build(0, 1, 120)
	var graph = parts[0]
	var run = parts[1]
	var build = parts[2]
	var egg_def: EggDef = _data.get_egg_def("slime_egg")
	_check(not build.place_egg(0, "slime_egg"), "the entrance cannot hold an egg")
	_check("cannot hold" in build.last_error, "fixed-room refusal explains itself")
	_check(not build.place_egg(3, "slime_egg"), "a sealed room cannot hold an egg")
	_check(not build.place_egg(1, "dragon_whelp_egg"), "a deep egg is gated at level 1")
	_check("not available at level 1" in build.last_error, "the depth gate explains itself")
	_check(run.gold == 120, "refused eggs cost nothing")

	_check(build.place_egg(1, "slime_egg"), "an affordable egg is placed in an open room")
	_check(run.gold == 112, "the slime egg costs 8g")
	var room: RoomState = graph.get_room(1)
	_check(room.eggs.size() == 1, "the room tracks one egg")
	_check(room.content_slot_count() == 1, "the egg uses one monster slot")
	_check(not room.is_content_empty(), "an egg makes the room non-empty")
	_check(room.content_label() == "Slime Egg", "the room label names the egg")
	_check(
		RoomValidatorScript.content_error(graph, 1, RoomValidatorScript.CONTENT_TRAP)
		.contains("already holds eggs"),
		"an egg room rejects a trap"
	)
	for index in 3:
		_check(build.place_egg(1, "slime_egg"), "repeat egg purchases fill the room")
	_check(room.content_slot_count() == 4, "four eggs fill all four slots")
	_check(run.gold == 88, "four slime eggs cost 32g")
	_check(not build.place_egg(1, "slime_egg"), "a fifth egg is rejected")
	_check("already holds 4 monster slots" in build.last_error, "the slot cap is explained")
	_check(not build.place_monster(1, "slime"), "a guard cannot join a full egg room")
	_check(run.gold == 88, "rejected content costs nothing")
	_check(RoomValidatorScript.board_errors(graph).is_empty(), "four eggs are a legal board")
	_check(room.content_label() == "Slime Egg ×4", "the label collapses repeated eggs")

	var fifth: EggState = EggStateScript.new(egg_def, 1, 900)
	room.eggs.append(fifth)
	var errors: PackedStringArray = RoomValidatorScript.board_errors(graph)
	_check(_errors_contain(errors, "cap 4"), "five eggs trip the room cap")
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
	trap_graph.get_room(1).eggs.append(EggStateScript.new(egg_def, 1, 901))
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
	var zombie_egg: EggState = graph.get_room(2).eggs[0]
	_check(zombie_egg.raids_left == 2, "the deep egg starts with two raids left")

	var first: Array[String] = build.advance_eggs()
	_check(first.size() == 1 and first[0] == "Slime", "one completed raid hatches the cheap egg")
	_check(graph.get_room(1).eggs.is_empty(), "the hatched egg leaves its room")
	_check(zombie_egg.raids_left == 1, "the deep egg needs a second raid")
	_check(build.reserve.size() == 1, "the hatched slime waits in the reserve")
	var slime: MonsterState = build.reserve[0]
	_check(slime.def_id == "slime", "the reserve holds the hatch monster")
	_check(slime.is_alive() and slime.hp == slime.max_hp, "a hatch arrives at full HP")
	_check(slime.home_room_id == -1 and slime.room_id == -1, "a reserve monster has no room")
	_check(build.find_reserve(slime.instance_id) == slime, "the reserve is searchable by id")
	_check(build.find_reserve(-5) == null, "an unknown reserve id returns null")

	var second: Array[String] = build.advance_eggs()
	_check(second.size() == 1 and second[0] == "Zombie", "the second raid hatches the deep egg")
	_check(build.incubating_count() == 0, "no eggs are left incubating")
	_check(build.reserve.size() == 2, "two monsters wait in the reserve")
	_check(build.advance_eggs().is_empty(), "hatching again changes nothing")
	_check(
		run.level == 4 and run.gold == 500 - 8 - _data.get_egg_def("zombie_egg").price,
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


func _test_game_state_hatch_and_loss() -> void:
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		return
	state.new_run(3)
	_check(state.phase == state.Phase.BUILD, "the M5 run starts in build")
	_check(state.run.gold == 120, "the M5 run starts with 120g")
	var offer: EggDef = state.build.refresh_egg_offer()
	_check(offer != null and offer.min_level <= 1, "the run has a level-1 egg offer")
	if offer == null:
		return
	_check(state.build.place_egg(1, offer.id), "the run buys its offered egg")
	_check(state.build.incubating_count() == 1, "the egg incubates before the raid")
	_check(state.start_raid(), "the egg raid starts")
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 4000:
		state.raid.step()
		guard += 1
	_check(state.phase == state.Phase.RESULTS, "the egg raid reaches results")
	_check(state.graph.get_room(1).eggs.size() == 1, "an egg does not hatch during results")
	_check(state.build.reserve.is_empty(), "no reserve monster exists before the store")
	_check(state.enter_store(), "results open the store")
	_check(state.phase == state.Phase.STORE, "the store follows the raid")
	_check(state.run.level == 2, "the store advances the run level")
	_check(state.graph.get_room(1).eggs.is_empty(), "the egg hatches at RESULTS -> STORE")
	_check(state.build.reserve.size() == 1, "the hatch lands in the reserve")
	_check(state.last_hatched.size() == 1, "the transition records the hatch")
	_check(state.build.egg_offer_level == 2, "the store rolls the next level's offer")
	_check(state.leave_store(), "the store returns to build")

	_check(state.build.place_egg(2, offer.id), "the post-store build buys another egg")
	_check(state.build.incubating_count() == 1, "the wipe-test egg incubates")
	state.run.gold = 0
	_check(state.start_raid(), "the broke run still starts a raid")
	guard = 0
	while state.phase == state.Phase.RAID and guard < 4000:
		state.raid.step()
		guard += 1
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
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
	_check(state.build.egg_offer != null, "a fresh run rolls an offer")
	_check(state.build.egg_offer_level == 1, "the fresh offer is for level 1")


func _offer_for(run_seed: int, level: int) -> String:
	var parts: Array = _new_build(run_seed, level, 120)
	var build = parts[2]
	var offer: EggDef = build.refresh_egg_offer()
	return "" if offer == null else offer.id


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


func _errors_contain(errors: PackedStringArray, text: String) -> bool:
	for message in errors:
		if text in message:
			return true
	return false


func _finish() -> void:
	if _failures == 0:
		print("M5 logic checks passed (egg pool, depth gate, slot sharing, incubation, reserve, no hatch on loss).")
		quit(0)
	else:
		push_error("M5 logic checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
