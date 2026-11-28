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
	_check(defs.size() == 14, "the roster has 14 monsters")
	var roles: Dictionary = {}
	for def_id in defs:
		var def: MonsterDef = defs[def_id]
		roles[def.role] = true
	_check(roles.has("tank"), "roster covers tank")
	_check(roles.has("glass_cannon"), "roster covers glass cannon")
	_check(roles.has("healer"), "roster covers healer")
	_check(data.get_monster_def("slime").cost == 26, "slime costs 26g")
	_check(data.get_monster_def("skeleton").cost == 93, "skeleton costs 93g")
	_check(data.get_monster_def("dragon_whelp").egg_only, "dragon whelp is egg-only")
	_check(data.get_monster_def("slime").regen == 1.0, "slime regenerates 1 HP/s")
	_check(data.get_monster_def("zombie").regen == 3.5, "zombie regenerates 3.5 HP/s")
	_check(data.get_monster_def("bat").regen == 1.0, "bat regenerates 1 HP/s")
	_check(data.get_monster_def("mimic").draws_heroes, "the mimic carries an innate lure")
	var innate_lures: int = 0
	for def_id in defs:
		if data.get_monster_def(str(def_id)).draws_heroes:
			innate_lures += 1
	_check(innate_lures == 1, "only the mimic lures by default")
	var weak_ult_ids: Array[String] = ["slime", "bat", "goblin"]
	for def_id in defs:
		var weak: bool = weak_ult_ids.has(str(def_id))
		_check(
			data.get_monster_def(str(def_id)).single_ult == weak,
			"%s carries the expected single/double ult flag" % def_id
		)
		_check(
			("Weak ult." in data.get_monster_def(str(def_id)).desc) == weak,
			"%s description advertises a weak ult only when it has one" % def_id
		)

	_check(state.phase == state.Phase.BUILD, "the scene starts in build")
	_check(state.run.gold == 95, "the run starts with 95g")
	# The scene checks below exercise a multi-placement budget; top up after the
	# start-gold assertion so the content assertions keep their original shape.
	state.run.gold = 300
	_check(hud.tab_buttons.size() == 3, "the sidebar has three stock tabs")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_SOULS"),
		"there is no Souls tab"
	)
	_check(not hud.tab_buttons.has("eggs"), "there is no EGGS tab")
	_check(hud.monster_buttons.size() == 14, "the sidebar lists the full roster")
	_check(hud.monster_rows.size() == 14, "the sidebar has one row per monster")
	for def_id in defs:
		_check(hud.monster_buttons.has(def_id), "the build UI has a %s Buy Monster button" % def_id)
		_check(hud.monster_rows.has(def_id), "the build UI has a %s row" % def_id)
	_check(hud.monster_rows["slime"].is_visible_in_tree(), "the monster rows are visible in build")
	_check(
		hud.monster_buttons["slime"].is_visible_in_tree(),
		"the Buy Monster buttons are visible in build"
	)
	var sorted_by_cost: bool = true
	var last_cost: int = -1
	for def_id in hud.monster_buttons:
		var card_def: MonsterDef = data.get_monster_def(str(def_id))
		if card_def == null or card_def.cost < last_cost:
			sorted_by_cost = false
			break
		last_cost = card_def.cost
	_check(sorted_by_cost, "the sidebar is sorted cheapest-first")
	var slime_price: Label = hud.monster_buttons["slime"].get_node("Price")
	var skeleton_price: Label = hud.monster_buttons["skeleton"].get_node("Price")
	var golem_price: Label = hud.monster_buttons["golem"].get_node("Price")
	_check(slime_price.text == "26g", "the slime card shows its price")
	_check(skeleton_price.text == "93g", "the skeleton card shows its price")
	_check(golem_price.text == "490g", "the golem card shows its price")
	var whelp_card: Button = hud.monster_buttons["dragon_whelp"]
	var whelp_price: Label = whelp_card.get_node("Price")
	_check(whelp_card.disabled, "the egg-only row's Buy Monster button is disabled")
	_check(whelp_price.text == "EGG ONLY", "the egg-only card explains its state")
	_check(
		hud.monster_egg_buttons.has("dragon_whelp")
			and hud.monster_egg_buttons["dragon_whelp"] != null,
		"the egg-only row keeps a Buy Egg button"
	)
	_check(
		hud.monster_egg_buttons["dragon_whelp"].text.begins_with("BUY EGG"),
		"the egg-only row sells the whelp through Buy Egg"
	)
	controller._select_monster("slime")
	controller._select_monster("dragon_whelp")
	_check("egg-only" in status_label.text, "the HUD refuses direct egg-only selection")
	_check(controller.selected_monster_id == "slime", "the egg-only refusal keeps the prior pick")
	_check(help_label.text.strip_edges().is_empty(), "the help bar stays quiet in build")
	_check(hud.action_button.text == "START NEXT WAVE", "the action button starts the next wave")

	controller.hovered_room = 1
	hud.monster_buttons["slime"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 1, "a click places a slime")
	_check(state.run.gold == 274, "the slime charges 26g")
	_check("Slime placed" in status_label.text, "the HUD confirms the placement")
	hud.monster_buttons["skeleton"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 2, "a second click places a skeleton")
	_check(state.run.gold == 181, "the skeleton charges 93g")
	_check("Skeleton" in state.graph.get_room(1).content_label(), "the room reports its guards")

	controller.hovered_room = 2
	controller._select_monster("slime")
	controller._handle_click()
	_check(state.graph.get_room(2).monsters.size() == 1, "a lone slime is placed in room 3")
	_check(state.run.gold == 155, "the side slime charges 26g")

	controller.hovered_room = 0
	controller._select_monster("slime")
	controller._handle_click()
	_check(state.graph.get_room(0).monsters.is_empty(), "the entrance cannot hold a monster")
	_check("cannot hold" in status_label.text, "the HUD explains fixed rooms")
	_check(state.run.gold == 155, "the fixed-room refusal costs nothing")

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the raid")
	_check(state.raid != null and state.raid.heroes.size() == 2, "the L1 wave has two peasants")
	_check(gold_label.text == "155g", "the raid keeps the spent hoard")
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
	_check("ULT ready" in status_label.text, "the HUD flashes the ready button")

	controller.hovered_room = 1
	controller._handle_click()
	_check(state.raid.ultimate.active_room() == 1, "a click opens the ultimate circle")
	_check(state.raid.ultimate.is_circling(), "the circle is tappable before the bar")
	# Timing: the activation click also hides the centre-screen hint, and any
	# queued hint waits out the ring so it cannot cover the circle text.
	_check(bool(hud.get("_tutorials_paused")), "ULT activation pauses tutorial banners")
	_check(not hud.tutorial_panel.visible, "no hint banner sits over the circle")
	controller._handle_click()
	_check("Watch the circle" in status_label.text, "a lead-in tap explains the look window")
	_check(state.raid.ultimate.is_circling(), "the lead-in tap leaves the ring running")
	raid_view.queue_redraw()
	await process_frame  # draw the circle ring once while the sim is paused
	var circle_length: int = state.raid.ultimate.circle_ticks(1)
	var lead: int = RhythmUltimateScript.CIRCLE_LEAD_TICKS
	var hint_tick: int = (
		lead + ceili(float(circle_length) * RhythmUltimateScript.CIRCLE_HINT_PROGRESS)
	)
	for _index in hint_tick:
		state.raid.step()
	_check(
		state.raid.ultimate.is_circle_hint_visible(state.raid.tick),
		"the tap cue appears halfway through"
	)
	var peak_tick: int = lead + ceili(0.95 * float(circle_length))
	for _index in peak_tick - hint_tick:
		state.raid.step()
	controller._handle_click()
	_check(state.raid.ultimate.is_previewing(), "the circle tap opens the preview")
	_check(
		str(state.raid.last_circle.get("circle_band", "")) == RhythmUltimateScript.CIRCLE_PEAK,
		"a peak tap is recorded"
	)
	_check("PERFECT! x2.5" in status_label.text, "the HUD reports the circle multiplier")
	raid_view.queue_redraw()
	await process_frame  # draw the parked preview once while the sim is paused
	for _index in RhythmUltimateScript.PREVIEW_TICKS - 1:
		state.raid.step()
	controller._handle_click()
	_check(state.raid.ultimate.perfects == 0, "a click during the preview does not resolve")
	_check("Wait" in status_label.text, "the HUD explains the preview")
	_check(state.raid.input_log.size() == 2, "the activation and circle tap are logged")
	state.raid.step()
	for _index in RhythmUltimateScript.METER_CENTER_TICKS:
		state.raid.step()
	controller._handle_click()
	_check(state.raid.ultimate.perfects == 1, "a click at the centre lands the perfect band")
	_check(not bool(hud.get("_tutorials_paused")), "the resolution releases waiting hints")
	_check("PERFECT! 13.13x" in status_label.text, "the HUD reports the perfect")
	_check("13.13x" in status_label.text, "the HUD reports the total ULT multiplier")
	_check(
		int(state.raid.last_ultimate.get("damage", 0)) == 79,
		"peak circle x perfect bar deals 79"
	)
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
	var vfx = scene.get_node_or_null("VfxLayer")
	_check(vfx != null and vfx.get_child_count() > 0, "damage labels are spawned during the raid")
	# Hit flash/squash: damage signals populate short-lived visual state.
	unit_view._on_unit_damaged(999001, 1, 5, "hero")
	_check(unit_view.get("_monster_hits").has(999001), "a monster hit records flash state")
	raid_view._on_hero_damaged(999002, 1, 5, "monster")
	_check(raid_view.get("_hero_hits").has(999002), "a hero hit records flash state")
	_check(state.run.gold == 175, "two 10g bounties refill the hoard")
	_check(int(state.last_raid_summary.get("downed", 0)) == 2, "both peasants are downed")
	_check(int(state.last_raid_summary.get("bounty", 0)) == 20, "the summary reports the bounty")
	_check(int(state.last_raid_summary.get("theft", -1)) == 0, "no theft reaches the hoard")
	_check("Raid over" in status_label.text, "the results line appears")
	_check("downed" in status_label.text, "the results line reports the kill")
	_check("+20g" in status_label.text, "the results line reports the bounty")
	_check("Space" not in help_label.text, "results offer no continue prompt")
	_check(help_label.text.strip_edges().is_empty(), "the results help stays quiet")
	_check(not hud.action_button.is_visible_in_tree(), "results hide the action button")
	_check(hud.action_button.text != "CONTINUE", "the continue label is gone")

	# Every monster returns at full HP between raids; no wound carries over.
	var guards: Array = state.graph.get_room(1).monsters
	var living_guard: MonsterState = guards[0]
	living_guard.state = MonsterState.State.ALIVE
	living_guard.hp = maxi(1, living_guard.max_hp - 5)
	var downed_guard: MonsterState = guards[1]
	downed_guard.take_damage(downed_guard.max_hp)
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(3.0)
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
	_check(help_label.text.strip_edges().is_empty(), "the build help returns")

	controller.hovered_room = 5
	hud.monster_buttons["goblin"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(5).monsters.size() == 1, "a late-roster card places a goblin")
	var goblin: MonsterState = state.graph.get_room(5).monsters[0]
	_check(goblin.def_id == "goblin", "the placed mid-roster monster is a goblin")
	_check(state.run.gold == 165, "the goblin charges 10g")
	_check("Goblin placed" in status_label.text, "the HUD confirms the late-roster placement")

	controller._select_monster("bat")
	controller._handle_click()
	_check(state.graph.get_room(5).monsters.size() == 2, "a bat joins the goblin in room 5")
	var bat: MonsterState = state.graph.get_room(5).monsters[1]
	_check(bat.roams_between_rooms, "the placed bat carries the roaming trait")
	_check(bat.position_px == state.graph.room_center_px(5), "the bat token starts at the room centre")
	_check(state.run.gold == 130, "the bat charges 35g")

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
	_check("already holds 4 monster slots" in status_label.text, "the HUD explains the cap")
	_check(state.run.gold == 130, "the rejected fifth placement costs nothing")

	scene.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M2 scene checks passed (roster, regen values, placement, combat, ultimate, slime split, restore, bat placement).")
		quit(0)
	else:
		push_error("M2 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
