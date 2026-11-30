extends SceneTree

## Headless M2 scene check: the roster loads, clicks place monsters, the wave
## fights, the ultimate fires on a click, results return to build, monsters
## restore to full HP, and a placed bat carries its roaming state.
## Run: godot --headless --path . --script res://tests/test_m2_scene.gd

const RhythmUltimateScript = preload("res://scripts/systems/rhythm_ultimate.gd")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	await process_frame

	var state = root.get_node_or_null("GameState")
	var data = root.get_node_or_null("DataDB")
	_check(state != null, "GameState autoload exists")
	_check(data != null, "DataDB autoload exists")
	if state == null or data == null:
		scene.queue_free()
		_finish()
		return
	var bus = root.get_node_or_null("EventBus")
	var unit_damaged_events: Array = []
	var hero_damaged_events: Array = []
	var bounty_events: Array = []
	if bus != null:
		bus.unit_damaged.connect(
			func(unit_id: int, room_id: int, damage: int, source: String) -> void:
				unit_damaged_events.append([unit_id, room_id, damage, source])
		)
		bus.hero_damaged.connect(
			func(hero_id: int, room_id: int, damage: int, source: String) -> void:
				hero_damaged_events.append([hero_id, room_id, damage, source])
		)
		bus.bounty_paid.connect(
			func(amount: int, room_id: int, hero_id: int) -> void:
				bounty_events.append([amount, room_id, hero_id])
		)
	var controller: Node = scene
	controller.set_process(false)
	var hud = scene.get_node_or_null("UI/HUD")
	_check(hud != null, "the HUD is a contained scene node")
	if hud == null:
		scene.queue_free()
		_finish()
		return
	var gold_label: Label = hud.gold_label
	var status_label: Label = hud.status_label
	var help_label: Label = hud.help_label
	var unit_view: Node = scene.get_node_or_null("UnitView")
	var raid_view: Node = scene.get_node_or_null("RaidView")
	_check(gold_label != null and status_label != null and help_label != null, "HUD widgets exist")
	_check(unit_view != null, "UnitView exists")
	_check(raid_view != null, "RaidView exists")
	if gold_label == null or status_label == null or help_label == null:
		scene.queue_free()
		_finish()
		return

	_check(not data.has_errors(), "DataDB loads without errors")
	var defs: Dictionary = data.get_monster_defs()
	_check(not defs.is_empty(), "the roster loads monsters")
	var roles: Dictionary = {}
	for def_id in defs:
		var def: MonsterDef = defs[def_id]
		roles[def.role] = true
	_check(roles.has("tank"), "roster covers tank")
	_check(roles.has("glass_cannon"), "roster covers glass cannon")
	_check(roles.has("healer"), "roster covers healer")
	_check(data.get_monster_def("dragon_whelp").egg_only, "dragon whelp is egg-only")
	_check(data.get_monster_def("mimic").draws_heroes, "the mimic carries an innate lure")
	_check(
		not data.get_monster_def("blue_dragon").egg_only,
		"the blue dragon is direct stock"
	)
	_check(MonsterArt.has_art("blue_dragon"), "the blue dragon has sprite art")
	_check(
		hud.monster_egg_buttons["blue_dragon"].disabled,
		"the blue dragon has no Buy Egg row"
	)

	_check(state.phase == state.Phase.BUILD, "the scene starts in build")
	# Generous fixture funding keeps placement checks independent of price tuning.
	var placement_budget: int = 9999
	state.run.gold = placement_budget
	_check(hud.tab_buttons.size() == 3, "the sidebar has three stock tabs")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_SOULS"),
		"there is no Souls tab"
	)
	_check(not hud.tab_buttons.has("eggs"), "there is no EGGS tab")
	_check(hud.monster_buttons.size() == defs.size(), "the sidebar lists the full roster")
	_check(hud.monster_rows.size() == defs.size(), "the sidebar has one row per monster")
	for def_id in defs:
		_check(hud.monster_buttons.has(def_id), "the build UI has a %s Buy Monster button" % def_id)
		_check(hud.monster_rows.has(def_id), "the build UI has a %s row" % def_id)
	_check(hud.monster_rows["slime"].is_visible_in_tree(), "the monster rows are visible in build")
	_check(
		hud.monster_buttons["slime"].is_visible_in_tree(),
		"the Buy Monster buttons are visible in build"
	)
	var whelp_card: Button = hud.monster_buttons["dragon_whelp"]
	_check(whelp_card.disabled, "the egg-only row's Buy Monster button is disabled")
	_check(
		hud.monster_egg_buttons.has("dragon_whelp")
			and hud.monster_egg_buttons["dragon_whelp"] != null,
		"the egg-only row keeps a Buy Egg button"
	)
	controller._select_monster("slime")
	controller._select_monster("dragon_whelp")
	_check(controller.selected_monster_id == "slime", "the egg-only refusal keeps the prior pick")

	controller.hovered_room = 1
	hud.monster_buttons["slime"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 1, "a click places a slime")
	_check(state.run.gold < placement_budget, "the placement spends gold")
	var gold_after_first: int = state.run.gold
	hud.monster_buttons["skeleton"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 2, "a second click places a skeleton")
	_check(state.run.gold < gold_after_first, "the second placement spends gold")
	var gold_after_second: int = state.run.gold

	controller.hovered_room = 2
	controller._select_monster("slime")
	controller._handle_click()
	_check(state.graph.get_room(2).monsters.size() == 1, "a lone slime is placed in room 3")
	_check(state.run.gold < gold_after_second, "the side placement spends gold")
	var gold_after_third: int = state.run.gold

	controller.hovered_room = 0
	controller._select_monster("slime")
	controller._handle_click()
	_check(state.graph.get_room(0).monsters.is_empty(), "the entrance cannot hold a monster")
	_check(state.run.gold == gold_after_third, "the fixed-room refusal costs nothing")

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the raid")
	_check(state.raid != null and state.raid.heroes.size() == 2, "the L1 wave has two peasants")
	_check(state.run.gold == gold_after_third, "the raid keeps the spent hoard")
	if state.raid == null:
		scene.queue_free()
		_finish()
		return

	var guard: int = 0
	while state.raid.ultimate.ready_room() != 1 and guard < 1000:
		state.raid.step()
		guard += 1
	_check(guard < 1000, "the first hero reaches the guarded room")
	_check(state.raid.ultimate.ready_room() == 1, "the room's skeleton is charged")

	controller.hovered_room = 1
	controller._handle_click()
	_check(state.raid.ultimate.active_room() == 1, "a click opens the ultimate")
	_check(state.raid.ultimate.is_circling(), "the ultimate starts with a circle")
	# A lead-in tap is ignored so the ring can be read before it fills.
	controller._handle_click()
	_check(state.raid.ultimate.is_circling(), "the lead-in tap leaves the ring running")
	var circle_length: int = state.raid.ultimate.circle_ticks(1)
	var lead: int = RhythmUltimateScript.CIRCLE_LEAD_TICKS
	var peak_tick: int = lead + ceili(
		RhythmUltimateScript.CIRCLE_PEAK_START * float(circle_length)
	)
	for _index in peak_tick:
		# The live game freezes the raid while the ULT owns screen centre; match
		# that here so combat cannot end the raid mid-minigame.
		state.raid.step_ultimate_only()
	controller._handle_click()
	_check(state.raid.ultimate.is_previewing(), "the circle tap opens the preview")
	_check(
		not str(state.raid.last_circle.get("circle_band", "")).is_empty(),
		"the circle tap is recorded"
	)
	# A tap during the parked preview never resolves the bar.
	for _index in RhythmUltimateScript.PREVIEW_TICKS - 1:
		state.raid.step_ultimate_only()
	controller._handle_click()
	_check(state.raid.last_ultimate.is_empty(), "a preview tap does not resolve the bar")
	_check(state.raid.input_log.size() == 2, "the activation and circle tap are logged")
	state.raid.step_ultimate_only()
	for _index in RhythmUltimateScript.METER_CENTER_TICKS:
		state.raid.step_ultimate_only()
	controller._handle_click()
	_check(state.raid.ultimate.hits >= 1, "the bar tap resolves")
	_check(int(state.raid.last_ultimate.get("damage", 0)) > 0, "the ultimate deals damage")
	_check(state.raid.input_log.size() == 3, "activation, circle tap and bar tap are logged")

	guard = 0
	while state.phase == state.Phase.RAID and guard < 4000:
		state.raid.step()
		guard += 1
	_check(state.phase == state.Phase.RESULTS, "the fight ends in results")
	_check(unit_damaged_events.size() > 0, "hero hits emit unit_damaged for VFX")
	_check(hero_damaged_events.size() > 0, "monster hits emit hero_damaged for VFX")
	var ultimate_hits: int = 0
	for event in hero_damaged_events:
		if str(event[3]) == "ultimate":
			ultimate_hits += 1
	_check(ultimate_hits >= 1, "the ultimate emits a gold damage event")
	_check(bounty_events.size() == 2, "each downed hero emits a bounty coin event")
	_check(state.run.gold > gold_after_third, "bounties refill the hoard")
	_check(int(state.last_raid_summary.get("downed", 0)) == 2, "both peasants are downed")
	_check(int(state.last_raid_summary.get("bounty", 0)) > 0, "the summary reports bounty income")
	_check(int(state.last_raid_summary.get("theft", -1)) == 0, "no theft reaches the hoard")
	_check(not hud.action_button.is_visible_in_tree(), "results hide the action button")

	# Every monster returns at full HP between raids; no wound carries over.
	var guards: Array = state.graph.get_room(1).monsters
	var living_guard: MonsterState = guards[0]
	living_guard.state = MonsterState.State.ALIVE
	living_guard.hp = maxi(1, living_guard.max_hp - 5)
	var downed_guard: MonsterState = guards[1]
	downed_guard.take_damage(downed_guard.max_hp)
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD, "the fade returns straight to build")
	_check(state.raid == null, "the finished raid is cleared for the build board")
	_check(state.run.level == 2, "the next build follows level 1")
	_check(
		living_guard.is_alive() and living_guard.hp == living_guard.max_hp,
		"a living guard heals to full HP between raids"
	)
	_check(
		downed_guard.is_alive() and downed_guard.hp == downed_guard.max_hp,
		"a downed guard restores at full HP"
	)
	_check(
		state.last_split_rooms.size() == 1 and state.last_split_rooms[0] == 2,
		"the untouched side-room slime splits"
	)
	_check(state.graph.get_room(2).monsters.size() == 2, "the split adds a second slime")
	for monster in state.graph.get_room(2).monsters:
		_check(monster.is_alive(), "the split slimes are alive")
		_check(monster.hp == monster.max_hp, "the split slimes are at full HP")
	_check(state.graph.get_room(1).monsters.size() == 2, "the paired slime does not split")

	_check(state.phase == state.Phase.BUILD, "the post-raid board stays in build")

	controller.hovered_room = 5
	var gold_before_late: int = state.run.gold
	hud.monster_buttons["goblin"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(5).monsters.size() == 1, "a late-roster card places a goblin")
	var goblin: MonsterState = state.graph.get_room(5).monsters[0]
	_check(goblin.def_id == "goblin", "the placed mid-roster monster is a goblin")
	_check(state.run.gold < gold_before_late, "the late-roster placement spends gold")
	var gold_after_goblin: int = state.run.gold

	controller._select_monster("bat")
	controller._handle_click()
	_check(state.graph.get_room(5).monsters.size() == 2, "a bat joins the goblin in room 5")
	var bat: MonsterState = state.graph.get_room(5).monsters[1]
	_check(bat.roams_between_rooms, "the placed bat carries the roaming trait")
	_check(state.run.gold < gold_after_goblin, "the bat placement spends gold")
	var gold_after_bat: int = state.run.gold

	# The four-monster cap, checked on the live scene after the raid. Two more
	# tokens are seeded directly so the spent hoard does not block the check.
	var bat_def: MonsterDef = data.get_monster_def("bat")
	_check(bat_def != null, "the bat definition loads for the cap check")
	if bat_def != null:
		for index in 2:
			state.graph.get_room(5).monsters.append(MonsterState.new(bat_def, 5, 900 + index))
	_check(state.graph.get_room(5).monsters.size() == 4, "room 5 holds four monsters")
	controller._select_monster("slime")
	controller._handle_click()
	_check(state.graph.get_room(5).monsters.size() == 4, "a fifth placement is rejected")
	_check(state.run.gold == gold_after_bat, "the rejected fifth placement costs nothing")

	scene.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M2 scene checks passed (roster, placement, combat, ultimate, slime split, restore, bat placement).")
		quit(0)
	else:
		push_error("M2 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
