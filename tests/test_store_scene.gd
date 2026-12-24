extends SceneTree

## Headless no-store check: RESULTS holds for a click, fades, then the same board
## and sidebar return directly to BUILD (no STORE phase, no scene switch). The
## sidebar has three stock tabs plus an UNLOCKS drawer; Buy Monster and Buy Egg
## cards both live on the Monsters tab. The action button starts
## the raid immediately.
## Run: godot --headless --path . --script res://tests/test_store_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
	var state = root.get_node_or_null("GameState")
	var data = root.get_node_or_null("DataDB")
	_check(state != null, "GameState autoload exists")
	_check(data != null, "DataDB autoload exists")
	if state == null or data == null:
		_finish()
		return
	var bus = root.get_node_or_null("EventBus")
	var theft_events: Array = []
	var bounty_events: Array = []
	if bus != null:
		bus.theft_taken.connect(
			func(amount: int, room_id: int, hero_id: int) -> void:
				theft_events.append([amount, room_id, hero_id])
		)
		bus.bounty_paid.connect(
			func(amount: int, room_id: int, hero_id: int) -> void:
				bounty_events.append([amount, room_id, hero_id])
		)
	state.new_run(17)
	var phases: Dictionary = state.Phase
	_check(phases.size() == 5 and not phases.has("STORE"), "the phase table has no STORE phase")
	_check(state.has_method("finish_results"), "results finish directly into build")
	_check(
		not state.has_method("enter_store") and not state.has_method("leave_store"),
		"the store phase hooks are gone"
	)
	_check(state.phase == state.Phase.BUILD, "the run starts in build")

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await process_frame

	var controller: Node = dungeon
	controller.set_process(false)
	var hud = dungeon.get_node_or_null("UI/HUD")
	_check(hud != null, "the dungeon HUD exists")
	if hud == null:
		_finish()
		return
	var sidebar: Control = hud.get_node_or_null("Sidebar")
	_check(sidebar != null, "the merged store sidebar exists")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the sidebar lives on the build board")
	_check(hud.action_button != null, "the build action button exists")

	# No silent Slime pick: an explicit stock click arms placement.
	_check(
		hud.get("_selected_kind") == hud.SELECT_NONE and hud.get("_selected_monster_id") == "",
		"no stock card is selected on init"
	)
	_check(
		controller.selected_kind == hud.SELECT_NONE
		and controller.selected_monster_id.is_empty()
		and controller.selected_trap_id.is_empty()
		and controller.selected_egg_id.is_empty()
		and controller.selected_reserve_id == -1,
		"the controller has no silent stock selection on init"
	)
	_check(dungeon.get_node("BuildOverlay").ghost_kind == hud.SELECT_NONE, "the build ghost stays empty")
	var gold_before_place: int = state.run.gold
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(state.run.gold == gold_before_place and state.graph.get_room(1).monsters.is_empty(), "the no-selection room click buys nothing")

	var slime_buy_initial: Button = hud.monster_buttons["slime"]
	slime_buy_initial.pressed.emit()
	_check(
		hud.get("_selected_kind") == hud.SELECT_MONSTER and hud.get("_selected_monster_id") == "slime",
		"clicking Buy Monster is what selects slime"
	)

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the level-1 raid")
	_check(state.raid != null, "the raid sim exists")
	if state.raid == null:
		_finish()
		return
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 4000:
		state.raid.step()
		guard += 1
	_check(state.phase == state.Phase.RESULTS, "the level-1 raid ends in results")

	var stolen: int = 0
	for event in theft_events:
		stolen += int(event[0])
	_check(not theft_events.is_empty(), "looting heroes emit theft coin events")
	_check(stolen > 0, "theft pays into the Hoard")
	_check(state.run.gold == gold_before_place - stolen, "the Hoard loses exactly the stolen coins")
	_check(bounty_events.is_empty(), "no bounty coins are paid without defenders")
	_check(not hud.action_button.is_visible_in_tree(), "the results HUD hides the action button")

	var fade: ColorRect = controller.get("fade_rect")
	_check(fade != null, "the dungeon has a fade overlay")
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.RESULTS, "the results screen waits for a click")
	_check(
		hud.results_prompt_label != null and hud.results_prompt_label.visible,
		"the results panel shows the click prompt"
	)
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD, "the fade returns directly to BUILD")
	_check(current_scene == dungeon, "the board never switches scenes")
	_check(state.run.level == 2, "the fade advances the run level")
	_check(state.raid == null, "the finished raid is cleared")
	_check(controller.get("_results_exiting") == false, "the transition is done")
	_check(sidebar.is_visible_in_tree(), "the sidebar returns with the board")
	_check(hud.action_button.is_visible_in_tree(), "the returned action button is available")
	_check(
		hud.store_level_label != null and hud.store_level_label.is_visible_in_tree(),
		"the sidebar names the next raid level"
	)
	_check(
		controller.selected_kind == hud.SELECT_NONE
		and hud.get("_selected_kind") == hud.SELECT_NONE,
		"the results fade clears both controller and HUD stock selection"
	)

	var tab_buttons: Dictionary = hud.tab_buttons
	var monster_list: VBoxContainer = hud.monster_rows["slime"].get_parent()
	var trap_list: VBoxContainer = hud.trap_list
	var items_list: VBoxContainer = hud.items_list
	var egg_list: VBoxContainer = hud.egg_list
	var soul_list: VBoxContainer = hud.soul_list
	var unlock_button: Button = hud.unlock_layer_button
	_check(tab_buttons.size() == 3, "the sidebar has exactly three stock tabs")
	_check(tab_buttons.has(hud.TAB_MONSTERS), "the monsters tab id is registered")
	_check(tab_buttons.has(hud.TAB_TRAPS), "the traps tab id is registered")
	_check(tab_buttons.has(hud.TAB_ITEMS), "the items tab id is registered")
	_check(not tab_buttons.has("souls"), "there is no Souls tab")
	_check(not tab_buttons.has("eggs"), "there is no separate EGGS tab")
	_check(not hud.get_script().get_script_constant_map().has("TAB_SOULS"), "the old Souls tab constant is gone")
	_check(not hud.get_script().get_script_constant_map().has("TAB_EGGS"), "the old EGGS tab constant is gone")
	_check(unlock_button != null, "the UNLOCKS layer is a separate button")
	_check(
		TestHelpers.has_property(hud, "egg_list") and not TestHelpers.has_property(hud, "egg_offer_card"),
		"the egg section exists without a deterministic offer card"
	)
	_check(not hud.is_soul_layer_open(), "the UNLOCKS layer starts closed")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the layer list is hidden")
	var visible_tabs: int = 0
	for tab_id in tab_buttons:
		if (tab_buttons[tab_id] as Button).is_visible_in_tree():
			visible_tabs += 1
	_check(visible_tabs == 3, "all three stock tabs are visible by default")

	# Buy Monster and Buy Egg cards share the Monsters tab.
	var monster_rows: Dictionary = hud.monster_rows
	var buy_buttons: Dictionary = hud.monster_buttons
	var egg_buttons: Dictionary = hud.monster_egg_buttons
	_check(
		not monster_rows.is_empty() and monster_rows.size() == buy_buttons.size(),
		"every direct-stock monster row has a Buy Monster button"
	)
	_check(
		not egg_buttons.is_empty() and egg_buttons.size() == data.get_egg_defs().size(),
		"every egg row has a Buy Egg card in the Monsters tab"
	)
	_check(monster_list != null and monster_list.is_visible_in_tree(), "monsters are the default tab")
	_check(
		egg_list != null and egg_list.get_parent() == monster_list and egg_list.is_visible_in_tree(),
		"the egg section sits inside the Monsters tab"
	)
	_check(hud.egg_status_label != null and hud.reserve_list != null, "the reserve widgets exist")
	var reserve_section: VBoxContainer = hud.reserve_section
	_check(
		reserve_section != null and reserve_section.get_parent() == monster_list
		and hud.reserve_list.get_parent() == reserve_section,
		"the reserve section sits at the top of the Monsters tab"
	)
	_check(
		reserve_section != null and reserve_section.get_index() < egg_list.get_index(),
		"the reserve section is above direct stock and the egg section"
	)
	var reserve_header: Label = reserve_section.get_node_or_null("ReserveHeader") if reserve_section != null else null
	_check(reserve_header != null and not reserve_header.is_visible_in_tree(), "an empty reserve hides the hatched section")
	_check(reserve_section != null and not reserve_section.visible, "an empty reserve hides the whole reserve section")
	_check(not buy_buttons.has("dragon_whelp"), "Dragon Whelp has no direct Buy Monster")
	var whelp_egg: Button = egg_buttons["dragon_whelp"]
	_check(
		whelp_egg != null and not whelp_egg.disabled,
		"the red dragon egg is available from the opening level"
	)

	# Eggs have no level gate; Souls locks direct stock only.
	var gold_after_raid: int = state.run.gold
	var deep_monster_id: String = "zombie"
	state.run.level = 1
	controller._refresh()
	_check(not egg_buttons["bat"].disabled, "cheap eggs are buyable at the opening level")
	_check(not egg_buttons[deep_monster_id].disabled, "deep eggs are available at the opening level")
	_check(not buy_buttons["seer"].disabled, "the gated Seer row is clickable for its unlock")
	_check(not egg_buttons["zombie"].disabled, "Souls do not gate Buy Egg")
	state.run.level = 2
	controller._refresh()
	_check(state.run.gold == gold_after_raid, "the gate checks spend no gold")

	var monsters_tab: Button = tab_buttons.get(hud.TAB_MONSTERS)
	var traps_tab: Button = tab_buttons.get(hud.TAB_TRAPS)
	var items_tab: Button = tab_buttons.get(hud.TAB_ITEMS)
	if traps_tab != null:
		traps_tab.pressed.emit()
		_check(trap_list.is_visible_in_tree(), "the traps tab shows traps")
		_check(not monster_list.is_visible_in_tree(), "the monsters list hides")
		_check(not egg_list.is_visible_in_tree(), "the egg section hides with the Monsters tab")
		_check(hud.lock_button != null and hud.lock_button.get_parent() == trap_list, "the lock card is here")
	if items_tab != null:
		items_tab.pressed.emit()
		_check(items_list.is_visible_in_tree(), "the items tab shows the stock")
		_check(not trap_list.is_visible_in_tree(), "traps hide again")
	if unlock_button != null:
		unlock_button.pressed.emit()
		_check(hud.is_soul_layer_open(), "the UNLOCKS button opens the layer")
		_check(soul_list.is_visible_in_tree(), "the layer shows the vault")
		_check(not items_list.is_visible_in_tree(), "items hide again")
		_check(hud.seed_card_label != null, "the layer carries the seed card")
	if monsters_tab != null:
		monsters_tab.pressed.emit()
		_check(not hud.is_soul_layer_open(), "picking a stock tab closes the layer")
		_check(monster_list.is_visible_in_tree(), "the monsters tab returns")
		_check(egg_list.is_visible_in_tree(), "the egg section returns with the Monsters tab")
		_check(hud.egg_description_label != null, "the egg section carries its description")

	# The sidebar still spends on the board, now in plain BUILD.
	var gold_before_final_place: int = state.run.gold
	var slime_price: int = root.get_node("DataDB").get_monster_def("slime").cost
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	buy_buttons["slime"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 1, "a build click places a slime")
	_check(state.run.gold == gold_before_final_place - slime_price, "placement charges the roster price")

	hud.action_button.pressed.emit()
	_check(state.phase == state.Phase.RAID, "START NEXT WAVE starts the raid at once")
	_check(state.raid != null and state.raid.heroes.size() == 3, "level 2 fields three heroes")
	_check(not sidebar.is_visible_in_tree(), "the sidebar hides during a raid")

	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Store scene checks passed (no STORE phase, three stock tabs plus UNLOCKS drawer, Buy Monster + egg section, direct BUILD raid).")
		quit(0)
	else:
		push_error("Store scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
