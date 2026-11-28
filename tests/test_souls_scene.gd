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
	state.run.souls = 30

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
	var status_label: Label = hud.status_label
	var tab_buttons: Dictionary = hud.tab_buttons
	var monster_row: Control = hud.monster_rows["slime"]
	var trap_list: VBoxContainer = hud.trap_list
	var soul_list: VBoxContainer = hud.soul_list
	var unlock_button: Button = hud.unlock_layer_button
	_check(tab_buttons.size() == 3, "the sidebar has exactly three stock tabs")
	_check(not tab_buttons.has("souls"), "there is no Souls tab")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_SOULS"),
		"the old Souls tab constant is gone"
	)
	_check(
		unlock_button != null and unlock_button.text == "UNLOCKS",
		"the sidebar has a distinct UNLOCKS layer button"
	)
	_check(monster_row != null and monster_row.is_visible_in_tree(), "monsters are the default tab")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the UNLOCKS layer starts closed")
	_check(not hud.is_soul_layer_open(), "the layer reports closed")
	_check(hud.soul_buttons.size() == 4, "the layer lists four unlocks")
	var unlock_header: Label = soul_list.get_node_or_null("SoulUnlockHeader")
	_check(unlock_header != null and unlock_header.text == "UNLOCKS", "the layer keeps its UNLOCKS header")

	# The seed/outcome card lives in the UNLOCKS layer instead of a tab.
	unlock_button.pressed.emit()
	_check(hud.is_soul_layer_open(), "the UNLOCKS button opens the layer")
	_check(soul_list.is_visible_in_tree(), "the layer shows the vault")
	_check(not monster_row.is_visible_in_tree(), "the stock list hides while the layer is open")
	_check(hud.seed_card_label != null, "the layer carries the seed card")
	_check(hud.seed_card_label.text == "SEED · 4242", "the seed card shows the explicit seed")
	_check(
		hud.last_run_label.text == "LAST RUN · — · +0 Souls",
		"the seed card starts with no last-run outcome"
	)
	_check(
		hud.soul_status_label.text == "SOULS · 30 · options only",
		"the layer shows the live balance"
	)
	var wraith_unlock: Button = hud.soul_buttons["unlock_wraith"]
	_check(
		wraith_unlock.get_node("Price").text == "20 SOULS",
		"an unlock card writes its cost as N SOULS"
	)
	_check("permanently unlock" in wraith_unlock.tooltip_text, "the card explains the permanent unlock")
	_check(hud.seed_copy_button != null, "the seed card has a copy button")
	if hud.seed_copy_button != null:
		hud.seed_copy_button.pressed.emit()
		var clipboard: bool = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
		var expected: String = (
			"Seed 4242 copied" if clipboard else "Seed 4242 — clipboard unavailable"
		)
		_check(expected in status_label.text, "the copy button reports the shareable seed honestly")

	# Picking a stock tab closes the drawer instead of competing with it.
	hud.select_tab(hud.TAB_TRAPS)
	_check(not hud.is_soul_layer_open(), "choosing a stock tab closes the layer")
	_check(trap_list.is_visible_in_tree(), "the traps tab returns")
	_check(not soul_list.is_visible_in_tree(), "the layer hides again")

	var wraith_card: Button = hud.monster_buttons["wraith"]
	var boulder_card: Button = hud.trap_buttons["boulder"]
	var slime_card: Button = hud.monster_buttons["slime"]
	var soul_purple: Color = Color(0.72, 0.60, 1.0, 1.0)
	_check(not wraith_card.disabled, "a Souls-locked monster row is clickable")
	_check(
		wraith_card.get_node("Price").text == "20 SOULS",
		"the locked monster row shows its Souls unlock price"
	)
	_check(
		wraith_card.get_node("Price").get_theme_color("font_color").is_equal_approx(soul_purple),
		"the locked monster price is written in purple"
	)
	var wraith_visible_price: Label = hud.monster_price_labels["wraith"]
	_check(
		wraith_visible_price.text == "20 SOULS"
			and wraith_visible_price.get_theme_color("font_color").is_equal_approx(soul_purple),
		"the visible monster price shows the purple Souls cost"
	)
	_check(not boulder_card.disabled, "a Souls-locked trap row is clickable")
	_check(
		boulder_card.get_node("Price").text == "8 SOULS",
		"the locked trap row shows its Souls unlock price"
	)
	_check(
		boulder_card.get_node("Price").get_theme_color("font_color").is_equal_approx(soul_purple),
		"the locked trap price is written in purple"
	)
	_check("click to unlock permanently" in boulder_card.tooltip_text, "the gated row teaches the first click")
	_check(not slime_card.disabled, "ungated stock stays buyable")
	var slime_egg_card: Button = hud.monster_egg_buttons["slime"]
	_check(
		slime_egg_card != null and slime_egg_card.text.begins_with("BUY EGG"),
		"Buy Egg rows are never Souls-locked"
	)
	_check(not slime_egg_card.disabled, "the level-1 Buy Egg row stays buyable")

	# First click: the gated row spends Souls, never gold, and never arms stock.
	var gold_before: int = state.run.gold
	boulder_card.pressed.emit()
	_check(state.soul_vault.is_unlocked("unlock_boulder"), "the row buys the permanent vault option")
	_check(state.run.souls == 22, "the row spends 8 Souls")
	_check(state.run.gold == gold_before, "the unlock spends no gold")
	_check(controller.selected_kind == hud.SELECT_NONE, "the unlock click does not arm stock")
	_check(
		"Boulder permanently unlocked" in status_label.text
			and "buy with gold" in status_label.text,
		"the status points to the second click"
	)
	var bought_card: Button = hud.soul_buttons["unlock_boulder"]
	_check(bought_card.get_node("Price").text == "OWNED", "the layer card becomes OWNED")
	_check(bought_card.disabled, "an owned option cannot be bought twice")
	_check(not boulder_card.disabled, "the unlocked trap joins direct stock")
	_check(
		boulder_card.get_node("Price").text == "89g"
			and not boulder_card.get_node("Price").get_theme_color("font_color").is_equal_approx(soul_purple),
		"the unlocked trap shows its gold price"
	)
	_check(wraith_card.disabled == false, "other gated stock stays clickable for its own unlock")
	_check(wraith_card.get_node("Price").text == "20 SOULS", "other stock stays Souls-priced")

	# Second click: the now-owned row arms the normal purchase; the room click
	# spends gold through BuildSystem as usual.
	boulder_card.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_TRAP, "the second click arms direct stock")
	_check("Boulder — 89g" in status_label.text, "the second click quotes the gold price")
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	var room = state.graph.get_room(1)
	_check(room.trap != null and room.trap.def_id == "boulder", "the unlocked trap can be placed")
	_check(state.run.gold == gold_before - 89, "the placement still charges gold")
	_check("Boulder placed" in status_label.text, "the store confirms the placement")

	state.end_reason = "win"
	state.last_souls_award = 7
	controller._refresh()
	unlock_button.pressed.emit()
	_check(
		hud.last_run_label.text == "LAST RUN · WIN · +7 Souls",
		"the seed card reports the last run's outcome and award"
	)

	# An unaffordable unlock fails closed with the Souls shortfall explained.
	state.run.souls = 0
	controller._refresh()
	controller._buy_soul_unlock("unlock_wraith")
	_check(not state.soul_vault.is_unlocked("unlock_wraith"), "an unaffordable unlock stays closed")
	_check("Need 20 Souls" in status_label.text, "the status explains the Souls shortfall")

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
