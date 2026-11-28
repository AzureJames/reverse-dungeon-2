extends SceneTree

## Headless check for the HUD card hover lift. Stock buttons and monster rows
## tween up 2px and gain a warm gold glow; leaving restores the container's y and
## the plain card style. Disabled cards do nothing. No stock/build rule is read.
## Run: godot --headless --path . --script res://tests/test_card_hover_lift_scene.gd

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
	_check(hud != null, "the dungeon has a HUD")
	if hud == null:
		_finish()
		return

	# Monster roster rows are Panels: swap the panel style and lift the row.
	var row: Panel = hud.monster_rows.get("slime", null)
	_check(row != null, "the roster has a Slime row")
	if row != null:
		var base_y: float = row.position.y
		row.mouse_entered.emit()
		await create_timer(0.15).timeout
		await process_frame
		_check(row.position.y <= base_y - 1.0, "hovering a roster row lifts it")
		var glow: StyleBoxFlat = row.get_theme_stylebox("panel") as StyleBoxFlat
		_check(glow != null and glow.shadow_size > 0, "the lifted row has a glow shadow")
		_check(
			glow != null and glow.border_color == hud.GOLD_HOVER,
			"the lifted row has a warm gold edge"
		)
		row.mouse_exited.emit()
		await create_timer(0.15).timeout
		await process_frame
		_check(is_equal_approx(row.position.y, base_y), "leaving a row restores its y")
		var plain: StyleBoxFlat = row.get_theme_stylebox("panel") as StyleBoxFlat
		_check(plain != null and plain.shadow_size == 0, "leaving a row removes the glow")

	# Stock cards are Buttons: their hover style already carries the gold glow.
	# Show the tab first so the container has assigned real card positions.
	hud.select_tab(hud.TAB_TRAPS)
	await create_timer(0.25).timeout
	await process_frame
	var stock: Button = hud.trap_buttons.get("spike_pit", null)
	_check(stock != null, "the Traps tab has a Spike Pit card")
	if stock != null:
		var base_y: float = stock.position.y
		stock.mouse_entered.emit()
		await create_timer(0.15).timeout
		await process_frame
		_check(stock.position.y <= base_y - 1.0, "hovering a stock card lifts it")
		var hover_style: StyleBoxFlat = stock.get_theme_stylebox("hover") as StyleBoxFlat
		_check(hover_style != null and hover_style.shadow_size > 0, "the stock hover glows")
		_check(
			hover_style != null and hover_style.border_color == hud.GOLD_HOVER,
			"the stock hover edge is warm gold"
		)
		stock.mouse_exited.emit()
		await create_timer(0.15).timeout
		await process_frame
		_check(is_equal_approx(stock.position.y, base_y), "leaving a stock card restores its y")

	# A disabled card (unaffordable Soul unlock) never lifts or glows visibly.
	# Reveal the hidden-by-default view tab so its cards have a live layout.
	hud.set_souls_tab_visible(true)
	var disabled_card: Button = null
	for card in hud.soul_buttons.values():
		if (card as Button).disabled:
			disabled_card = card
			break
	_check(disabled_card != null, "an unaffordable Soul card is disabled")
	if disabled_card != null:
		var base_y: float = disabled_card.position.y
		disabled_card.mouse_entered.emit()
		await process_frame
		_check(is_equal_approx(disabled_card.position.y, base_y), "a disabled card does not lift")
		var disabled_style: StyleBoxFlat = disabled_card.get_theme_stylebox("disabled") as StyleBoxFlat
		_check(disabled_style != null and disabled_style.shadow_size == 0, "a disabled card stays plain")

	_check(hud._selected_kind == hud.SELECT_NONE, "hovering cards selects no stock")
	_check(state.phase == state.Phase.BUILD, "hovering cards leaves the phase alone")
	_check(state.run.gold == 95, "hovering cards spends no gold")
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Card hover lift checks passed (row/card lift, glow, restore, disabled no-op).")
		quit(0)
	else:
		push_error("Card hover lift checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
