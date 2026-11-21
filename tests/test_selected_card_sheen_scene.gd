extends SceneTree

## Headless check for the selected-card sheen. One soft gold band loops across
## whichever stock button the HUD has selected; clearing or changing selection
## hides the old band and starts a fresh one. Selection rules are untouched.
## Run: godot --headless --path . --script res://tests/test_selected_card_sheen_scene.gd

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

	# Selecting a trap lights exactly one card and starts its looping sheen.
	var trap_card: Button = hud.trap_buttons.get("spike_pit", null)
	_check(trap_card != null, "the Traps tab has a Spike Pit card")
	if trap_card == null:
		_finish()
		return
	hud.set_selected_trap("spike_pit")
	var sheen: TextureRect = trap_card.get_node_or_null("Sheen") as TextureRect
	_check(hud._selected_sheen_card == trap_card, "the selected trap owns the sheen")
	_check(sheen != null and sheen.visible, "the selected card shows a sheen overlay")
	if sheen == null:
		_finish()
		return
	_check(sheen.texture != null, "the sheen uses a gradient texture")
	_check(sheen.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the sheen ignores clicks")
	var normal: StyleBoxFlat = trap_card.get_theme_stylebox("normal") as StyleBoxFlat
	_check(normal != null and normal.bg_color == hud.GOLD, "the selected card keeps its gold style")
	var start_x: float = sheen.offset_left
	_check(is_equal_approx(start_x, -hud.SHEEN_WIDTH), "the sheen starts off the card's left edge")
	await create_timer(0.2).timeout
	await process_frame
	_check(sheen.offset_left > start_x, "the sheen slides across the selected card")
	_check(hud._sheen_tween != null and hud._sheen_tween.is_valid(), "the sheen loop stays alive")

	# Clearing selection hides the band and stops the tween.
	hud.clear_stock_selection()
	_check(not sheen.visible, "clearing selection hides the sheen")
	_check(hud._selected_sheen_card == null, "clearing selection drops the sheen owner")
	_check(hud._sheen_tween == null, "clearing selection kills the sheen tween")
	_check(is_equal_approx(sheen.offset_left, -hud.SHEEN_WIDTH), "the sheen resets off-card")

	# A different selection moves the sheen to that card only.
	var item_id: String = str(hud.item_buttons.keys()[0])
	var item_card: Button = hud.item_buttons[item_id]
	hud.set_selected_item(item_id)
	var item_sheen: TextureRect = item_card.get_node_or_null("Sheen") as TextureRect
	_check(not sheen.visible, "the previous card's sheen is hidden")
	_check(item_sheen != null and item_sheen.visible, "the new card gets its own sheen")
	_check(hud._selected_sheen_card == item_card, "the new card owns the sheen")

	# Monster Buy Egg buttons are selectable too and get the same overlay lazily.
	hud.set_selected_egg("slime_egg")
	var egg_card: Button = hud.monster_egg_buttons.get("slime", null)
	_check(egg_card != null, "the Slime row has a Buy Egg button")
	if egg_card != null:
		var egg_sheen: TextureRect = egg_card.get_node_or_null("Sheen") as TextureRect
		_check(not item_sheen.visible, "switching to an egg hides the item sheen")
		_check(egg_sheen != null and egg_sheen.visible, "the egg card gains a sheen")
		_check(hud._selected_sheen_card == egg_card, "the egg card owns the sheen")

	_check(hud._selected_kind == hud.SELECT_EGG, "the sheen follows selection without changing it")
	_check(state.phase == state.Phase.BUILD, "the sheen leaves the phase alone")
	_check(state.run.gold == 120, "the sheen spends no gold")
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Selected card sheen checks passed (loop, clear, move, egg card, no rule changes).")
		quit(0)
	else:
		push_error("Selected card sheen checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
