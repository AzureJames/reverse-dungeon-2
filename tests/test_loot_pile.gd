extends TestBase

## Hoard coin pile: the Hoard room shows three stacks of coin sprites that follow
## the live gold total (10g per coin through 100g, then one coin per 100g past
## that, capped at 30). Presentation-only; no rule reads it.
## Run: godot --headless --path . --script res://tests/test_loot_pile.gd


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(37)
	var state: Node = boot.get("state", null)
	var dungeon: Node = boot.get("dungeon", null)
	if state == null or dungeon == null:
		_finish("Loot pile checks failed (no dungeon).")
		return
	var loot: Node = dungeon.get_node_or_null("LootPile")
	_check(loot != null, "the dungeon scene holds the loot pile")
	if loot == null:
		_finish("Loot pile checks failed (no pile node).")
		return
	var pile_script: GDScript = loot.get_script()
	var constants: Dictionary = pile_script.get_script_constant_map()

	_check(int(constants.get("STACK_COUNT", 0)) == 3, "the pile has three stacks")
	_check(int(constants.get("MAX_COINS", 0)) == 30, "the pile caps at thirty sprites")
	_check(loot.get_child_count() == 30, "all thirty coin sprites are prebuilt")
	_check(int(loot.get("_stack_origins").size()) == 3, "three stack anchors are laid out")
	var first: Sprite2D = loot.get_child(0) as Sprite2D
	_check(
		first != null and first.texture != null and first.has_meta("loot_coin"),
		"each child is a coin sprite"
	)

	# Pure readout rule: one coin per 10g through 100g, then per 100g past that.
	_check(pile_script.coins_for_gold(0) == 0, "an empty Hoard shows no coins")
	_check(pile_script.coins_for_gold(90) == 9, "90g shows nine coins")
	_check(pile_script.coins_for_gold(100) == 10, "100g shows ten coins")
	_check(pile_script.coins_for_gold(199) == 10, "199g still shows ten coins")
	_check(pile_script.coins_for_gold(200) == 11, "200g adds the first 100g coin")
	_check(pile_script.coins_for_gold(2100) == 30, "the pile maxes out at 30 sprites")
	_check(pile_script.coins_for_gold(99999) == 30, "the sprite cap holds at high gold")

	# The starting Hoard shows its tier's coins, and the live poll follows it.
	var start_gold: int = state.run.gold
	_check(
		int(loot.call("shown_coins")) == pile_script.coins_for_gold(start_gold),
		"the starting Hoard matches its coin tier"
	)

	await _set_gold(state, 250)
	_check(state.run.gold == 250, "the test tops the Hoard up to 250g")
	_check(int(loot.call("shown_coins")) == 11, "the pile follows a 250g Hoard")

	await _set_gold(state, 90)
	_check(state.run.gold == 90, "the test spends the Hoard back to 90g")
	_check(int(loot.call("shown_coins")) == 9, "the pile shrinks to nine coins")

	await _set_gold(state, 5000)
	_check(int(loot.call("shown_coins")) == 30, "a huge Hoard holds the thirty-sprite cap")

	await _set_gold(state, 0)
	_check(int(loot.call("shown_coins")) == 0, "emptying the Hoard clears every coin")

	_finish("Loot pile checks passed (three stacks, gold tiers, 30-sprite cap).")


## Moves the Hoard to an exact total through the normal earn/spend API.
func _set_gold(state: Node, target: int) -> void:
	var delta: int = target - state.run.gold
	if delta > 0:
		state.run.earn(delta)
	elif delta < 0:
		state.run.spend(-delta)
	await _settle()


## Polled pile updates happen in `_process`, which runs after `process_frame`.
func _settle() -> void:
	await process_frame
	await process_frame
