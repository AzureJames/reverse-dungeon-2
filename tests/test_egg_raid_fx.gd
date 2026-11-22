extends TestBase

## Headless checks for the egg and raid presentation cues: shell shimmer/cracks/
## about-to-hatch ring, NO HATCH flash, target reticle, archetype attack arcs,
## boss entrance, and death puff/coins. Every cue is driven from a bus fact or a
## view clock — no sim, gold, build, phase, or egg lifecycle rule may change.
## Run: godot --headless --path . --script res://tests/test_egg_raid_fx.gd


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(31)
	var state = boot.get("state")
	var dungeon = boot.get("dungeon")
	if state == null or dungeon == null:
		_finish()
		return
	dungeon.set_process(false)
	var bus: Node = root.get_node_or_null("EventBus")
	var scene_vfx = dungeon.get("vfx_layer")
	var raid_view = dungeon.get("raid_view")
	var unit_view = dungeon.get("unit_view")
	_check(bus != null, "EventBus autoload exists")
	_check(scene_vfx != null, "the controller owns a VfxLayer")
	_check(raid_view != null and unit_view != null, "the raid and unit views exist")
	if bus == null or scene_vfx == null or raid_view == null or unit_view == null:
		_finish()
		return

	_check_pure_egg_fx()
	_check_pure_raid_fx()
	_check_vfx_layer()
	await _check_scene_wiring(state, dungeon, bus, scene_vfx, raid_view, unit_view)

	_finish("Egg/raid VFX checks passed (pure math, cues, and presentation-only wiring).")


func _check_pure_egg_fx() -> void:
	# 1. Shell shimmer sweeps left-to-right and wraps invisibly.
	_check(
		is_zero_approx(EggFx.shimmer_progress(0.0))
		and is_zero_approx(EggFx.shimmer_progress(EggFx.SHIMMER_PERIOD)),
		"shimmer progress wraps at the period boundary"
	)
	var mid_t: float = EggFx.SHIMMER_PERIOD * 0.5
	_check(
		is_equal_approx(EggFx.shimmer_progress(mid_t), 0.5),
		"shimmer sweeps linearly across the shell"
	)
	_check(is_zero_approx(EggFx.shimmer_alpha(0.0)), "shimmer fades in from nothing")
	_check(EggFx.shimmer_alpha(mid_t) > 0.0, "shimmer is brightest mid-sweep")
	_check(
		is_equal_approx(EggFx.shimmer_center_x(0.0), -EggFx.SHIMMER_HALF_WIDTH),
		"shimmer starts at the shell's left edge"
	)
	_check(
		is_zero_approx(EggFx.shimmer_center_x(mid_t)),
		"shimmer crosses the shell centre halfway through"
	)

	# 2. Cracks grow with incubation and never draw an unbounded zigzag.
	_check(EggFx.incubation_elapsed(2, 2) == 0, "a fresh egg has no elapsed raids")
	_check(EggFx.incubation_elapsed(0, 2) == 2, "a ready egg has completed every raid")
	_check(EggFx.incubation_elapsed(-3, 2) == 2, "negative days clamp to done")
	_check(EggFx.incubation_elapsed(9, 2) == 0, "excess days clamp to the total")
	_check(EggFx.crack_count(2, 2) == 0, "a fresh egg has no cracks")
	_check(EggFx.crack_count(0, 2) == EggFx.CRACK_SEGMENTS_MAX, "the last day shows full cracks")
	_check(
		EggFx.crack_count(1, 2) > 0 and EggFx.crack_count(1, 2) < EggFx.CRACK_SEGMENTS_MAX,
		"cracks grow partway through incubation"
	)
	_check(EggFx.crack_points(Vector2.ZERO, 6.0, 8.0, 0).is_empty(), "no cracks draw no line")
	_check(
		EggFx.crack_points(Vector2.ZERO, 6.0, 8.0, EggFx.CRACK_SEGMENTS_MAX).size() == 5,
		"full cracks are a bounded five-point zigzag"
	)

	# 3. About-to-hatch ring pulses inside valid alpha bounds without hatching.
	var glow_lo: float = 1.0
	var glow_hi: float = 0.0
	for index in 24:
		var alpha: float = EggFx.ready_glow_alpha(
			float(index) / 24.0 * EggFx.READY_PULSE_PERIOD
		)
		glow_lo = minf(glow_lo, alpha)
		glow_hi = maxf(glow_hi, alpha)
	_check(glow_lo >= 0.0 and glow_hi <= 1.0 and glow_hi > glow_lo, "ready ring pulses within 0..1")

	# 4. Destroyed-egg caption fades up and rises.
	_check(is_zero_approx(EggFx.no_hatch_alpha(0.0)), "NO HATCH starts transparent")
	_check(is_equal_approx(EggFx.no_hatch_alpha(0.5), 1.0), "NO HATCH holds opaque mid-life")
	_check(is_zero_approx(EggFx.no_hatch_alpha(1.0)), "NO HATCH fades out")
	_check(EggFx.no_hatch_offset(1.0).y < EggFx.no_hatch_offset(0.0).y, "NO HATCH rises")


func _check_pure_raid_fx() -> void:
	# 5. Attacks are registry-driven: every archetype has one row with a boss
	# override, so a new variation never needs a second parallel table.
	_check(RaidFx.ATTACK_STYLES.size() == 5, "all five archetypes have an attack style")
	for def_id in ["h1", "h2", "h3", "h4", "h5"]:
		var key: String = str(def_id)
		var row: Dictionary = RaidFx.ATTACK_STYLES[key]
		_check(
			row.has("boss_color") and row.has("boss_sparks"),
			"boss variants are overrides on the base registry row"
		)
		var shape: String = RaidFx.attack_shape(key)
		_check(shape in ["slash", "bolt", "sparkle", "thud"], "style %s uses a shared primitive" % key)
		_check(RaidFx.attack_shape(key, true) == shape, "a boss keeps its archetype's primitive")
		_check(
			RaidFx.attack_style(key, true)["color"] != RaidFx.attack_style(key)["color"],
			"the boss row tints the same primitive"
		)
	var base_points: PackedVector2Array = RaidFx.attack_points(
		"h1", Vector2.ZERO, Vector2(20.0, 0.0), 0.5
	)
	var unknown_points: PackedVector2Array = RaidFx.attack_points(
		"unknown", Vector2.ZERO, Vector2(20.0, 0.0), 0.5
	)
	_check(unknown_points.size() == base_points.size(), "unknown heroes fall back to the default style")
	_check(
		RaidFx.attack_points("h2", Vector2.ZERO, Vector2(20.0, 0.0), 0.5, true).size()
			== RaidFx.attack_points("h2", Vector2.ZERO, Vector2(20.0, 0.0), 0.5).size(),
		"a boss uses the same point count as its archetype"
	)
	_check(is_zero_approx(RaidFx.attack_alpha(0.0)), "attack arcs fade in")
	_check(is_equal_approx(RaidFx.attack_alpha(0.5), 1.0), "attack arcs peak mid-life")
	_check(is_zero_approx(RaidFx.attack_alpha(1.0)), "attack arcs fade out")

	# 6. Reticle brackets are four symmetric corner pairs around the target.
	var corners: Array[Vector2] = RaidFx.reticle_corners(Vector2(100.0, 80.0), 6.0)
	_check(corners.size() == 16, "the reticle has four two-arm corners")
	var sum: Vector2 = Vector2.ZERO
	for point in corners:
		sum += point
	_check(
		(sum / float(corners.size())).distance_to(Vector2(100.0, 80.0)) < 0.001,
		"reticle brackets stay centred on the defender"
	)

	# 7. Boss entrance envelope slams past full and settles.
	_check(is_equal_approx(RaidFx.boss_entry_progress(0.0), 0.0), "boss entry starts at zero")
	_check(is_equal_approx(RaidFx.boss_entry_progress(99.0), 1.0), "boss entry clamps to one")
	_check(RaidFx.boss_nameplate_scale(0.0) < 1.0, "the nameplate starts narrow")
	_check(
		RaidFx.boss_nameplate_scale(RaidFx.BOSS_ENTRANCE_SECONDS * 0.15) > 1.0,
		"the nameplate overshoots before settling"
	)
	_check(
		is_equal_approx(
			RaidFx.boss_nameplate_scale(RaidFx.BOSS_ENTRANCE_SECONDS), 1.0
		),
		"the nameplate settles at full size"
	)
	_check(is_zero_approx(RaidFx.boss_nameplate_alpha(0.0)), "the nameplate fades in")
	_check(
		is_equal_approx(
			RaidFx.boss_nameplate_alpha(RaidFx.BOSS_ENTRANCE_SECONDS), 1.0
		),
		"the nameplate is opaque after the slam"
	)
	var aura_lo: float = 1.0
	var aura_hi: float = 0.0
	for index in 24:
		var alpha: float = RaidFx.boss_aura_alpha(float(index) * 0.11)
		aura_lo = minf(aura_lo, alpha)
		aura_hi = maxf(aura_hi, alpha)
	_check(aura_lo >= 0.0 and aura_hi <= 1.0 and aura_hi > aura_lo, "boss aura pulses within 0..1")

	# 8. Death and coin particles are deterministic and bounded.
	_check(is_equal_approx(RaidFx.particle_seed(0), 0.0), "particle seeds start at zero")
	_check(is_equal_approx(RaidFx.particle_seed(4), RaidFx.particle_seed(4)), "seeds replay identically")
	_check(
		is_equal_approx(RaidFx.particle_seed(4), ResultsFx.particle_seed(4)),
		"raid and results particles share one deterministic seed"
	)

	# 8b. Shared pure envelopes and hit feedback delegate to one implementation.
	_check(is_equal_approx(FxMath.pulse_alpha(0.5), RaidFx.attack_alpha(0.5)), "arcs use the shared pulse")
	_check(is_equal_approx(FxMath.pulse_alpha(0.5), EggFx.no_hatch_alpha(0.5)), "NO HATCH uses the shared pulse")
	_check(is_zero_approx(FxMath.loop_progress(-1.0, 2.0)), "loop progress clamps negative time")
	_check(FxMath.back_overshoot(0.5) > 1.0, "the shared back envelope still overshoots")
	var hit: Dictionary = HitFx.new_hit()
	_check(is_equal_approx(HitFx.flash_alpha(hit), 1.0), "a fresh hit flashes fully")
	_check(HitFx.scale(hit) > 1.0, "a fresh hit punches above rest scale")
	var store: Dictionary = {1: hit}
	_check(HitFx.decay_hits(store, 1.0) and store.is_empty(), "a full decay clears the shared hit store")
	_check(
		RaidFx.death_point(3, 1.0, "hero").length()
			> RaidFx.death_point(3, 0.0, "hero").length(),
		"death specks radiate outward"
	)
	_check(is_equal_approx(RaidFx.death_alpha(0.0), 1.0), "death puffs start opaque")
	_check(is_zero_approx(RaidFx.death_alpha(1.0)), "death puffs fade out")
	_check(
		RaidFx.coin_burst_point(2, 1.0).y < RaidFx.coin_burst_point(2, 0.0).y,
		"death coins arc upward"
	)
	_check(is_zero_approx(RaidFx.coin_burst_alpha(0.0)), "coin specks fade in")
	_check(is_zero_approx(RaidFx.coin_burst_alpha(1.0)), "coin specks fade out")


func _check_vfx_layer() -> void:
	# 9. Each cue spawns a transient effect that can be advanced on its clock.
	var layer := VfxLayer.new()
	root.add_child(layer)
	layer.spawn_no_hatch_flash(Rect2(0.0, 0.0, 32.0, 32.0))
	_check(layer.no_hatch_flash_count() == 1, "a destroyed egg spawns one NO HATCH flash")
	var flash: Node = _find_last_with(layer, "room_rect")
	if flash != null:
		flash.set_progress(0.5)
		_check(is_equal_approx(flash.get("progress"), 0.5), "NO HATCH follows its clock")

	var arcs_before: int = layer.attack_arc_count()
	layer.spawn_attack_arc(Vector2.ZERO, Vector2(12.0, 0.0), "h3", false)
	layer.spawn_attack_arc(Vector2.ZERO, Vector2(12.0, 0.0), "h2", true)
	_check(layer.attack_arc_count() == arcs_before + 2, "each hero attack spawns one arc")
	var arcs: Array[Node] = _all_with(layer, "def_id")
	_check(arcs.size() == 2, "both arcs are inspectable")
	if arcs.size() == 2:
		_check(str(arcs[0].get("def_id")) == "h3" and not arcs[0].get("is_boss"), "ordinary arc keeps its archetype")
		_check(str(arcs[1].get("def_id")) == "h2" and arcs[1].get("is_boss"), "boss arc carries the boss flag")

	var effects_before: int = layer.effect_count()
	var coins_before: int = layer.coin_burst_count()
	layer.spawn_death_puff(Vector2(20.0, 20.0), "monster")
	_check(layer.effect_count() > effects_before, "a monster down spawns a death puff")
	_check(layer.coin_burst_count() == coins_before, "monster deaths do not spray coins")
	layer.spawn_death_puff(Vector2(20.0, 20.0), "hero")
	_check(layer.coin_burst_count() == coins_before + 1, "hero deaths add a coin spray")
	layer.queue_free()


func _check_scene_wiring(
	state, dungeon, bus: Node, scene_vfx, raid_view, unit_view
) -> void:
	# 10. Boss entries come only from a real boss wave and reset each raid.
	_check(bus.has_signal("hero_attacked"), "EventBus carries the hero attack fact")
	state.new_run(31)
	_check(state.start_raid(), "a level-1 raid starts for the view checks")
	_check(raid_view.boss_entry_count() == 0, "an ordinary wave records no boss")
	_check(is_zero_approx(raid_view.raid_clock()), "the raid clock resets on wave spawn")

	state.new_run(31)
	state.run.level = 5
	_check(state.start_raid(), "the level-5 boss raid starts")
	_check(raid_view.boss_entry_count() == 1, "a boss wave records its entry")
	raid_view._process(0.25)
	_check(raid_view.raid_clock() > 0.0, "the raid clock advances during RAID")

	state.new_run(31)
	_check(state.start_raid(), "a fresh non-boss wave starts")
	_check(raid_view.boss_entry_count() == 0, "a new wave clears stale boss entries")
	raid_view._process(10.0)
	_check(raid_view.raid_clock() > 0.0, "the clock keeps advancing while RAID is live")

	# 11. RaidSim's attack fact is re-emitted by GameState for the views.
	var forwarded: Array = []
	var callback := func(hero_id: int, room_id: int, def_id: String, is_boss: bool) -> void:
		forwarded.append([hero_id, room_id, def_id, is_boss])
	bus.hero_attacked.connect(callback)
	state.raid.emit_signal("hero_attacked", 7, 1, "h3", true)
	_check(forwarded.size() == 1, "GameState re-emits the raid attack fact")
	if not forwarded.is_empty():
		_check(
			forwarded[0] == [7, 1, "h3", true],
			"the attack fact keeps its hero, room, archetype, and boss flag"
		)
	bus.hero_attacked.disconnect(callback)

	# 12. Bus facts spawn only visuals: the run rules stay byte-for-byte equal.
	var gold_before: int = state.run.gold
	var level_before: int = state.run.level
	var phase_before: int = state.phase
	var arcs_before: int = scene_vfx.attack_arc_count()
	bus.emit_signal("hero_attacked", 7, 1, "h3", true)
	_check(scene_vfx.attack_arc_count() == arcs_before + 1, "a hero attack spawns one arc")
	var coins_before: int = scene_vfx.coin_burst_count()
	bus.emit_signal("hero_downed", 7, 1)
	_check(scene_vfx.coin_burst_count() == coins_before + 1, "a hero down sprays death coins")
	var coins_after_hero: int = scene_vfx.coin_burst_count()
	bus.emit_signal("unit_downed", 999, 1)
	_check(scene_vfx.coin_burst_count() == coins_after_hero, "a monster down adds no coins")
	var flashes_before: int = scene_vfx.no_hatch_flash_count()
	bus.emit_signal("egg_destroyed", 1, 1)
	_check(scene_vfx.no_hatch_flash_count() == flashes_before + 1, "a smashed egg flashes NO HATCH")
	_check(state.run.gold == gold_before, "raid VFX never touch the Hoard")
	_check(state.run.level == level_before, "raid VFX never advance the level")
	_check(state.phase == phase_before, "raid VFX never change the phase")

	# 13. Reticle anchoring uses UnitView's token layout, with a safe fallback.
	_check(unit_view.defender_position(999999, "monster") == Vector2.ZERO, "unknown defenders have no anchor")
	_check(unit_view.defender_position(999999, "egg") == Vector2.ZERO, "unknown eggs have no anchor")
	_check(
		unit_view.call("target_kind_string", HeroState.TargetKind.EGG) == "egg",
		"target kinds map once for every view"
	)

	# 14. VFX origins share the drawn hero anchor and hero-target fallback.
	var hero = state.raid.heroes[0]
	if hero != null:
		var anchored: Vector2 = raid_view.call("hero_world_position", hero)
		_check(anchored != hero.position_px, "the view applies the hero stagger offset")
		_check(
			dungeon.call("_hero_world_position", hero.id, hero.room_id) == anchored,
			"controller VFX originate at the drawn hero, not its raw sim point"
		)
	var target_hero := HeroState.new()
	target_hero.target_kind = HeroState.TargetKind.MONSTER
	target_hero.target_unit_id = 999999
	var room_center: Vector2 = state.graph.room_center_px(1)
	_check(unit_view.hero_target_position(target_hero, 1) == room_center, "missing defenders fall back to the room centre")
	_check(
		dungeon.call("_hero_target_position", target_hero.id, 1) == room_center,
		"controller target VFX use the same shared fallback"
	)
	dungeon.set_process(true)


func _all_with(layer: Node, property: String) -> Array[Node]:
	var found: Array[Node] = []
	for child in layer.get_children():
		if child.get(property) != null:
			found.append(child)
	return found


func _find_last_with(layer: Node, property: String) -> Node:
	var found: Array[Node] = _all_with(layer, property)
	return found[-1] if not found.is_empty() else null
