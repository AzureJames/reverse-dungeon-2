extends TestBase

## Headless HUD check: the monster store tab starts at the top when the sidebar
## is built and returns to the top whenever the store popup reopens on BUILD.
## Scrolling while BUILD is already open is left alone.
## Run: godot --headless --path . --script res://tests/test_store_scroll_top_scene.gd


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(19)
	var state = boot.get("state")
	var hud = boot.get("hud")
	if state == null or hud == null:
		_finish()
		return

	var scroll: ScrollContainer = hud._card_scroll
	_check(scroll != null, "the monster tab has a scroll container")
	if scroll == null:
		_finish()
		return
	await process_frame
	_check(scroll.scroll_vertical == 0, "the monster tab opens at the top")

	# The full 12-row roster must overflow the panel for this check to mean much.
	scroll.scroll_vertical = 160
	await process_frame
	_check(scroll.scroll_vertical > 0, "the monster roster can scroll down")
	var scrolled: int = scroll.scroll_vertical

	# Reopening the store after RAID resets the roster to the top.
	hud.set_phase(state.Phase.RAID)
	_check(not hud._sidebar.visible, "RAID hides the store popup")
	hud.set_phase(state.Phase.BUILD)
	await process_frame
	_check(hud._sidebar.visible, "BUILD reopens the store popup")
	_check(scroll.scroll_vertical == 0, "reopening the store scrolls the monster tab to the top")

	# A BUILD refresh with the popup already open keeps the player's position.
	scroll.scroll_vertical = scrolled
	await process_frame
	hud.set_phase(state.Phase.BUILD)
	await process_frame
	_check(
		scroll.scroll_vertical > 0,
		"an already-open BUILD keeps the monster tab scroll position"
	)

	_finish("Monster store tab scroll-top checks passed.")
