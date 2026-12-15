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
	if raid_view != null:
		# Enemy (hero) names are noise over the board: hidden by default, bosses
		# keep their slammed nameplate, and the HP bar rides just over the sprite.
		_check(not raid_view.hero_names_visible, "non-boss hero name labels start hidden")
		var label_peasant: HeroState = HeroState.archetype("h1", 1)
		_check(
			not raid_view.call("_show_hero_name", label_peasant),
			"a regular hero draws no inline name"
		)
		var label_boss: HeroState = HeroState.boss("h1", 5, 3.0, 2.0)
		_check(
			not raid_view.call("_show_hero_name", label_boss),
			"a boss keeps only its slammed nameplate"
		)
		raid_view.hero_names_visible = true
		_check(
			raid_view.call("_show_hero_name", label_peasant),
			"the view-only label toggle still works"
		)
		_check(
			not raid_view.call("_show_hero_name", label_boss),
			"the label toggle never doubles a boss label"
		)
		raid_view.hero_names_visible = false
		var view_constants: Dictionary = raid_view.get_script().get_script_constant_map()
		_check(
			float(view_constants.get("HP_OFFSET_Y", 99.0)) <= 5.0,
			"the hero HP bar sits just above the sprite top"
		)
		_check(
			view_constants.get("ULT_RETICLE_COLOR", Color.BLACK)
			!= view_constants.get("RETICLE_COLOR", Color.WHITE),
			"the ULT hero reticle uses its own colour"
		)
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
		not hud.monster_egg_buttons.has("blue_dragon"),
		"the blue dragon has no Buy Egg card"
	)

	_check(state.phase == state.Phase.BUILD, "the scene starts in build")
	# Generous fixture funding keeps placement checks independent of price tuning.
	var placement_budget: int = 9999
	state.run.gold = placement_budget
	_check(hud.tab_buttons.size() == 4, "the sidebar has four stock tabs")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_SOULS"),
		"there is no Souls tab"
	)
	_check(hud.tab_buttons.has(hud.TAB_EGGS), "the EGGS tab is registered")
	_check(hud.tab_buttons.has("eggs"), "the EGGS tab id is eggs")
	var direct_stock: int = 0
	for def_id in defs:
		if not defs[def_id].egg_only:
			direct_stock += 1
	_check(hud.monster_buttons.size() == direct_stock, "the Monsters tab lists direct stock")
	_check(hud.monster_rows.size() == direct_stock, "the Monsters tab has one row per direct monster")
	for def_id in defs:
		if defs[def_id].egg_only:
			continue
		_check(hud.monster_buttons.has(def_id), "the build UI has a %s Buy Monster button" % def_id)
		_check(hud.monster_rows.has(def_id), "the build UI has a %s row" % def_id)
	_check(hud.monster_rows["slime"].is_visible_in_tree(), "the monster rows are visible in build")
	_check(
		hud.monster_buttons["slime"].is_visible_in_tree(),
		"the Buy Monster buttons are visible in build"
	)
	_check(
		not hud.monster_buttons.has("dragon_whelp")
			and not hud.monster_rows.has("dragon_whelp"),
		"the egg-only dragon whelp leaves the Monsters tab"
	)
	_check(
		hud.monster_egg_buttons.has("dragon_whelp")
			and hud.monster_egg_buttons["dragon_whelp"] != null,
		"the egg-only dragon whelp keeps a Buy Egg card on the EGGS tab"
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
	hud.monster_buttons["zombie"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 2, "a second click places a zombie")
	_check(state.run.gold < gold_after_first, "the second placement spends gold")
	var gold_after_second: int = state.run.gold

	controller.hovered_room = 6
	controller._select_monster("slime")
	controller._handle_click()
	_check(state.graph.get_room(6).monsters.size() == 1, "a lone slime is placed in room 6")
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
	_check(state.raid.ultimate.ready_room() == 1, "the room's zombie is charged")
	var ult_target: HeroState = state.raid.ultimate_target_for_room(1)
	var lowest_target_id: int = 1 << 30
	var lowest_target_hp: int = 1 << 30
	for candidate in state.raid.heroes:
		if (
			candidate == null or candidate.room_id != 1 or not candidate.is_active()
		):
			continue
		if (
			candidate.hp < lowest_target_hp
			or (candidate.hp == lowest_target_hp and candidate.id < lowest_target_id)
		):
			lowest_target_hp = candidate.hp
			lowest_target_id = candidate.id
	_check(
		ult_target != null and ult_target.id == lowest_target_id,
		"the ULT target marks the lowest-HP living hero in the charged room"
	)
	_check(
		state.raid.ultimate_target_for_room(0) == null,
		"the entrance exposes no ULT target"
	)

	controller.hovered_room = 1
	controller._handle_click()
	_check(state.raid.ultimate.active_room() == 1, "a click opens the ultimate")
	_check(state.raid.ultimate.is_circling(), "the ultimate starts with a circle")
	_check(state.run.ult_assist_used, "the first ULT spends the run's practice rep")
	_check(state.raid.ultimate.is_assist_room(1), "the opening ULT is the practice rep")
	_check(
		status_label.text.contains("PRACTICE ULT"),
		"the status strip labels the practice rep"
	)
	# The ring/bar hang over the monster that owns the ultimate, not the middle of
	# the screen: the x is the carrier token's x, which is the same anchor the
	# circle/verdict stamps use.
	var carrier: MonsterState = state.raid.ultimate.room_info(1)["monster"]
	var carrier_x: float = unit_view.defender_position(carrier.instance_id, "monster").x
	_check(
		is_equal_approx(raid_view.ult_center_local(1).x, carrier_x),
		"the ULT ring follows the charging monster's x"
	)
	# A lead-in tap is ignored so the ring can be read before it fills.
	controller._handle_click()
	_check(state.raid.ultimate.is_circling(), "the lead-in tap leaves the ring running")
	var circle_length: int = state.raid.ultimate.circle_ticks(1)
	# The base roll spans 20-30 ticks and the practice rep scales it by 1.5, so
	# the shortest assisted circle (30) still reaches the longest normal one.
	var assist_min: int = ceili(
		float(RhythmUltimateScript.CIRCLE_MIN_TICKS)
		* RhythmUltimateScript.ASSIST_CIRCLE_SCALE
	)
	_check(
		circle_length >= assist_min,
		"the practice circle fills at least as slowly as a normal circle"
	)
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
	# The controller snapshots the charging zombie's style/ATK for particles.
	var ult_band: String = str(state.raid.last_ultimate.get("band", ""))
	var ult_particles: Array = []
	var vfx_layer: Node = scene.get_node_or_null("VfxLayer")
	if vfx_layer != null:
		for child in vfx_layer.get_children():
			if child.has_meta("ultimate_particle"):
				ult_particles.append(child)
	_check(
		ult_particles.size() == UltimateFx.particle_count("cleave", ult_band, 5),
		"controller feeds the charged zombie's style and ATK to ULT particles"
	)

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
		state.last_split_rooms.size() == 1 and state.last_split_rooms[0] == 6,
		"the untouched side-room slime splits"
	)
	_check(state.graph.get_room(6).monsters.size() == 2, "the split adds a second slime")
	for monster in state.graph.get_room(6).monsters:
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
