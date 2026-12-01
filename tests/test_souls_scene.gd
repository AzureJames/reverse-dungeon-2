extends SceneTree

## Headless check for the Souls-gated layer. There is no Souls tab: gated stock
## stays in its normal Monsters/Traps tab, and its first click spends Souls on a
## permanent session unlock while its second click arms the ordinary gold buy.
## The separate UNLOCKS drawer holds the seed/outcome card and unlock readout.
## Run: godot --headless --path . --script res://tests/test_souls_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
	var data = root.get_node_or_null("DataDB")
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	_check(data != null, "DataDB autoload exists")
	if state == null or data == null:
		_finish()
		return
	state.soul_vault = SoulVault.new(data.get_soul_unlocks())
	state.new_run(4242)
	var total_unlock_cost: int = 0
	for unlock_id in data.get_soul_unlocks():
		total_unlock_cost += data.get_soul_unlock(unlock_id).cost
	state.run.souls = total_unlock_cost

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
	var tab_buttons: Dictionary = hud.tab_buttons
	var monster_row: Control = hud.monster_rows["slime"]
	var trap_list: VBoxContainer = hud.trap_list
	var soul_list: VBoxContainer = hud.soul_list
	var unlock_button: Button = hud.unlock_layer_button
	_check(tab_buttons.size() == 4, "the sidebar has exactly four stock tabs")
	_check(tab_buttons.has(hud.TAB_EGGS), "the EGGS tab is registered")
	_check(not tab_buttons.has("souls"), "there is no Souls tab")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_SOULS"),
		"the old Souls tab constant is gone"
	)
	_check(unlock_button != null, "the sidebar has a distinct UNLOCKS layer button")
	_check(monster_row != null and monster_row.is_visible_in_tree(), "monsters are the default tab")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the UNLOCKS layer starts closed")
	_check(not hud.is_soul_layer_open(), "the layer reports closed")
	_check(not hud.soul_buttons.is_empty(), "the layer lists unlock cards")
	var unlock_header: Label = soul_list.get_node_or_null("SoulUnlockHeader")
	_check(unlock_header != null, "the layer keeps its header")

	# The seed/outcome card lives in the UNLOCKS layer instead of a tab.
	unlock_button.pressed.emit()
	_check(hud.is_soul_layer_open(), "the UNLOCKS button opens the layer")
	_check(soul_list.is_visible_in_tree(), "the layer shows the vault")
	_check(not monster_row.is_visible_in_tree(), "the stock list hides while the layer is open")
	_check(hud.seed_card_label != null, "the layer carries the seed card")
	_check(
		hud.seed_card_label != null and str(state.run.run_seed) in hud.seed_card_label.text,
		"the seed card reports the current run's seed"
	)
	_check(hud.last_run_label != null, "the layer carries the last-run outcome card")
	_check(hud.soul_status_label != null, "the layer shows the live balance")
	_check(hud.soul_buttons.has("unlock_wraith"), "the layer lists the vault options")
	var wraith_unlock: Button = hud.soul_buttons["unlock_wraith"]
	_check(not wraith_unlock.disabled, "an unowned unlock card is clickable")

	# Picking a stock tab closes the drawer instead of competing with it.
	hud.select_tab(hud.TAB_TRAPS)
	_check(not hud.is_soul_layer_open(), "choosing a stock tab closes the layer")
	_check(trap_list.is_visible_in_tree(), "the traps tab returns")
	_check(not soul_list.is_visible_in_tree(), "the layer hides again")

	var wraith_card: Button = hud.monster_buttons["wraith"]
	var boulder_card: Button = hud.trap_buttons["boulder"]
	var slime_card: Button = hud.monster_buttons["slime"]
	_check(not wraith_card.disabled, "a Souls-locked monster row is clickable")
	_check(not boulder_card.disabled, "a Souls-locked trap row is clickable")
	_check(not slime_card.disabled, "ungated stock stays buyable")
	var slime_egg_card: Button = hud.monster_egg_buttons["slime"]
	_check(slime_egg_card != null, "the EGGS tab carries Buy Egg cards")
	_check(not slime_egg_card.disabled, "Buy Egg cards are never Souls-locked")

	# First click: the gated row spends Souls, never gold, and never arms stock.
	var gold_before: int = state.run.gold
	var souls_before: int = state.run.souls
	var unlock_cost: int = data.get_soul_unlock("unlock_boulder").cost
	boulder_card.pressed.emit()
	_check(state.soul_vault.is_unlocked("unlock_boulder"), "the row buys the permanent vault option")
	_check(state.run.souls == souls_before - unlock_cost, "the row spends the option's Souls cost")
	_check(state.run.gold == gold_before, "the unlock spends no gold")
	_check(controller.selected_kind == hud.SELECT_NONE, "the unlock click does not arm stock")
	var bought_card: Button = hud.soul_buttons["unlock_boulder"]
	_check(bought_card.disabled, "an owned option cannot be bought twice")
	_check(not boulder_card.disabled, "the unlocked trap joins direct stock")
	_check(not wraith_card.disabled, "other gated stock stays clickable for its own unlock")

	# Second click: the now-owned row arms the normal purchase; the room click
	# spends gold through BuildSystem as usual.
	state.run.earn(data.get_trap_price("boulder"))
	var gold_before_placement: int = state.run.gold
	boulder_card.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_TRAP, "the second click arms direct stock")
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	var room = state.graph.get_room(1)
	_check(room.trap != null and room.trap.def_id == "boulder", "the unlocked trap can be placed")
	_check(
		state.run.gold == gold_before_placement - data.get_trap_price("boulder"),
		"the placement still charges gold"
	)

	state.end_reason = "win"
	state.last_souls_award = 7
	controller._refresh()
	unlock_button.pressed.emit()
	_check(
		hud.last_run_label.text.contains(str(state.last_souls_award)),
		"the outcome card updates with the last run's result"
	)

	# An unaffordable unlock fails closed without spending Souls.
	state.run.souls = 0
	controller._refresh()
	controller._buy_soul_unlock("unlock_wraith")
	_check(not state.soul_vault.is_unlocked("unlock_wraith"), "an unaffordable unlock stays closed")
	_check(state.run.souls == 0, "an unaffordable unlock spends nothing")

	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Souls layer checks passed (three tabs, UNLOCKS drawer, unlock then gold buy).")
		quit(0)
	else:
		push_error("Souls scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
