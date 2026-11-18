extends SceneTree

## Headless merged-store check: RESULTS holds for 1 s, fades for 2 s, then the
## store sidebar opens on the same dungeon board (no scene switch). The sidebar
## carries the Monsters/Traps/Items/Eggs/Souls tabs, spending works by placing on the
## map in STORE, and BACK TO DUNGEON returns to BUILD at the advanced level.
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
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	state.new_run()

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
	var help_label: Label = hud.help_label
	var status_label: Label = hud.status_label
	var sidebar: Control = hud.get_node_or_null("Sidebar")
	_check(sidebar != null, "the merged store sidebar exists")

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
	_check(state.run.gold == 106, "two peasants loot 14g before the store")
	_check("Raid over" in status_label.text, "the results line is visible")
	_check("CONTINUE" not in hud.action_button.text, "the results HUD has no continue label")
	_check(not hud.action_button.is_visible_in_tree(), "the results HUD hides the action button")
	_check(help_label.text.strip_edges().is_empty(), "the results help stays quiet")

	var fade: ColorRect = controller.get("fade_rect")
	_check(fade != null, "the dungeon has a fade overlay")
	controller._advance_results_exit(1.0)
	_check(state.phase == state.Phase.RESULTS, "the results screen holds for one second")
	_check(fade != null and is_zero_approx(fade.color.a), "the hold is still fully visible")
	controller._advance_results_exit(2.0)
	_check(state.phase == state.Phase.STORE, "the fade opens the store phase")
	_check(current_scene == dungeon, "the store opens without a scene switch")
	_check(fade != null and is_equal_approx(fade.color.a, 1.0), "the store opens behind black")
	_check(state.run.level == 2, "the store follows the advanced run level")
	_check(state.raid == null, "the finished raid is cleared for the store")

	controller._advance_results_exit(0.2)
	_check(fade != null and is_equal_approx(fade.color.a, 0.5), "the store fades back in")
	controller._advance_results_exit(0.2)
	_check(fade != null and is_zero_approx(fade.color.a), "the map is fully visible in the store")
	_check(not controller.get("_results_exiting"), "the transition ends in the store")

	_check(sidebar != null and sidebar.is_visible_in_tree(), "the store sidebar is visible")
	var tab_buttons: Dictionary = hud.tab_buttons
	var monster_list: VBoxContainer = hud.monster_buttons["slime"].get_parent()
	var trap_list: VBoxContainer = hud.trap_list
	var items_list: VBoxContainer = hud.items_list
	var egg_list: VBoxContainer = hud.egg_list
	var soul_list: VBoxContainer = hud.soul_list
	var store_level: Label = hud.store_level_label
	_check(tab_buttons.size() == 5, "the store sidebar has five tabs")
	var monsters_tab: Button = tab_buttons.get("monsters")
	var traps_tab: Button = tab_buttons.get("traps")
	var items_tab: Button = tab_buttons.get("items")
	var eggs_tab: Button = tab_buttons.get("eggs")
	var souls_tab: Button = tab_buttons.get("souls")
	_check(monsters_tab != null and monsters_tab.text == "MONSTERS", "the monsters tab is labelled")
	_check(traps_tab != null and traps_tab.text == "TRAPS", "the traps tab is labelled")
	_check(items_tab != null and items_tab.text == "ITEMS", "the items tab is labelled")
	_check(eggs_tab != null and eggs_tab.text == "EGGS", "the eggs tab is labelled")
	_check(souls_tab != null and souls_tab.text == "SOULS", "the souls tab is labelled")
	_check(hud.gold_label.text == "106g", "the sidebar header shows the live Hoard")
	_check(store_level != null and "LEVEL 2" in store_level.text, "the sidebar names the next raid level")
	_check(hud.action_button.text == "BACK TO DUNGEON", "the store action returns to the dungeon")
	_check(monster_list != null and monster_list.get_child_count() == 12, "the roster lists all 12 monsters")
	_check(trap_list != null and hud.trap_buttons.size() == 6, "the traps tab lists the full trap stock")
	_check(trap_list != null and hud.lock_button != null and hud.lock_button.get_parent() == trap_list, "the traps tab carries the lock card")
	_check(items_list != null and items_list.get_child_count() == 4, "the items tab lists the full item stock")
	_check(egg_list != null and hud.egg_offer_card != null, "the eggs tab carries the level offer")
	_check(monster_list != null and monster_list.is_visible_in_tree(), "monsters are the default tab")
	_check(trap_list != null and not trap_list.is_visible_in_tree(), "the traps list starts hidden")
	_check(items_list != null and not items_list.is_visible_in_tree(), "the items list starts hidden")
	_check(egg_list != null and not egg_list.is_visible_in_tree(), "the eggs list starts hidden")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the souls list starts hidden")

	if traps_tab != null:
		traps_tab.pressed.emit()
		_check(trap_list != null and trap_list.is_visible_in_tree(), "the traps tab shows traps")
		_check(monster_list != null and not monster_list.is_visible_in_tree(), "the monsters list hides")
		var spike_card: Button = hud.trap_buttons.get("spike_pit", null)
		_check(spike_card != null, "the traps tab lists the spike pit")
		if spike_card != null:
			var spike_price: Label = spike_card.get_node_or_null("Price")
			_check(spike_price != null and spike_price.text == "20g", "the spike pit card shows 20g")
	if items_tab != null:
		items_tab.pressed.emit()
		_check(items_list != null and items_list.is_visible_in_tree(), "the items tab shows the item stock")
		_check(trap_list != null and not trap_list.is_visible_in_tree(), "the traps list hides again")
	if eggs_tab != null:
		eggs_tab.pressed.emit()
		_check(egg_list != null and egg_list.is_visible_in_tree(), "the eggs tab shows the offer")
		_check(items_list != null and not items_list.is_visible_in_tree(), "the items list hides again")
	if souls_tab != null:
		souls_tab.pressed.emit()
		_check(soul_list != null and soul_list.is_visible_in_tree(), "the souls tab shows the vault")
		_check(egg_list != null and not egg_list.is_visible_in_tree(), "the eggs list hides again")
		_check(hud.seed_card_label != null, "the souls tab carries the seed card")
	if monsters_tab != null:
		monsters_tab.pressed.emit()
		_check(monster_list != null and monster_list.is_visible_in_tree(), "the monsters tab returns")

	# The merged store spends on the board: pick a card, click an open room.
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	hud.monster_buttons["slime"].pressed.emit()
	controller._handle_click()
	_check(state.graph.get_room(1).monsters.size() == 1, "a store click places a slime")
	_check(state.run.gold == 91, "the store placement charges 15g")
	_check("Slime placed" in status_label.text, "the store confirms the placement")

	hud.action_button.pressed.emit()
	_check(state.phase == state.Phase.BUILD, "BACK TO DUNGEON returns to build")
	_check(hud.action_button.text == "START RAID", "the action button becomes the raid starter")
	_check(not store_level.is_visible_in_tree(), "the store level line hides in build")
	_check(help_label.text.strip_edges().is_empty(), "the build help returns")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the sidebar stays in build")
	_check(state.run.level == 2, "the build phase keeps the advanced level")

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the next raid starts after the store")
	_check(state.raid != null and state.raid.heroes.size() == 3, "level 2 fields three peasants")

	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Store scene checks passed (in-place sidebar store, tabs, store spending, back to build).")
		quit(0)
	else:
		push_error("Store scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
