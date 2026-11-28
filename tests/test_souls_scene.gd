extends SceneTree

## Headless Souls-tab check: the merged sidebar registers four tabs but hides the
## SOULS tab until the view flag reveals it; the SOULS tab carries the seed/outcome
## card and option list, Souls-locked direct stock opens
## when its option is bought (Buy Egg rows never gate on Souls), and the purchase
## spends no gold.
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
	# Buy Monster is now nested in a per-monster row Panel; the row is the public
	# handle for visibility checks (the scroll itself is private to the HUD).
	var monster_row: Control = hud.monster_rows["slime"]
	var trap_list: VBoxContainer = hud.trap_list
	var soul_list: VBoxContainer = hud.soul_list
	var souls_tab: Button = tab_buttons.get("souls")
	_check(tab_buttons.size() == 4, "the sidebar has four registered tabs")
	_check(souls_tab != null and souls_tab.text == "SOULS", "the souls tab is labelled")
	_check(not hud.is_souls_tab_visible(), "the store Souls tab starts hidden")
	_check(souls_tab != null and not souls_tab.is_visible_in_tree(), "the Souls tab button is hidden")
	_check(monster_row != null, "the monsters tab carries per-monster rows")
	_check(soul_list != null, "the souls list exists")
	_check(monster_row.is_visible_in_tree(), "monsters are the default tab")
	_check(soul_list != null and not soul_list.is_visible_in_tree(), "the souls list starts hidden")
	_check(hud.soul_buttons.size() == 4, "the souls tab lists four unlocks")
	_check(hud.action_button.text == "START NEXT WAVE", "the build action starts the next wave")
	_check(
		hud.store_level_label != null
			and hud.store_level_label.text == "NEXT RAID · LEVEL 1"
			and hud.store_level_label.is_visible_in_tree(),
		"the build sidebar names the next raid"
	)

	_check(hud.seed_card_label != null, "the souls tab carries the seed card")
	_check(hud.seed_card_label.text == "SEED · 4242", "the seed card shows the explicit seed")
	_check(
		hud.last_run_label.text == "LAST RUN · — · +0 Souls",
		"the seed card starts with no last-run outcome"
	)
	_check(
		hud.soul_status_label.text == "SOULS · 30 · options only",
		"the souls line shows the live balance"
	)
	_check(hud.seed_copy_button != null, "the seed card has a copy button")
	if hud.seed_copy_button != null:
		hud.seed_copy_button.pressed.emit()
		var clipboard: bool = DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
		var expected: String = (
			"Seed 4242 copied" if clipboard else "Seed 4242 — clipboard unavailable"
		)
		_check(expected in status_label.text, "the copy button reports the shareable seed honestly")

	hud.set_souls_tab_visible(true)
	_check(souls_tab != null and souls_tab.is_visible_in_tree(), "the view flag reveals the Souls tab")
	if souls_tab != null:
		souls_tab.pressed.emit()
		_check(soul_list.is_visible_in_tree(), "the souls tab opens the vault")
		var wraith_unlock: Button = hud.soul_buttons["unlock_wraith"]
		_check(
			wraith_unlock.get_node("Price").text == "20 SOULS",
			"the vault card writes its cost as N SOULS"
		)
		_check(not monster_row.is_visible_in_tree(), "the monsters list hides")

	var wraith_card: Button = hud.monster_buttons["wraith"]
	var boulder_card: Button = hud.trap_buttons["boulder"]
	var slime_card: Button = hud.monster_buttons["slime"]
	var soul_purple: Color = Color(0.72, 0.60, 1.0, 1.0)
	_check(wraith_card.disabled, "a Souls-locked monster card is disabled")
	_check(
		wraith_card.get_node("Price").text == "20 SOULS",
		"the locked monster card shows its Souls unlock price"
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
	_check(boulder_card.disabled, "a Souls-locked trap card is disabled")
	_check(
		boulder_card.get_node("Price").text == "8 SOULS",
		"the locked trap card shows its Souls unlock price"
	)
	_check(
		boulder_card.get_node("Price").get_theme_color("font_color").is_equal_approx(soul_purple),
		"the locked trap price is written in purple"
	)
	_check(not slime_card.disabled, "ungated stock stays buyable")
	var slime_egg_card: Button = hud.monster_egg_buttons["slime"]
	_check(
		slime_egg_card != null and slime_egg_card.text.begins_with("BUY EGG"),
		"Buy Egg rows are never Souls-locked"
	)
	_check(not slime_egg_card.disabled, "the level-1 Buy Egg row stays buyable")

	var gold_before: int = state.run.gold
	hud.soul_buttons["unlock_boulder"].pressed.emit()
	_check(state.soul_vault.is_unlocked("unlock_boulder"), "the card buys the vault option")
	_check(state.run.souls == 22, "the card spends 8 Souls")
	_check(state.run.gold == gold_before, "the card spends no gold")
	_check("Boulder unlocked" in status_label.text, "the status names the new option")
	var bought_card: Button = hud.soul_buttons["unlock_boulder"]
	_check(
		bought_card.get_node("Price").text == "OWNED",
		"the bought option card becomes OWNED"
	)
	_check(bought_card.disabled, "a bought option cannot be bought twice")
	_check(not boulder_card.disabled, "the unlocked trap joins direct stock")
	_check(boulder_card.get_node("Price").text == "89g", "the unlocked trap shows its gold price")
	_check(wraith_card.disabled, "other Souls-locked stock stays closed")

	# The newly unlocked stock still follows the normal build-phase click-to-place flow.
	trap_list = hud.trap_list
	trap_list.get_parent().show()
	traps_tab_pressed(hud)
	boulder_card.pressed.emit()
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	var room = state.graph.get_room(1)
	_check(room.trap != null and room.trap.def_id == "boulder", "the unlocked trap can be placed")
	_check(state.run.gold == gold_before - 89, "the trap placement still charges gold")
	_check("Boulder placed" in status_label.text, "the store confirms the placement")

	state.end_reason = "win"
	state.last_souls_award = 7
	controller._refresh()
	_check(
		hud.last_run_label.text == "LAST RUN · WIN · +7 Souls",
		"the seed card reports the last run's outcome and award"
	)

	state.run.souls = 0
	controller._refresh()
	controller._buy_soul_unlock("unlock_wraith")
	_check(not state.soul_vault.is_unlocked("unlock_wraith"), "an unaffordable unlock stays closed")
	_check("Need 20 Souls" in status_label.text, "the status explains the Souls shortfall")

	_finish()


func traps_tab_pressed(hud: Node) -> void:
	var tab: Button = hud.tab_buttons.get("traps")
	if tab != null:
		tab.pressed.emit()


func _finish() -> void:
	if _failures == 0:
		print("Souls scene checks passed (hidden-by-default view flag, seed card, vault purchase, gated stock, open Buy Egg).")
		quit(0)
	else:
		push_error("Souls scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
