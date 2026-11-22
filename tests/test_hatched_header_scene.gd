extends TestBase

## Headless check for the HATCHED MONSTERS! header entrance. On the empty ->
## first-hatch edge the header is lifted above its spot and transparent, holds
## for HATCH_REVEAL_DELAY_SECONDS (so the gold-bordered cards read first), then
## drops in and fades up. It resets cleanly when the reserve empties and never
## re-arms on a refresh or a deploy that keeps a card. Only position/modulate
## animate, so gold, phase, and selection are intact.
## Run: godot --headless --path . --script res://tests/test_hatched_header_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var data = ctx.data
	var hud = ctx.hud
	if state == null or data == null or hud == null:
		_finish()
		return

	var header: Label = hud.reserve_header
	_check(header != null, "the HUD owns the HATCHED MONSTERS! header")
	if header == null:
		_finish()
		return
	_check(not header.visible, "the header starts hidden on an empty reserve")
	_check(hud._hatched_header_tween == null, "no entrance tween runs at boot")

	var slime_def = data.get_monster_def("slime")
	var bat_def = data.get_monster_def("bat")
	_check(slime_def != null and bat_def != null, "slime/bat defs load")
	if slime_def == null or bat_def == null:
		_finish()
		return
	var slime: MonsterState = MonsterState.new(slime_def, 0, 6101)
	var bat: MonsterState = MonsterState.new(bat_def, 1, 6102)

	var one: Array[MonsterState] = [slime]
	var two: Array[MonsterState] = [slime, bat]
	var none: Array[MonsterState] = []

	# First hatch: the header is revealed and lifted off-stage during the delay.
	hud.set_reserve(one)
	var base_y: float = hud._hatched_header_base_y
	_check(header.visible, "the first reserve reveals the header")
	_check(hud._hatched_header_has_base, "the resting y is captured on the first hatch")
	_check(
		hud._hatched_header_tween != null and hud._hatched_header_tween.is_valid(),
		"the first hatch starts an entrance tween"
	)
	_check(
		is_equal_approx(header.position.y, base_y + hud.HATCHED_HEADER_DROP_OFFSET),
		"the header starts above its resting spot"
	)
	_check(is_equal_approx(header.modulate.a, 0.0), "the header starts transparent")

	await create_timer(hud.HATCH_REVEAL_DELAY_SECONDS * 0.5).timeout
	await process_frame
	_check(is_equal_approx(header.modulate.a, 0.0), "the header stays transparent before the delay")

	# Just past the delay it has started sliding down and fading in.
	await create_timer(
		hud.HATCH_REVEAL_DELAY_SECONDS * 0.5 + hud.HATCHED_HEADER_DROP_SECONDS * 0.5
	).timeout
	await process_frame
	_check(header.modulate.a > 0.0 and header.modulate.a < 1.0, "the header fades in after the delay")
	_check(header.position.y > base_y + hud.HATCHED_HEADER_DROP_OFFSET, "the header slides down after the delay")

	# After the drop it rests at full alpha and the tween is released.
	await create_timer(hud.HATCHED_HEADER_DROP_SECONDS + 0.1).timeout
	await process_frame
	_check(is_equal_approx(header.modulate.a, 1.0), "the header finishes fully opaque")
	_check(is_equal_approx(header.position.y, base_y), "the header settles at its resting spot")
	_check(hud._hatched_header_tween == null, "the entrance tween is cleared on finish")

	# A same-signature refresh and a deploy that keeps a card do not re-arm it.
	hud.set_reserve(one)
	_check(
		hud._hatched_header_tween == null and header.visible and is_equal_approx(header.modulate.a, 1.0),
		"a same-signature refresh leaves the header at rest"
	)
	hud.set_reserve(two)
	_check(
		hud._hatched_header_tween == null and header.visible,
		"adding another reserve does not replay the entrance"
	)

	# Last hatch deployed: the section hides cleanly with its transform reset.
	hud.set_reserve(none)
	_check(not header.visible, "an empty reserve hides the header")
	_check(hud._hatched_header_tween == null, "emptying the reserve clears the tween")
	_check(is_equal_approx(header.modulate.a, 1.0), "emptying the reserve restores full alpha")
	_check(is_equal_approx(header.position.y, base_y), "emptying the reserve restores its resting y")

	# A later first hatch drops in again (after its delay), proving a clean re-arm.
	hud.set_reserve(one)
	_check(
		hud._hatched_header_tween != null and is_equal_approx(header.modulate.a, 0.0),
		"the next first hatch re-arms the header off-stage"
	)
	await create_timer(hud.HATCH_REVEAL_DELAY_SECONDS + 0.05).timeout
	await process_frame
	_check(
		hud._hatched_header_tween != null and header.modulate.a > 0.0,
		"the re-armed header starts its drop after the delay"
	)

	_check(hud._selected_kind == hud.SELECT_NONE, "the entrance selects no stock")
	_check(state.phase == state.Phase.BUILD, "the entrance leaves the phase alone")
	_check(state.run.gold == 120, "the entrance spends no gold")
	_finish("Hatched header entrance checks passed (delayed drop, settle, no re-arm, clean hide, re-arm).")
