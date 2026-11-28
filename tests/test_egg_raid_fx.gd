extends TestBase

## Headless checks for the egg and raid presentation cues: shell shimmer/cracks/
## about-to-hatch ring, NO HATCH flash, target reticle, archetype attack arcs,
## boss entrance, death puff/coins, elite outlines, entrance portals, loot
## afterimages, regen popups, route pulse, and bat trail/flutter. Every cue is
## driven from a bus fact or a view clock — no sim, gold, build, phase, or egg
## lifecycle rule may change.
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
	_check(not raid_view.hero_routes_visible, "hero routes are hidden by default")
	raid_view.hero_routes_visible = true
	_check(raid_view.hero_routes_visible, "hero routes can be enabled explicitly")
	raid_view.hero_routes_visible = false

	_check_pure_egg_fx()
	_check_pure_raid_fx()
	_check_pure_raid_cues()
	_check_layout_spacing(raid_view, unit_view, state)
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
	_check(is_equal_approx(FxMath.particle_seed(0), 0.0), "particle seeds start at zero")
	_check(
		is_equal_approx(FxMath.particle_seed(4), FxMath.particle_seed(4)),
		"seeds replay identically"
	)
	_check(RaidFx.death_point(1, 0.0, "hero") == Vector2.ZERO, "death specks start at the hit")

	# 8b. Shared pure envelopes and hit feedback delegate to one implementation.
	_check(is_equal_approx(FxMath.pulse_alpha(0.5), RaidFx.attack_alpha(0.5)), "arcs use the shared pulse")
	_check(is_equal_approx(FxMath.pulse_alpha(0.5), EggFx.no_hatch_alpha(0.5)), "NO HATCH uses the shared pulse")
	_check(is_zero_approx(FxMath.loop_progress(-1.0, 2.0)), "loop progress clamps negative time")
	_check(is_equal_approx(FxMath.fade_alpha(0.25), 0.75), "one fade envelope serves every cue")
	_check(
		is_equal_approx(FxMath.ring_radius(0.0, 4.0, 20.0), 4.0)
			and is_equal_approx(FxMath.ring_radius(1.0, 4.0, 20.0), 20.0),
		"one ring curve bounds BUILD and RAID rings"
	)
	_check(
		is_equal_approx(
			RaidFx.raid_ring_radius(0.5, 4.0, 20.0), FxMath.ring_radius(0.5, 4.0, 20.0)
		),
		"raid rings delegate to the shared curve"
	)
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


func _check_pure_raid_cues() -> void:
	# Elite rim ember fades in/out on a slow loop and drifts upward.
	_check(is_zero_approx(RaidFx.elite_ember_alpha(0.0)), "the elite ember fades in")
	_check(
		is_equal_approx(
			RaidFx.elite_ember_alpha(RaidFx.ELITE_EMBER_PERIOD * 0.5), 1.0
		),
		"the elite ember peaks mid-loop"
	)
	_check(
		is_equal_approx(
			RaidFx.elite_ember_alpha(RaidFx.ELITE_EMBER_PERIOD), 0.0
		),
		"the elite ember wraps invisibly"
	)
	_check(
		RaidFx.elite_ember_offset(0.35, 1) != RaidFx.elite_ember_offset(0.35, 2),
		"the ember position is seeded per hero"
	)
	_check(
		RaidFx.elite_ember_offset(RaidFx.ELITE_EMBER_PERIOD * 0.75, 1).y
			< RaidFx.elite_ember_offset(0.0, 1).y,
		"the ember drifts upward around the rim"
	)

	# Entrance portal blooms from a small ring to a large one and fades out.
	_check(
		is_equal_approx(RaidFx.spawn_portal_radius(0.0), RaidFx.SPAWN_PORTAL_MIN_RADIUS)
			and is_equal_approx(RaidFx.spawn_portal_radius(1.0), RaidFx.SPAWN_PORTAL_MAX_RADIUS),
		"the spawn portal blooms outward"
	)
	_check(
		is_zero_approx(RaidFx.spawn_portal_alpha(0.0))
			and is_zero_approx(RaidFx.spawn_portal_alpha(1.0))
			and RaidFx.spawn_portal_alpha(0.5) > 0.0,
		"the spawn portal fades in and out"
	)

	# Loot afterimage expands, rises, and vanishes on the instant teleport-out.
	_check(
		RaidFx.loot_afterimage_radius(1.0) > RaidFx.loot_afterimage_radius(0.0),
		"the loot afterimage expands"
	)
	_check(
		is_equal_approx(RaidFx.loot_afterimage_alpha(0.0), 1.0)
			and is_zero_approx(RaidFx.loot_afterimage_alpha(1.0)),
		"the loot afterimage fades to nothing"
	)
	_check(
		RaidFx.loot_afterimage_offset(1.0).y < RaidFx.loot_afterimage_offset(0.0).y,
		"the loot afterimage rises"
	)

	# Regen pulse breathes once and stays bounded under the token.
	_check(
		is_zero_approx(RaidFx.regen_pulse_alpha(0.0))
			and is_zero_approx(RaidFx.regen_pulse_alpha(1.0))
			and RaidFx.regen_pulse_alpha(0.5) > 0.0,
		"the regen pulse fades in and out"
	)
	_check(
		RaidFx.regen_pulse_radius(1.0) > RaidFx.regen_pulse_radius(0.0)
			and is_equal_approx(RaidFx.regen_pulse_radius(1.0), RaidFx.REGEN_PULSE_MAX_RADIUS),
		"the regen pulse stays inside its bounded radius"
	)

	# Live routes are intentionally subtle (and off by default); their glow only
	# breathes on the view clock with a per-hero phase offset when enabled.
	var route_dim: float = RaidFx.route_pulse_alpha(0.0, 1)
	var route_bright: float = RaidFx.route_pulse_alpha(RaidFx.ROUTE_PULSE_PERIOD * 0.5, 1)
	_check(route_dim >= 0.0 and route_bright <= 0.05, "route glow stays bounded")
	_check(route_bright > route_dim, "a living route brightens as it pulses")
	_check(
		not is_equal_approx(route_dim, RaidFx.route_pulse_alpha(0.0, 2)),
		"hero ids offset the route pulse phase"
	)
	var bait_dim: float = RaidFx.bait_shimmer_alpha(0.0, 1)
	_check(bait_dim >= 0.25 and bait_dim <= 0.95, "bait shimmer stays bounded")
	_check(
		not is_equal_approx(bait_dim, RaidFx.bait_shimmer_alpha(0.0, 2)),
		"baited segments shimmer out of phase with other routes"
	)

	# Bat trail chevrons trail the flight direction and fade toward the tail.
	var strokes: Array[PackedVector2Array] = RaidFx.bat_streak_points(
		Vector2(20.0, 10.0), Vector2.RIGHT
	)
	_check(strokes.size() == RaidFx.BAT_STREAKS, "a flying bat leaves three chevrons")
	if strokes.size() == RaidFx.BAT_STREAKS:
		_check(
			strokes[0][1].x < 20.0 and strokes[-1][1].x < strokes[0][1].x,
			"bat chevrons trail behind the token and recede"
		)
		_check(
			strokes[0][0].y < strokes[0][2].y
				and is_equal_approx(strokes[0][0].x, strokes[0][2].x),
			"each bat chevron has a vertical wing spread"
		)
	var flutter_peak_t: float = RaidFx.BAT_FLUTTER_PERIOD * 0.5
	var flutter_landed: float = RaidFx.bat_flutter_alpha(flutter_peak_t, 1.0, 0)
	var flutter_idle: float = RaidFx.bat_flutter_alpha(flutter_peak_t, 0.0, 0)
	_check(flutter_landed > flutter_idle and flutter_landed <= 1.0, "a landed bat flutters harder")
	_check(
		RaidFx.bat_flutter_radius(flutter_peak_t, 1.0, 0)
			> RaidFx.bat_flutter_radius(flutter_peak_t, 0.0, 0)
			and is_equal_approx(
				RaidFx.bat_flutter_radius(flutter_peak_t, 1.0, 0),
				RaidFx.BAT_FLUTTER_MAX_RADIUS
			),
		"the flutter ring opens wider right after landing"
	)


func _check_layout_spacing(raid_view, unit_view, state) -> void:
	# 9a. Heroes and defenders use view-only rows with ~20px of clear air. The
	# formation math is pure so the spacing cannot drift from the drawn anchors.
	# Constants are read from the live scripts: naming the view classes here would
	# load them before the autoloads in a headless --script run.
	var hero_consts: Dictionary = raid_view.get_script().get_script_constant_map()
	var unit_consts: Dictionary = unit_view.get_script().get_script_constant_map()
	var spacing_x: float = float(hero_consts.get("HERO_FORMATION_SPACING_X", 0.0))
	var spacing_y: float = float(hero_consts.get("HERO_FORMATION_SPACING_Y", 0.0))
	var hero_radius: float = float(hero_consts.get("HERO_RADIUS", 0.0))
	var label_size: int = int(hero_consts.get("LABEL_SIZE", 0))
	var label_rise: float = float(hero_consts.get("HERO_LABEL_RISE", 0.0))
	_check(int(hero_consts.get("HERO_FORMATION_COLUMNS", -1)) == 3, "heroes use three columns")
	var slot0: Vector2 = raid_view.call("hero_formation_offset", 0)
	var slot1: Vector2 = raid_view.call("hero_formation_offset", 1)
	var slot2: Vector2 = raid_view.call("hero_formation_offset", 2)
	var slot3: Vector2 = raid_view.call("hero_formation_offset", 3)
	var slot6: Vector2 = raid_view.call("hero_formation_offset", 6)
	_check(
		is_equal_approx(slot1.x - slot0.x, spacing_x)
		and is_equal_approx(slot2.x - slot1.x, spacing_x)
		and is_equal_approx(slot3.x, slot0.x),
		"adjacent hero columns use the full spacing and wrap after three"
	)
	_check(
		is_equal_approx(slot3.y - slot0.y, spacing_y),
		"hero rows use the full spacing"
	)
	_check(slot0.y < 0.0 and is_zero_approx(slot6.y), "seven heroes stay above the defender row")

	# The wider stagger tapers off inside corridor gaps so heroes stay on the
	# narrow connector art while moving between rooms.
	var room_center: Vector2 = state.graph.room_center_px(1)
	var corridor_center: Vector2 = state.graph.edge_rect_px(0, 1).get_center()
	_check(
		is_equal_approx(float(raid_view.call("hero_formation_weight", room_center, state.graph)), 1.0),
		"the full stagger applies at a room centre"
	)
	_check(
		is_zero_approx(float(raid_view.call("hero_formation_weight", corridor_center, state.graph))),
		"the stagger vanishes in a corridor gap"
	)
	var corridor_hero := HeroState.new()
	corridor_hero.id = 1
	corridor_hero.position_px = corridor_center
	_check(
		raid_view.hero_world_position(corridor_hero) == corridor_center,
		"heroes in transit stay on the corridor centre"
	)
	corridor_hero.position_px = room_center
	_check(
		raid_view.hero_world_position(corridor_hero) != room_center,
		"heroes regain their spacing once inside a room"
	)

	# Corridors used to collapse every hero onto one point. Rank 0 leads; each
	# later rank trails 25px behind along its own route direction.
	var follow_distance: float = float(hero_consts.get("CORRIDOR_FOLLOW_DISTANCE", 0.0))
	_check(is_equal_approx(follow_distance, 25.0), "the corridor follow distance is 25px")
	_check(
		raid_view.call("corridor_follow_offset", 0, Vector2.RIGHT) == Vector2.ZERO,
		"the corridor leader stays on the sim point"
	)
	_check(
		raid_view.call("corridor_follow_offset", 1, Vector2.RIGHT).is_equal_approx(
			Vector2(-25.0, 0.0)
		),
		"the first follower trails 25px behind"
	)
	_check(
		raid_view.call("corridor_follow_offset", 2, Vector2.RIGHT).is_equal_approx(
			Vector2(-50.0, 0.0)
		),
		"the second follower trails another 25px"
	)
	_check(
		raid_view.call("corridor_follow_offset", 3, Vector2.ZERO) == Vector2.ZERO,
		"no route direction means no trail"
	)
	var trail_dir: Vector2 = (room_center - corridor_center).normalized()
	var trail: Array[Vector2] = []
	for hero_id in [1, 2, 3]:
		var follower := HeroState.new()
		follower.id = int(hero_id)
		follower.position_px = corridor_center
		follower.route = [0, 1]
		follower.route_index = 0
		trail.append(raid_view.hero_world_position(follower))
	_check(
		trail[0].is_equal_approx(corridor_center),
		"the party leader still sits on the corridor centre"
	)
	_check(
		trail[1].is_equal_approx(trail[0] - trail_dir * follow_distance),
		"the first follower keeps a 25px gap behind the leader"
	)
	_check(
		trail[2].is_equal_approx(trail[1] - trail_dir * follow_distance),
		"the second follower keeps a 25px gap behind the first"
	)

	# Full names stay at the original inline offset; only the token formation and
	# defender row spacing were widened.
	var hero_label_bottom: float = slot6.y - hero_radius - label_rise + float(label_size)
	var defender_hp_top: float = (
		float(unit_consts.get("TOKEN_OFFSET_Y", 0.0))
		- float(unit_consts.get("TOKEN_RADIUS", 0.0))
		- float(unit_consts.get("HP_OFFSET_Y", 0.0))
	)
	_check(
		defender_hp_top - hero_label_bottom >= 18.0,
		"hero labels clear the defender HP bars by about 20px"
	)
	_check(
		float(unit_consts.get("ROAM_OFFSET_Y", 99.0))
			< float(unit_consts.get("TOKEN_OFFSET_Y", 0.0)),
		"bats in flight stay on the corridor rather than the defender row"
	)

	# Four settled defenders keep the same ~20px gap between their HP bars.
	var defender_spacing: float = float(unit_view.call("defender_center_spacing"))
	var hp_width: float = float(unit_consts.get("HP_WIDTH", 0.0))
	_check(is_equal_approx(defender_spacing, 36.0), "defenders use 36px centre spacing")
	_check(defender_spacing - hp_width >= 18.0, "defender HP bars keep about 20px of clear air")
	var room_half_width: float = float(state.graph.room_rect_px(1).size.x) * 0.5
	_check(
		defender_spacing * 1.5 + hp_width * 0.5 <= room_half_width,
		"four defenders still fit inside a room"
	)


func _check_vfx_layer() -> void:
	# 9. Each cue spawns a transient effect that can be advanced on its clock.
	var layer := VfxLayer.new()
	root.add_child(layer)
	layer.spawn_no_hatch_flash(Rect2(0.0, 0.0, 32.0, 32.0))
	_check(layer.effect_count("no_hatch") == 1, "a destroyed egg spawns one NO HATCH flash")
	var flash: Node = _find_last_with(layer, "room_rect")
	if flash != null:
		flash.set_progress(0.5)
		_check(is_equal_approx(flash.get("progress"), 0.5), "NO HATCH follows its clock")

	var arcs_before: int = layer.effect_count("attack_arc")
	layer.spawn_attack_arc(Vector2.ZERO, Vector2(12.0, 0.0), "h3", false)
	layer.spawn_attack_arc(Vector2.ZERO, Vector2(12.0, 0.0), "h2", true)
	_check(layer.effect_count("attack_arc") == arcs_before + 2, "each hero attack spawns one arc")
	var arcs: Array[Node] = _all_with(layer, "def_id")
	_check(arcs.size() == 2, "both arcs are inspectable")
	if arcs.size() == 2:
		_check(str(arcs[0].get("def_id")) == "h3" and not arcs[0].get("is_boss"), "ordinary arc keeps its archetype")
		_check(str(arcs[1].get("def_id")) == "h2" and arcs[1].get("is_boss"), "boss arc carries the boss flag")

	var effects_before: int = layer.effect_count()
	var coins_before: int = layer.effect_count("coin_burst")
	layer.spawn_death_puff(Vector2(20.0, 20.0), "monster")
	_check(layer.effect_count() > effects_before, "a monster down spawns a death puff")
	_check(layer.effect_count("coin_burst") == coins_before, "monster deaths do not spray coins")
	layer.spawn_death_puff(Vector2(20.0, 20.0), "hero")
	_check(layer.effect_count("coin_burst") == coins_before + 1, "hero deaths add a coin spray")

	# 9b. The three raid ring cues share one primitive but stay countable.
	layer.spawn_entrance_portal(Vector2.ZERO)
	layer.spawn_loot_afterimage(Vector2.ZERO)
	layer.spawn_regen(Vector2.ZERO, 0)
	_check(layer.effect_count("world_ring", "spawn") == 1, "a spawned hero gets one entrance portal")
	_check(layer.effect_count("world_ring", "loot") == 1, "a theft leaves one afterimage")
	_check(layer.effect_count("world_ring", "regen") == 0, "a zero regen tick spawns nothing")
	layer.spawn_regen(Vector2.ZERO, 3)
	_check(layer.effect_count("world_ring", "regen") == 1, "a real regen tick gets one pulse")
	var rings: Array[Node] = _all_with(layer, "style")
	_check(rings.size() == 3, "all three ring cues are inspectable")
	if not rings.is_empty():
		rings[-1].set_progress(0.5)
		_check(is_equal_approx(rings[-1].get("progress"), 0.5), "ring cues follow their clock")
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
	var arcs_before: int = scene_vfx.effect_count("attack_arc")
	bus.emit_signal("hero_attacked", 7, 1, "h3", true)
	_check(scene_vfx.effect_count("attack_arc") == arcs_before + 1, "a hero attack spawns one arc")
	var coins_before: int = scene_vfx.effect_count("coin_burst")
	bus.emit_signal("hero_downed", 7, 1)
	_check(scene_vfx.effect_count("coin_burst") == coins_before + 1, "a hero down sprays death coins")
	var coins_after_hero: int = scene_vfx.effect_count("coin_burst")
	bus.emit_signal("unit_downed", 999, 1)
	_check(scene_vfx.effect_count("coin_burst") == coins_after_hero, "a monster down adds no coins")
	var flashes_before: int = scene_vfx.effect_count("no_hatch")
	bus.emit_signal("egg_destroyed", 1, 1)
	_check(scene_vfx.effect_count("no_hatch") == flashes_before + 1, "a smashed egg flashes NO HATCH")
	_check(state.run.gold == gold_before, "raid VFX never touch the Hoard")
	_check(state.run.level == level_before, "raid VFX never advance the level")
	_check(state.phase == phase_before, "raid VFX never change the phase")

	# 12b. Elite outline state comes from read-only hero flags on wave spawn.
	if not state.raid.heroes.is_empty() and state.raid.heroes[0] != null:
		var elite_hero = state.raid.heroes[0]
		elite_hero.elite = true
		raid_view._on_wave_spawned(state.raid.heroes.size())
		_check(raid_view.elite_count() == 1, "an elite wave records one outline")
		elite_hero.elite = false
		raid_view._on_wave_spawned(state.raid.heroes.size())
		_check(raid_view.elite_count() == 0, "a later wave clears stale outlines")

	# 12c. Spawn is emitted by GameState; theft and regen are re-emitted by it.
	var forwarded_regen: Array = []
	var regen_callback := func(unit_id: int, room_id: int, amount: int) -> void:
		forwarded_regen.append([unit_id, room_id, amount])
	bus.monster_regenerated.connect(regen_callback)
	state.raid.emit_signal("monster_regenerated", 12, 3, 2)
	_check(forwarded_regen.size() == 1, "GameState re-emits the raid regen fact")
	if not forwarded_regen.is_empty():
		_check(
			forwarded_regen[0] == [12, 3, 2],
			"the regen fact keeps its unit, room, and amount"
		)
	bus.monster_regenerated.disconnect(regen_callback)

	var gold_now: int = state.run.gold
	var level_now: int = state.run.level
	var phase_now: int = state.phase
	var portals_before: int = scene_vfx.effect_count("world_ring", "spawn")
	bus.emit_signal("wave_spawned", state.raid.heroes.size())
	_check(
		scene_vfx.effect_count("world_ring", "spawn") == portals_before + state.raid.heroes.size(),
		"every spawned hero gets one entrance portal"
	)
	var loot_before: int = scene_vfx.effect_count("world_ring", "loot")
	bus.emit_signal("theft_taken", 7, 1, 1)
	_check(scene_vfx.effect_count("world_ring", "loot") == loot_before + 1, "theft leaves one afterimage")
	var regen_before: int = scene_vfx.effect_count("world_ring", "regen")
	bus.emit_signal("monster_regenerated", 1, 1, 3)
	_check(scene_vfx.effect_count("world_ring", "regen") == regen_before + 1, "regen shows one pulse")
	_check(state.run.gold == gold_now, "raid ring cues never touch the Hoard")
	_check(state.run.level == level_now, "raid ring cues never advance the level")
	_check(state.phase == phase_now, "raid ring cues never change the phase")

	# 13. Reticle anchoring uses UnitView's token layout, with a safe fallback.
	_check(unit_view.defender_position(999999, "monster") == Vector2.ZERO, "unknown defenders have no anchor")
	_check(unit_view.defender_position(999999, "egg") == Vector2.ZERO, "unknown eggs have no anchor")
	_check(
		unit_view.call("target_kind_string", HeroState.TargetKind.EGG) == "egg",
		"target kinds map once for every view"
	)

	# 14. VFX origins share the drawn hero anchor and hero-target fallback.
	var anchored_boss := HeroState.boss(HeroState.PEASANT, 5, 1.0, 1.0, "Peasant Boss")
	anchored_boss.position_px = state.graph.room_center_px(1)
	_check(
		raid_view.hero_world_position(anchored_boss) == anchored_boss.position_px,
		"bosses keep the centred nameplate anchor"
	)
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
