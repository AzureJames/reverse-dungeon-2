extends SceneTree

## Headless check for the HUD tab-switch wipe. The stock swap is immediate; a
## gold band sweeps across the sidebar while the incoming tab fades up. All of it
## is presentation-only — no gold, phase, or stock-selection rules are touched.
## Run: godot --headless --path . --script res://tests/test_tab_wipe_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1152, 648)
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	state.new_run(17)

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await process_frame

	var hud = dungeon.get_node_or_null("UI/HUD")
	var sidebar: Control = null if hud == null else hud.get_node_or_null("Sidebar")
	var wipe: ColorRect = null if sidebar == null else sidebar.get_node_or_null("TabWipe")
	_check(hud != null and sidebar != null and wipe != null, "the sidebar has a TabWipe overlay")
	if hud == null or wipe == null:
		_finish()
		return
	_check(not wipe.visible, "the wipe starts hidden on the default tab")
	_check(
		wipe.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"the wipe never eats tab clicks"
	)
	_check(wipe.z_index > 0, "the wipe draws above the stock cards")
	_check(not hud.is_souls_tab_visible(), "the store Souls tab starts hidden")
	hud.select_tab(hud.TAB_SOULS)
	_check(
		hud._card_scroll.visible and not hud._soul_scroll.visible,
		"the hidden Souls tab cannot be selected"
	)
	hud.set_souls_tab_visible(true)
	_check(hud.tab_buttons[hud.TAB_SOULS].visible, "the view flag reveals the Souls tab")

	var start_left: float = wipe.offset_left
	_check(
		hud._card_scroll.visible and hud._card_scroll.modulate.a == 1.0,
		"the Monsters tab is fully visible before any switch"
	)

	# Switching swaps the stock immediately, then animates the band and fade.
	hud.select_tab(hud.TAB_TRAPS)
	_check(hud._trap_scroll.visible and not hud._card_scroll.visible, "the Traps tab swaps at once")
	_check(wipe.visible, "the wipe becomes visible on a tab switch")
	_check(
		hud._trap_scroll.modulate.a < 1.0 and hud._trap_scroll.modulate.a > 0.0,
		"the incoming tab fades up from partial alpha"
	)
	_check(wipe.offset_left == start_left, "the band starts at the sidebar's left edge")
	await process_frame  # headless frames carry a large delta; sample the first step
	_check(wipe.offset_left > start_left, "the band slides across the sidebar")
	_check(wipe.modulate.a < 1.0, "the band fades as it sweeps")
	await create_timer(0.15).timeout
	await process_frame
	_check(not wipe.visible, "the wipe hides after the sweep")
	_check(wipe.modulate.a == 1.0, "the band's alpha is restored")
	_check(wipe.offset_left == start_left and wipe.offset_right == 0.0, "the band resets to the left edge")
	_check(_all_scrolls_opaque(hud), "every tab returns to full alpha")

	# A rapid re-switch kills the old tween and restores the previous tab.
	hud.select_tab(hud.TAB_ITEMS)
	_check(hud._trap_scroll.modulate.a == 1.0, "the interrupted tab is restored")
	_check(hud._items_scroll.modulate.a < 1.0, "the newly requested tab starts faded")
	hud.select_tab(hud.TAB_SOULS)
	_check(hud._items_scroll.modulate.a == 1.0, "the second rapid switch restores Items")
	_check(hud._soul_scroll.modulate.a < 1.0, "Souls fades in after the rapid switch")
	await create_timer(0.25).timeout
	await process_frame
	_check(not wipe.visible and _all_scrolls_opaque(hud), "only the last wipe remains active")

	# Selecting the same tab again is a no-op for the visual sweep.
	hud.select_tab(hud.TAB_SOULS)
	_check(not wipe.visible, "re-selecting the active tab does not wipe")
	_check(_all_scrolls_opaque(hud), "the active tab stays fully visible")

	_check(state.phase == state.Phase.BUILD, "the HUD wipe leaves the phase alone")
	_check(state.run.gold == 95, "the HUD wipe spends no gold")
	_finish()


func _all_scrolls_opaque(hud: Node) -> bool:
	return (
		hud._card_scroll.modulate.a == 1.0
		and hud._trap_scroll.modulate.a == 1.0
		and hud._items_scroll.modulate.a == 1.0
		and hud._soul_scroll.modulate.a == 1.0
	)


func _finish() -> void:
	if _failures == 0:
		print("Tab wipe checks passed (slide, fade, rapid switch, no rule changes).")
		quit(0)
	else:
		push_error("Tab wipe checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
