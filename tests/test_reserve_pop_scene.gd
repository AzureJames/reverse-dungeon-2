extends TestBase

## Headless check for the reserve card pop. A genuinely new reserve card scales
## in from a small overshoot and bounces back to 1; refresh and deploy rebuilds
## never re-pop an existing card. Only scale/pivot are animated, so gold, phase,
## and the stock selection are untouched.
## Run: godot --headless --path . --script res://tests/test_reserve_pop_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var data = ctx.data
	var hud = ctx.hud
	if state == null or data == null or hud == null:
		_finish()
		return

	var slime_def = data.get_monster_def("slime")
	var bat_def = data.get_monster_def("bat")
	_check(slime_def != null and bat_def != null, "slime/bat defs load")
	if slime_def == null or bat_def == null:
		_finish()
		return

	# A first reserve card pops from the small start scale.
	var slime: MonsterState = MonsterState.new(slime_def, 0, 5001)
	var first: Array[MonsterState] = [slime]
	hud.set_reserve(first)
	var card: Button = hud.reserve_buttons.get(5001, null)
	_check(card != null, "the reserve lists the hatched slime")
	if card == null:
		_finish()
		return
	_check(
		card.scale.is_equal_approx(hud.RESERVE_POP_START),
		"a fresh reserve card starts at the overshoot scale"
	)
	_check(
		hud._reserve_pop_tweens.has(card.get_instance_id()),
		"the fresh card owns an in-flight pop tween"
	)
	# Mid-tween it has moved off the start scale; after the pop it settles at 1.
	await create_timer(hud.RESERVE_POP_SECONDS * 0.5).timeout
	await process_frame
	_check(not card.scale.is_equal_approx(hud.RESERVE_POP_START), "the pop animates the scale")
	await create_timer(hud.RESERVE_POP_SECONDS + 0.1).timeout
	await process_frame
	_check(at_rest(card), "the card settles back to normal scale")
	_check(not hud._reserve_pop_tweens.has(card.get_instance_id()), "the pop tween is cleared")

	# Rebuilding the identical reserve must not re-pop anything.
	hud.set_reserve(first)
	card = hud.reserve_buttons.get(5001, null)
	_check(card != null and at_rest(card), "a same-signature refresh leaves the card at rest")
	_check(hud._reserve_pop_tweens.is_empty(), "a same-signature refresh starts no pop")

	# Growing the reserve pops only the genuinely new card, not the old one.
	var bat: MonsterState = MonsterState.new(bat_def, 1, 5002)
	var grown: Array[MonsterState] = [slime, bat]
	hud.set_reserve(grown)
	var old_card: Button = hud.reserve_buttons.get(5001, null)
	var new_card: Button = hud.reserve_buttons.get(5002, null)
	_check(old_card != null and new_card != null, "both reserve cards are listed")
	if old_card != null and new_card != null:
		_check(at_rest(old_card), "the existing card does not re-pop on growth")
		_check(
			new_card.scale.is_equal_approx(hud.RESERVE_POP_START),
			"only the new card pops on growth"
		)
		_check(
			hud._reserve_pop_tweens.size() == 1,
			"only one pop tween runs after growth"
		)
		await create_timer(hud.RESERVE_POP_SECONDS + 0.1).timeout
		await process_frame
		_check(at_rest(new_card), "the new card settles back to normal scale")

	# Shrinking the reserve (a deploy) starts no pop.
	hud.set_reserve(first)
	var remaining: Button = hud.reserve_buttons.get(5001, null)
	_check(remaining != null and at_rest(remaining), "a deploy leaves the remaining card at rest")
	_check(hud._reserve_pop_tweens.is_empty(), "a deploy starts no pop")

	_check(hud._selected_kind == hud.SELECT_NONE, "the pop selects no stock")
	_check(state.phase == state.Phase.BUILD, "the pop leaves the phase alone")
	_check(state.run.gold == 120, "the pop spends no gold")
	_finish("Reserve card pop checks passed (fresh pop, no refresh/deploy re-pop, bounce restore).")
