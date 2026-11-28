extends TestBase

## Headless checks for the RESULTS / transition juice. The pure ResultsFx math,
## HUD ticker/banner/award widgets, motes, VICTORY burst, full-HP restore sweep,
## staggered board reveal, and controller bus wiring are all presentation-only:
## no sim, gold, build, or phase rule may change because a readout animated.
## Run: godot --headless --path . --script res://tests/test_results_fx.gd


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(23)
	var state = boot.get("state")
	var dungeon = boot.get("dungeon")
	var hud = boot.get("hud")
	if state == null or dungeon == null or hud == null:
		_finish()
		return
	dungeon.set_process(false)
	var controller: Node = dungeon
	var scene_vfx = controller.get("vfx_layer")
	_check(scene_vfx != null, "the controller owns a VfxLayer")

	_check_pure_helpers()
	_check_hud_widgets(hud)
	_check_vfx_layer()
	await _check_controller_wiring(state, dungeon, hud, scene_vfx)

	_finish("Results/transition VFX checks passed (pure rules, HUD, motes, reveal, wiring).")


func _check_pure_helpers() -> void:
	# 1. Summary extraction clamps negatives and exposes the four ticker stats.
	var stats: Dictionary = ResultsFx.stats_from_summary({
		"downed": 3, "theft": 14, "bounty": -5, "escaped": 2,
	})
	_check(int(stats["downed"]) == 3, "downed count is read from the summary")
	_check(int(stats["theft"]) == 14, "theft is read from the summary")
	_check(int(stats["bounty"]) == 0, "negative bounties clamp to zero")
	_check(int(stats["escaped"]) == 2, "breaches are read from the summary")
	_check(ResultsFx.TICKER_STATS.size() == 4, "there are four sequential readouts")

	# 2. Ticker windows are disjoint, sequential, and end at the shared total.
	var first: Vector2 = ResultsFx.ticker_window(0)
	var second: Vector2 = ResultsFx.ticker_window(1)
	_check(is_zero_approx(first.x), "the first ticker starts at zero")
	_check(first.y < second.x, "ticker windows do not overlap")
	_check(
		is_equal_approx(ResultsFx.ticker_total_seconds(), ResultsFx.ticker_window(3).y),
		"the ticker duration matches the last window's end"
	)
	_check(ResultsFx.ticker_value(10, first.x, 0) == 0, "a stat counts from zero")
	_check(ResultsFx.ticker_value(10, first.y, 0) == 10, "a stat reaches its target")
	_check(ResultsFx.ticker_value(10, first.x, 1) == 0, "later stats wait their turn")
	var mid: int = ResultsFx.ticker_value(10, first.x + first.y * 0.5, 0)
	_check(mid > 0 and mid < 10, "a stat ramps between its window bounds")

	# 3. LEVEL banner envelope slams past full then fades out.
	_check(ResultsFx.banner_scale(0.0) < 1.0, "the banner starts small")
	_check(is_equal_approx(ResultsFx.banner_scale(1.0), 1.0), "the banner settles at full scale")
	_check(is_equal_approx(ResultsFx.banner_alpha(0.0), 0.0), "the banner starts transparent")
	_check(is_equal_approx(ResultsFx.banner_alpha(0.5), 1.0), "the banner holds opaque")
	_check(is_equal_approx(ResultsFx.banner_alpha(1.0), 0.0), "the banner fades out")

	# 4. Particle math is deterministic and bounded.
	_check(is_equal_approx(FxMath.particle_seed(0), 0.0), "particle seeds start at zero")
	_check(FxMath.particle_seed(1) > 0.0 and FxMath.particle_seed(1) < 1.0, "seeds stay in 0..1")
	_check(is_equal_approx(FxMath.particle_seed(7), FxMath.particle_seed(7)), "seeds replay identically")
	var screen := Rect2(Vector2.ZERO, Vector2(1152.0, 648.0))
	var mote_start: Vector2 = ResultsFx.mote_point(3, 0.0, screen)
	var mote_end: Vector2 = ResultsFx.mote_point(3, 1.0, screen)
	_check(mote_start.y > mote_end.y, "fade motes drift upward")
	_check(is_equal_approx(ResultsFx.mote_alpha(0.0, 3), 0.0), "motes fade in from nothing")
	_check(is_equal_approx(ResultsFx.mote_alpha(1.0, 3), 0.0), "motes fade out at the end")
	_check(is_equal_approx(ResultsFx.burst_alpha(0.0), 1.0), "the burst starts opaque")
	_check(is_equal_approx(ResultsFx.burst_alpha(1.0), 0.0), "the burst fades out")
	var burst_center: Vector2 = ResultsFx.burst_point(1, 0.0, 80.0)
	var burst_edge: Vector2 = ResultsFx.burst_point(1, 1.0, 80.0)
	_check(burst_center == Vector2.ZERO, "burst specks start at the centre")
	_check(burst_edge.length() > 0.0 and burst_edge.length() <= 80.0, "burst specks radiate outward")

	# 5. Row shutters clear top-to-bottom.
	_check(is_equal_approx(ResultsFx.row_reveal_alpha(0, 0.0), 1.0), "row 0 starts covered")
	_check(ResultsFx.row_reveal_alpha(3, 0.3) > ResultsFx.row_reveal_alpha(0, 0.3), "late rows stay covered longer")
	_check(is_equal_approx(ResultsFx.row_reveal_alpha(0, 1.0), 0.0), "row 0 clears by the end")
	_check(ResultsFx.REVEAL_ROWS == DungeonGraph.ROWS, "one shutter per board row")


func _check_hud_widgets(hud) -> void:
	# 6. The ticker panel counts the four final values in, without touching gold.
	var gold_before: int = hud.gold_label.text.strip_edges().to_int()
	hud.show_results({
		"downed": 3, "theft": 14, "bounty": 20, "escaped": 1,
	})
	_check(hud.results_panel.visible, "show_results reveals the ticker panel")
	_check(hud.results_value_labels.size() == 4, "the panel has four readout labels")
	_check(hud.results_value_labels[0].text == "0", "readouts start at zero")
	hud._advance_results_tickers(ResultsFx.ticker_window(0).y)
	_check(hud.results_value_labels[0].text == "3", "the first readout reaches its target")
	_check(hud.results_value_labels[1].text == "0", "the second readout has not started yet")
	hud._finish_results_tickers()
	_check(hud.results_value_labels[1].text == "14", "theft settles on its final value")
	_check(hud.results_value_labels[2].text == "20", "bounty settles on its final value")
	_check(hud.results_value_labels[3].text == "1", "breaches settle on their final value")
	_check(hud.gold_label.text.strip_edges().to_int() == gold_before, "the ticker never changes the Hoard")

	# 7. LEVEL banner names the next wave and clears on completion.
	hud.show_level_banner(7)
	_check(hud.level_banner.text == "LEVEL 7", "the banner announces the supplied level")
	_check(hud.level_banner.visible, "the banner is visible on show")
	hud._advance_level_banner(0.5)
	_check(is_equal_approx(hud.level_banner.modulate.a, 1.0), "the banner holds opaque mid-slam")
	hud._finish_level_banner()
	_check(not hud.level_banner.visible, "the banner hides when the slam finishes")

	# 8. Souls award flips in purple with a victory prefix; reset clears it.
	hud.show_souls_award(8, true)
	_check(hud.award_panel.visible, "the award card is shown at run end")
	_check("VICTORY" in hud.award_label.text and "+8 SOULS" in hud.award_label.text, "the win award reads correctly")
	_check(hud.award_panel.modulate.is_equal_approx(ResultsFx.AWARD_PURPLE), "the award card starts purple")
	_check(is_zero_approx(hud.award_panel.scale.x), "the award card starts edge-on")
	hud._finish_award_flip()
	_check(hud.award_panel.modulate.is_equal_approx(Color.WHITE), "the purple glow settles to white")
	_check(at_rest(hud.award_panel), "the award card rests at full scale after the flip")
	hud.show_souls_award(3, false)
	_check("RUN OVER" in hud.award_label.text, "a loss award reads RUN OVER")
	hud.pulse_victory()
	_check(hud._victory_pulse_tween != null, "the victory chip starts a pulse")
	hud.reset_results_fx()
	_check(not hud.results_panel.visible, "reset hides the ticker panel")
	_check(not hud.level_banner.visible, "reset hides the banner")
	_check(not hud.award_panel.visible, "reset hides the award card")
	_check(hud._victory_pulse_tween == null, "reset cancels the victory pulse")
	_check(at_rest(hud._phase_panel), "the phase chip rests after reset")


func _check_vfx_layer() -> void:
	# 9. Fade motes live on a layer above the black fade rect and clean up.
	var layer := VfxLayer.new()
	root.add_child(layer)
	layer.spawn_fade_motes(0.1)
	_check(layer._fade_mote_layers.size() == 1, "spawning motes adds one transient layer")
	var motes_layer: Node = layer._fade_mote_layers[0]
	_check(motes_layer is CanvasLayer, "motes sit on a CanvasLayer")
	_check(motes_layer.layer == VfxLayer.FADE_MOTE_CANVAS_LAYER, "motes render above the fade rect")
	layer.clear_fade_motes()
	_check(layer._fade_mote_layers.is_empty(), "clear_fade_motes drops the mote layer")

	# 10. VICTORY burst spawns a world-space speck effect that fades on its clock.
	var before: int = layer.get_child_count()
	layer.spawn_victory_burst(Vector2(120.0, 96.0))
	var burst := _find_victory_burst(layer)
	_check(layer.get_child_count() == before + 1, "the burst adds one transient effect")
	_check(burst != null, "the VICTORY burst effect exists")
	if burst != null:
		_check(burst.position == Vector2(120.0, 96.0), "the burst anchors at the Hoard")
		layer._advance_victory_burst(burst, 1.0)
		_check(is_equal_approx(burst.progress, 1.0), "the burst advances on its clock")

	# 10b. Full-HP restore sweep crosses the token row once and fades invisibly.
	_check(
		is_equal_approx(
			VfxLayer.restore_sweep_offset(0.0), -VfxLayer.RESTORE_SWEEP_HALF_WIDTH
		) and is_equal_approx(
			VfxLayer.restore_sweep_offset(1.0), VfxLayer.RESTORE_SWEEP_HALF_WIDTH
		),
		"the restore band crosses the whole token row"
	)
	_check(
		is_zero_approx(VfxLayer.restore_sweep_alpha(0.0))
			and is_zero_approx(VfxLayer.restore_sweep_alpha(1.0))
			and VfxLayer.restore_sweep_alpha(0.5) > 0.0,
		"the restore band fades in and out"
	)
	var restore_before: int = layer.effect_count("restore_sweep")
	var restore_anchor := Vector2(44.0, 60.0)
	layer.spawn_restore_sweep(restore_anchor)
	_check(
		layer.effect_count("restore_sweep") == restore_before + 1,
		"a restored room spawns one sweep"
	)
	var sweep: Node = _find_restore_sweep(layer)
	if sweep != null:
		_check(sweep.position == restore_anchor, "the restore sweep anchors at the token row")
		sweep.set_progress(0.5)
		_check(is_equal_approx(sweep.get("progress"), 0.5), "the restore sweep follows its clock")

	# 11. Staggered row shutters track the reveal and clear when told to.
	var bands: Array[Rect2] = [Rect2(0.0, 0.0, 320.0, 80.0), Rect2(0.0, 80.0, 320.0, 80.0)]
	layer.begin_board_reveal(bands)
	var reveal := _find_board_reveal(layer)
	_check(reveal != null, "begin_board_reveal creates the shutter effect")
	if reveal != null:
		_check(reveal.visible and is_zero_approx(reveal.progress), "shutters start fully covering the board")
		layer.advance_board_reveal(0.5)
		_check(is_equal_approx(reveal.progress, 0.5), "shutters follow the reveal clock")
		layer.clear_board_reveal()
		_check(not reveal.visible and is_equal_approx(reveal.progress, 1.0), "clear_board_reveal removes the shutters")


func _check_controller_wiring(state, dungeon, hud, scene_vfx) -> void:
	var bus: Node = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload exists")
	if bus == null:
		return
	_check(bus.has_signal("monsters_restored"), "EventBus carries the restore sweep fact")
	var restored_events: Array = []
	var restore_cb := func(room_ids: Array) -> void:
		restored_events.append(room_ids.duplicate())
	bus.monsters_restored.connect(restore_cb)

	# 12. A normal raid end mirrors the summary into HUD widgets only. A wounded
	# guard is in place first so the real cleanup can restore it behind the fade.
	_check(state.build.place_monster(1, "slime"), "a slime is placed for the restore check")
	var wounded = state.graph.get_room(1).monsters[0]
	wounded.hp = 1
	state._set_phase(state.Phase.RESULTS)
	var sweeps_before: int = scene_vfx.effect_count("restore_sweep")
	var gold_before: int = state.run.gold
	var level_before: int = state.run.level
	var summary: Dictionary = {
		"downed": 2, "theft": 14, "bounty": 0, "escaped": 2,
	}
	bus.emit_signal("raid_ended", summary)
	_check(hud.results_panel.visible, "raid_ended shows the results ticker")
	_check(
		hud.level_banner.text == "LEVEL %d" % (level_before + 1),
		"raid_ended banners the next level"
	)
	_check(dungeon.get("_results_exiting"), "raid_ended starts the results exit")
	_check(dungeon.get("_results_waiting_for_click"), "raid_ended waits for confirmation")
	_check(
		hud.results_prompt_label != null and hud.results_prompt_label.visible,
		"the results panel shows the click prompt"
	)
	_check(state.run.gold == gold_before, "results VFX never touch the Hoard")
	_check(state.phase == state.Phase.RESULTS, "results VFX never change the phase")

	# 13. The stats stay until confirmation; then motes spawn once and the board
	# reveal staggers behind the two-second fade.
	dungeon.call("_advance_results_exit", 5.0)
	_check(state.phase == state.Phase.RESULTS, "the stats never auto-fade")
	_check(scene_vfx._fade_mote_layers.is_empty(), "no fade motes start during the wait")
	var confirmed: bool = dungeon.call("_confirm_results")
	_check(confirmed, "a click/Space acknowledges the results hold")
	_check(not dungeon.get("_results_waiting_for_click"), "confirmation clears the wait flag")
	_check(not hud.results_prompt_label.visible, "confirmation hides the click prompt")
	_check(not dungeon.call("_confirm_results"), "extra confirmation during the fade is ignored")
	dungeon.call("_advance_results_exit", 1.5)
	_check(scene_vfx._fade_mote_layers.size() == 1, "the fade spawns drifting embers")
	dungeon.call("_advance_results_exit", 0.49)
	dungeon.call("_advance_results_exit", 0.01)
	var reveal := _find_board_reveal(scene_vfx)
	_check(state.phase == state.Phase.BUILD, "the fade hands back to BUILD as before")
	_check(restored_events.size() == 1, "the real cleanup emits one restore fact")
	if not restored_events.is_empty():
		_check(restored_events[0].has(1), "the restore fact names the monster's room")
	_check(
		scene_vfx.effect_count("restore_sweep") == sweeps_before + 1,
		"the restored room gets one green sweep"
	)
	_check(wounded.hp == wounded.max_hp, "the restore rule itself still runs")
	_check(reveal != null and reveal.visible, "the board reveal shutters are active")
	if reveal != null:
		dungeon.call("_advance_results_exit", 0.2)
		_check(is_equal_approx(reveal.progress, 0.5), "the reveal follows the stagger clock")
	dungeon.call("_advance_results_exit", 0.2)
	_check(not dungeon.get("_results_exiting"), "the transition finishes")
	_check(scene_vfx._fade_mote_layers.is_empty(), "motes are cleaned up after the reveal")
	_check(reveal == null or not reveal.visible, "the shutters clear when the reveal ends")

	# 14. A VICTORY run end flips the award card, pulses the chip, and bursts gold.
	state._set_phase(state.Phase.RUN_END)
	state.end_reason = "win"
	state.last_souls_award = 6
	state.run.souls = 16
	gold_before = state.run.gold
	bus.emit_signal("raid_ended", {"downed": 1, "theft": 0, "bounty": 10, "escaped": 0})
	_check(hud.award_panel.visible, "run end shows the Souls award card")
	_check("VICTORY" in hud.award_label.text, "a win award is labelled VICTORY")
	_check(hud._victory_pulse_tween != null, "a win pulses the VICTORY chip")
	_check(_find_victory_burst(scene_vfx) != null, "a win spawns the gold burst")
	_check(state.run.gold == gold_before, "run-end VFX never touch the Hoard")
	_check(hud.souls_label.text == "SOULS · 10", "the Souls plate rolls from the pre-award total")

	# 15. A loss awards Souls without a victory pulse; a fresh run clears it all.
	state._set_phase(state.Phase.RUN_END)
	state.end_reason = "hoard_empty"
	state.last_souls_award = 3
	state.run.souls = 19
	bus.emit_signal("raid_ended", {"downed": 0, "theft": 7, "bounty": 0, "escaped": 1})
	_check("RUN OVER" in hud.award_label.text, "a loss award is labelled RUN OVER")
	_check(hud._victory_pulse_tween == null, "a loss does not pulse VICTORY")
	dungeon.call("_start_new_run")
	_check(not hud.award_panel.visible, "a fresh run clears the award card")
	_check(not hud.results_panel.visible, "a fresh run clears the ticker panel")
	_check(scene_vfx._fade_mote_layers.is_empty(), "a fresh run clears in-flight motes")
	bus.monsters_restored.disconnect(restore_cb)


func _find_victory_burst(layer: Node) -> Node:
	for child in layer.get_children():
		if child.get("is_victory_burst") == true:
			return child
	return null


func _find_restore_sweep(layer: Node) -> Node:
	for child in layer.get_children():
		if child.get("is_restore_sweep") == true:
			return child
	return null


func _find_board_reveal(layer: Node) -> Node:
	for child in layer.get_children():
		if child.get("row_rects") != null:
			return child
	return null
