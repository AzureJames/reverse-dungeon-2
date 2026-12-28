class_name VfxLayer
extends Node2D

## Transient combat/economy juice: floating labels, rings, arcs, bursts, wipes,
## and motes. The sim never reads this layer; callers hand it a world position or
## room rect and one short-lived effect advances on its own clock. Kept in one
## place so every cue shares the same fonts, cleanup, and timing conventions.

const FONT = preload("res://MedievalSharp-Regular.ttf")
const UI_TEXT := preload("res://scripts/ui/ui_text.gd")
const MAX_LABELS: int = 80

const DAMAGE_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)
const HERO_HIT_COLOR: Color = Color(1.0, 0.42, 0.36, 1.0)
const TRAP_COLOR: Color = Color(1.0, 0.64, 0.24, 1.0)
const ULTIMATE_COLOR: Color = Color(1.0, 0.88, 0.32, 1.0)
const COIN_IN_COLOR: Color = Color(0.55, 0.95, 0.55, 1.0)
const COIN_OUT_COLOR: Color = Color(1.0, 0.52, 0.42, 1.0)
const EGG_SHELL: Color = Color(0.94, 0.89, 0.74, 1.0)

const DAMAGE_SIZE: int = 13
const ULTIMATE_SIZE: int = 16
const COIN_SIZE: int = 14
const DAMAGE_RISE: float = 18.0
const DAMAGE_LIFETIME: float = 0.62
const COIN_FLIGHT: float = 0.5
const COIN_LIFETIME: float = 0.68
const TRAP_FX_LIFETIME: float = 0.5
## BUILD placement dust: a short ring expands and fades where a token lands.
const PLACEMENT_RING_LIFETIME: float = 0.42
const PLACEMENT_RING_MIN_RADIUS: float = 3.0
const PLACEMENT_RING_MAX_RADIUS: float = 17.0
const PLACEMENT_RING_ALPHA: float = 0.75
## BUILD room unlock: a warm bright wipe sweeps the newly opened room.
const ROOM_REVEAL_LIFETIME: float = 0.55
const ROOM_REVEAL_ALPHA: float = 0.6
## BUILD reserve deploy: a dotted arc flies from the reserve card to the room.
const DEPLOY_ARROW_LIFETIME: float = 0.5
const DEPLOY_ARROW_DOTS: int = 10
const DEPLOY_ARROW_LIFT: float = 26.0
const DEPLOY_ARROW_COLOR: Color = Color(1.0, 0.86, 0.36, 1.0)
## The circle tap gets its own stamp before the bar verdict, so the first
## multiplier reads as its own result instead of vanishing into the ring. It sits
## just above the viewport-centre ring/bar, clear of the later verdict stamp.
const CIRCLE_RESULT_SIZE: int = 15
const CIRCLE_RESULT_WIDTH: float = 120.0
const CIRCLE_RESULT_OFFSET: Vector2 = Vector2(-CIRCLE_RESULT_WIDTH * 0.5, -72.0)
const CIRCLE_RESULT_RISE: float = 10.0
const CIRCLE_RESULT_LIFETIME: float = 0.95
## Final verdict uses the same screen-centre anchor, centred by measured text
## width so every medieval verdict, including the long total-multiplier copy,
## lines up.
const VERDICT_RISE: float = 14.0
const VERDICT_OFFSET_Y: float = -26.0
## ULT hit flourish: a style-driven sweeping arc plus a screen-edge vignette.
## Both are transient and driven entirely by UltimateFx data + timing bands.
const ULTIMATE_BURST_LIFETIME: float = 0.55
const ULTIMATE_BURST_RADIUS: float = 20.0
## RESULTS -> BUILD transition: fade embers sit just above the black fade rect
## (layer 100); the VICTORY burst stays in the world canvas with other transients.
const FADE_MOTE_CANVAS_LAYER: int = 101
## Raid cues: archetype-driven attack arcs, death puffs, and celebratory coins.
## All are short-lived and share the capped transient-child budget.
const NO_HATCH_FONT_SIZE: int = 12
## Raid cues on one shared ring primitive: entrance portal, loot afterimage,
## and the passive-regen pulse. All are short-lived and read RaidFx time math.
const SPAWN_PORTAL_COLOR: Color = Color(0.72, 0.92, 1.0, 1.0)
const LOOT_AFTERIMAGE_COLOR: Color = Color(1.0, 0.78, 0.38, 1.0)
const REGEN_COLOR: Color = Color(0.55, 1.0, 0.58, 1.0)
const REGEN_SIZE: int = UI_TEXT.MIN_SIZE
const HERO_AFTERIMAGE_RADIUS: float = 5.0
const REGEN_RISE: float = 14.0
const REGEN_LIFETIME: float = 0.6
## Hero spots a trap: a cyan ring plus a rising SPOTTED label at the glyph.
const TRAP_REVEALED_COLOR: Color = Color(0.48, 0.92, 1.0, 1.0)
const TRAP_REVEALED_SIZE: int = UI_TEXT.MIN_SIZE
const TRAP_REVEALED_RISE: float = 14.0
const TRAP_REVEALED_LIFETIME: float = 0.7
## RESULTS -> BUILD full-HP restore: a green band sweeps each occupied token row.
const RESTORE_SWEEP_LIFETIME: float = 0.5
const RESTORE_SWEEP_HALF_WIDTH: float = 26.0
const RESTORE_SWEEP_HEIGHT: float = 22.0
const RESTORE_SWEEP_COLOR: Color = Color(0.48, 1.0, 0.55, 1.0)

var _fade_mote_layers: Array[Node] = []
var _board_reveal_fx: BoardRevealFx = null


## Shared anchor for the ULT minigame and its result stamps. The y is the visible
## viewport midpoint, so overlays stay pinned to the screen while the RAID camera
## follows heroes or shakes. An optional [param world_x] replaces the x with a
## world-space anchor (the carrier's token), keeping every stamp lined up under
## the ring and bar that hang over that same monster. Converting the visible
## midpoint through the CanvasItem's canvas transform keeps the camera maths in
## one place. Presentation-only.
static func center_local(canvas_item: CanvasItem, world_x: float = NAN) -> Vector2:
	if canvas_item == null or not is_instance_valid(canvas_item):
		return Vector2.ZERO
	var viewport: Viewport = canvas_item.get_viewport()
	if viewport == null:
		return Vector2.ZERO
	var screen_center: Vector2 = viewport.get_visible_rect().get_center()
	var anchor: Vector2 = (
		canvas_item.get_global_transform_with_canvas().affine_inverse() * screen_center
	)
	if not is_nan(world_x):
		# The overlay canvases sit unrotated at the world origin; the inverse
		# global transform keeps the x correct if either node is ever offset.
		var local_origin: Vector2 = (
			canvas_item.get_global_transform().affine_inverse() * Vector2(world_x, 0.0)
		)
		anchor.x = local_origin.x
	return anchor


## Top-left offset that centres a short verdict string on the screen anchor.
static func verdict_offset(text: String, font_size: int) -> Vector2:
	var extent: Vector2 = FONT.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	)
	return Vector2(-extent.x * 0.5, VERDICT_OFFSET_Y)


## Spawns a floating damage number above a world-space hit. `source` selects
## the palette: hero attacks read white, hero damage reads red, traps orange,
## and the ultimate reads gold with a larger face.
func spawn_damage(world_position: Vector2, amount: int, source: String) -> void:
	if amount <= 0:
		return
	var color: Color = DAMAGE_COLOR
	var font_size: int = DAMAGE_SIZE
	var text: String = "-%d" % amount
	match source:
		"monster":
			color = HERO_HIT_COLOR
		"trap":
			color = TRAP_COLOR
		"ultimate":
			color = ULTIMATE_COLOR
			font_size = ULTIMATE_SIZE
			text = "-%d!" % amount
	var label: Label = _make_label(text, color, font_size)
	label.position = world_position + Vector2(randf_range(-6.0, 6.0), -14.0)
	_add_label(label)

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(
		label, "position:y", label.position.y - DAMAGE_RISE, DAMAGE_LIFETIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, DAMAGE_LIFETIME).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


## Pure copy/palette for the circle's own result stamp. It reuses the committed
## band label from RhythmUltimate (e.g. "PERFECT! x2.5" or "TOO LATE") and the
## ring's band colour; its screen-centre placement and short life keep it
## distinct from the later total-multiplier verdict.
static func circle_result_text(band: String) -> String:
	return "%s" % RhythmUltimate.circle_label(band)


static func circle_result_color(band: String) -> Color:
	return UltimateFx.circle_color(band)


## Keeps a result stamp pinned to the ULT anchor while its tween rises. The y
## recomputes from the viewport each frame so a RAID camera pan or shake cannot
## leave the stamp behind, and the x follows the same carrier token as the ring
## and bar. Presentation-only.
func _place_screen_label(
	label: Label, offset: Vector2, rise: float, progress: float,
	world_x: float = NAN
) -> void:
	if not is_instance_valid(label):
		return
	label.position = (
		center_local(self, world_x) + offset
		+ Vector2(0.0, -rise * clampf(progress, 0.0, 1.0))
	)


## Result stamp for the first (circle) tap, held through the parked preview and
## briefly into the bar sweep and anchored over the carrier token. The later bar
## verdict is a separate stamp, so the two multipliers read independently.
## Presentation-only.
func spawn_circle_result(band: String, world_x: float = NAN) -> void:
	var label: Label = _make_label(
		circle_result_text(band), circle_result_color(band), CIRCLE_RESULT_SIZE
	)
	label.name = "CircleResult"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(CIRCLE_RESULT_WIDTH, 24.0)
	label.position = center_local(self, world_x) + CIRCLE_RESULT_OFFSET
	label.scale = Vector2(0.82, 0.82)
	_add_label(label)

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(
		label, "scale", Vector2(1.0, 1.0), 0.12
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(
		func(progress: float) -> void: _place_screen_label(
			label, CIRCLE_RESULT_OFFSET, CIRCLE_RESULT_RISE, progress, world_x
		),
		0.0, 1.0, CIRCLE_RESULT_LIFETIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(
		label, "modulate:a", 0.0, 0.45
	).set_delay(CIRCLE_RESULT_LIFETIME - 0.45).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


## Spawns the one big verdict stamp over the ULT carrier token when the rhythm
## ultimate resolves. Its medieval copy already carries the whole ULT multiplier
## (base x circle x bar), so no second small caption is drawn. Presentation-only:
## the sim has already applied damage and recorded the band.
func spawn_verdict(
	band: String, circle_multiplier: float = 1.0, world_x: float = NAN
) -> void:
	var color: Color = DAMAGE_COLOR
	var font_size: int = 18
	match band:
		"critical":
			color = Color(1.0, 0.45, 0.98, 1.0)
			font_size = 22
		"perfect":
			color = ULTIMATE_COLOR
			font_size = 22
		"good":
			color = TRAP_COLOR
			font_size = 19
		"baseline":
			color = Color(0.92, 0.92, 0.86, 1.0)
			font_size = 16
		"miss":
			color = Color(0.72, 0.72, 0.76, 1.0)
			font_size = 18
		_:
			return
	var text: String = UltimateFx.verdict_text(band, circle_multiplier)
	var label: Label = _make_label(text, color, font_size)
	var offset: Vector2 = verdict_offset(text, font_size)
	label.position = center_local(self, world_x) + offset
	label.scale = Vector2(0.7, 0.7)
	_add_label(label)

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "scale", Vector2(1.15, 1.15), 0.12).set_trans(
		Tween.TRANS_BACK
	).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2(1.0, 1.0), 0.18).set_delay(0.12)
	tween.tween_method(
		func(progress: float) -> void: _place_screen_label(
			label, offset, VERDICT_RISE, progress, world_x
		),
		0.0, 1.0, 0.85
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.85).set_delay(0.15).set_ease(
		Tween.EASE_IN
	)
	tween.chain().tween_callback(label.queue_free)


## Spawns the ULT hit flourish: a monster-styled sweeping arc at the room, a
## band-tinted screen vignette (gold perfect, muted gray miss), and short-lived
## world-space particles. `style_id` is the monster style captured when the window
## charged and `attack` is that carrier's ATK; both only feed presentation data.
## The sim has already applied damage and recorded the band before this is
## called, so nothing here is read by combat, economy, or build rules.
func spawn_ultimate(
	world_position: Vector2, style_id: String, band: String, attack: int = 0
) -> void:
	var recipe: Dictionary = UltimateFx.resolve(null, band, style_id)
	if bool(recipe.get("arc", false)):
		var burst := UltimateBurstFx.new()
		burst.setup(recipe)
		burst.position = world_position
		_add_effect(burst)
		var tween: Tween = create_tween()
		tween.tween_method(
			func(progress: float) -> void: _advance_ultimate_burst(burst, progress),
			0.0, 1.0, ULTIMATE_BURST_LIFETIME
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.chain().tween_callback(func() -> void:
			if is_instance_valid(burst):
				burst.queue_free()
		)
	var particles: Dictionary = UltimateFx.particle_recipe(style_id, band, attack)
	if int(particles["count"]) > 0:
		var glyphs: Array[String] = particles["glyphs"]
		var colors: Array[Color] = particles["colors"]
		_spawn_burst(
			world_position,
			int(particles["count"]),
			glyphs,
			colors,
			int(particles["font_size"]),
			float(particles["min_dist"]),
			float(particles["max_dist"]),
			float(particles["lifetime"]),
			abs(hash("%s|%s|%d" % [style_id, band, attack])),
			"ultimate_particle"
		)
	spawn_ultimate_vignette(band)


## Screen-edge flash for an ultimate resolution. Stays in the world canvas (so
## it renders below the HUD like the other transients); the effect converts its
## screen-space bands to local space on each draw, keeping the frame pinned to
## the viewport even while the raid camera follows heroes.
func spawn_ultimate_vignette(band: String) -> Node:
	var profile: Dictionary = UltimateFx.band_profile(band)
	var fx := UltimateVignetteFx.new()
	fx.setup(profile["vignette"], get_viewport_rect())
	_add_effect(fx)
	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void: _advance_ultimate_vignette(fx, progress),
		0.0, 1.0, UltimateFx.VIGNETTE_SECONDS
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)
	return fx


func _advance_ultimate_burst(fx: UltimateBurstFx, progress: float) -> void:
	if is_instance_valid(fx):
		fx.progress = progress
		fx.queue_redraw()


func _advance_ultimate_vignette(fx: UltimateVignetteFx, progress: float) -> void:
	if is_instance_valid(fx):
		fx.progress = progress
		fx.queue_redraw()


## Fast attack, slow decay for the sweeping arc, so the impact reads instantly.
static func ultimate_alpha(progress: float) -> float:
	var p: float = clampf(progress, 0.0, 1.0)
	if p < 0.12:
		return p / 0.12
	return pow(1.0 - (p - 0.12) / 0.88, 1.5)


## Smooth in/out pulse for the vignette flash.
static func vignette_alpha(progress: float) -> float:
	return FxMath.pulse_alpha(progress)


## Spawns drifting embers for the RESULTS -> BUILD black fade. They live on a
## CanvasLayer just above the fade rect so they stay visible on the black, and
## self-clean after the fade. Presentation only: the fade/cleanup rules live in
## the controller and GameState.
func spawn_fade_motes(seconds: float) -> void:
	var layer := CanvasLayer.new()
	layer.name = "FadeMotes"
	layer.layer = FADE_MOTE_CANVAS_LAYER
	var fx := FadeMotesFx.new()
	var viewport: Viewport = get_viewport()
	fx.setup(viewport.get_visible_rect() if viewport != null else Rect2())
	layer.add_child(fx)
	add_child(layer)
	_fade_mote_layers.append(layer)
	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void: _advance_fade_motes(fx, progress),
		0.0, 1.0, maxf(seconds, 0.1)
	).set_trans(Tween.TRANS_LINEAR)
	tween.chain().tween_callback(func() -> void:
		_fade_mote_layers.erase(layer)
		if is_instance_valid(layer):
			layer.queue_free()
	)


func _advance_fade_motes(fx: FadeMotesFx, progress: float) -> void:
	if is_instance_valid(fx):
		fx.progress = progress
		fx.queue_redraw()


## Drops any in-flight mote layers, e.g. when a fresh run interrupts the fade.
func clear_fade_motes() -> void:
	for layer in _fade_mote_layers.duplicate():
		if is_instance_valid(layer):
			layer.queue_free()
	_fade_mote_layers.clear()


## Spawns the gold VICTORY speck burst from the Hoard on a level-20 win. Stays in
## the world canvas with the other transients, below the HUD.
func spawn_victory_burst(world_position: Vector2) -> void:
	var fx := VictoryBurstFx.new()
	fx.position = world_position
	_add_effect(fx)
	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void: _advance_victory_burst(fx, progress),
		0.0, 1.0, ResultsFx.VICTORY_BURST_SECONDS
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


func _advance_victory_burst(fx: VictoryBurstFx, progress: float) -> void:
	if is_instance_valid(fx):
		fx.progress = progress
		fx.queue_redraw()


## Starts the staggered board reveal. `row_rects` are world-space row bands in
## top-to-bottom order (the controller builds them from DungeonGraph). The whole-
## board fade rect still runs underneath; these shutters add only the stagger.
func begin_board_reveal(row_rects: Array[Rect2]) -> void:
	if _board_reveal_fx == null or not is_instance_valid(_board_reveal_fx):
		_board_reveal_fx = BoardRevealFx.new()
		_board_reveal_fx.z_index = 10
		add_child(_board_reveal_fx)
	_board_reveal_fx.setup(row_rects)
	_board_reveal_fx.visible = true
	_board_reveal_fx.queue_redraw()


func advance_board_reveal(progress: float) -> void:
	if _board_reveal_fx != null and is_instance_valid(_board_reveal_fx):
		_board_reveal_fx.progress = clampf(progress, 0.0, 1.0)
		_board_reveal_fx.queue_redraw()


func clear_board_reveal() -> void:
	if _board_reveal_fx != null and is_instance_valid(_board_reveal_fx):
		_board_reveal_fx.visible = false
		_board_reveal_fx.progress = 1.0
		_board_reveal_fx.queue_redraw()


## Spawns shell fragments and sparkles where an egg hatches into the reserve.
func spawn_egg_hatch(world_position: Vector2) -> void:
	_spawn_burst(
		world_position,
		8,
		["*", "+", "·"],
		[
			EGG_SHELL,
			ULTIMATE_COLOR,
			Color(1.0, 0.98, 0.9, 1.0),
		],
		12,
		14.0,
		28.0,
		0.7
	)


## Spawns dark dust where an egg is destroyed with no hatch or reward.
func spawn_egg_shatter(world_position: Vector2) -> void:
	_spawn_burst(
		world_position,
		7,
		["x", "·", "*"],
		[
			Color(0.38, 0.34, 0.3, 1.0),
			Color(0.22, 0.2, 0.18, 1.0),
			Color(0.55, 0.48, 0.36, 1.0),
		],
		11,
		10.0,
		22.0,
		0.55
	)


## Red room flash + rising NO HATCH caption when an egg is smashed. Pure EggFx
## timing drives both; no refund, hatch, bounty, or build state is touched.
func spawn_no_hatch_flash(room_rect: Rect2) -> void:
	var fx := NoHatchFx.new()
	fx.setup(room_rect)
	_add_effect(fx)
	_advance_with_lifetime(fx, EggFx.NO_HATCH_LIFETIME)


## Archetype-driven attack flourish. `def_id` selects a shared RaidFx style, so
## new heroes are one registry row and never a new animation code path.
func spawn_attack_arc(
	from: Vector2, to: Vector2, def_id: String, is_boss: bool = false
) -> void:
	var fx := AttackArcFx.new()
	fx.setup(from, to, def_id, is_boss)
	_add_effect(fx)
	_advance_with_lifetime(fx, RaidFx.ATTACK_LIFETIME)


## One ranged projectile from an attacker token to its target. The style id is
## the attacker's def id, so the wizard orb and the imp/magician bolts share the
## same draw path. The sim has already applied the hit.
func spawn_ranged_shot(from: Vector2, to: Vector2, style_id: String) -> void:
	var fx := RangedShotFx.new()
	fx.setup(from, to, style_id)
	_add_effect(fx)
	_advance_with_lifetime(fx, RaidFx.RANGED_LIFETIME)


## Hero dissolves into pixels + a small coin spray; monster puffs into dust.
func spawn_death_puff(world_position: Vector2, kind: String) -> void:
	var hero: bool = kind == "hero"
	var glyphs: Array[String] = []
	if hero:
		glyphs = ["·", "+", "*"]
	else:
		glyphs = ["·", "x", "·"]
	var colors: Array[Color] = []
	colors.append(Color(0.92, 0.95, 1.0, 1.0))
	colors.append(COIN_IN_COLOR if hero else Color(0.48, 0.42, 0.34, 1.0))
	colors.append(Color(0.7, 0.78, 0.9, 1.0) if hero else Color(0.32, 0.3, 0.28, 1.0))
	_spawn_burst(
		world_position,
		RaidFx.DEATH_PARTICLES,
		glyphs,
		colors,
		10,
		9.0,
		RaidFx.DEATH_RADIUS,
		RaidFx.DEATH_LIFETIME
	)
	if hero:
		spawn_coin_burst(world_position)


## Purely decorative coin specks on a hero down; gold was already settled by
## the bounty signal, so this never adds or reads currency.
func spawn_coin_burst(world_position: Vector2) -> void:
	var fx := CoinBurstFx.new()
	fx.position = world_position
	_add_effect(fx)
	_advance_with_lifetime(fx, RaidFx.COIN_BURST_LIFETIME)


## Entrance bloom when a wave appears. One ring per hero, at its drawn anchor.
func spawn_entrance_portal(world_position: Vector2) -> void:
	_spawn_world_ring(world_position, "spawn", RaidFx.SPAWN_PORTAL_SECONDS)


## Warm afterimage left where a looting hero teleports out. Purely visual: the
## theft and instant exit were already settled before the bus fact reached here.
func spawn_loot_afterimage(world_position: Vector2) -> void:
	_spawn_world_ring(world_position, "loot", RaidFx.LOOT_AFTERIMAGE_SECONDS)


## Tiny green +N and a soft pulse on each monster's once-per-second regen.
func spawn_regen(world_position: Vector2, amount: int) -> void:
	if amount <= 0:
		return
	_spawn_world_ring(world_position, "regen", RaidFx.REGEN_PULSE_SECONDS)
	var label: Label = _make_label("+%d" % amount, REGEN_COLOR, REGEN_SIZE)
	label.position = world_position + Vector2(0.0, -12.0)
	_add_label(label)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(
		label, "position:y", label.position.y - REGEN_RISE, REGEN_LIFETIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, REGEN_LIFETIME).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


## Cyan ring + SPOTTED callout the moment a hero detects a trap. Presentation
## only; TrapSystem already set `trap.revealed` and steered the hero around it.
func spawn_trap_revealed(world_position: Vector2) -> void:
	var fx := PlacementRingFx.new()
	fx.color = TRAP_REVEALED_COLOR
	fx.position = world_position
	_add_effect(fx)
	_advance_with_lifetime(fx, TRAP_REVEALED_LIFETIME)
	var label: Label = _make_label("SPOTTED", TRAP_REVEALED_COLOR, TRAP_REVEALED_SIZE)
	label.position = world_position + Vector2(0.0, -14.0)
	_add_label(label)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(
		label, "position:y", label.position.y - TRAP_REVEALED_RISE, TRAP_REVEALED_LIFETIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, TRAP_REVEALED_LIFETIME).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


## Pure full-HP restore math: the bright band crosses the token row once and
## fades at both ends, so the sweep wraps invisibly when the effect is freed.
static func restore_sweep_offset(progress: float) -> float:
	return lerpf(
		-RESTORE_SWEEP_HALF_WIDTH, RESTORE_SWEEP_HALF_WIDTH,
		clampf(progress, 0.0, 1.0)
	)


static func restore_sweep_alpha(progress: float) -> float:
	return FxMath.pulse_alpha(progress) * 0.9


## Spawns the green restore sweep after GameState has already restored monster HP.
func spawn_restore_sweep(world_position: Vector2) -> void:
	var fx := RestoreSweepFx.new()
	fx.position = world_position
	_add_effect(fx)
	_advance_with_lifetime(fx, RESTORE_SWEEP_LIFETIME)


func _spawn_world_ring(world_position: Vector2, style: String, lifetime: float) -> void:
	var fx := WorldRingFx.new()
	fx.setup(style)
	fx.position = world_position
	_add_effect(fx)
	_advance_with_lifetime(fx, lifetime)


## Shared tween driver for the short-lived transient draw nodes.
func _advance_with_lifetime(fx: Node, lifetime: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void:
			if is_instance_valid(fx) and fx.has_method("set_progress"):
				fx.set_progress(progress),
		0.0, 1.0, maxf(lifetime, 0.05)
	).set_trans(Tween.TRANS_LINEAR)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


## One read-only counter for every transient cue. Tests name a kind instead of
## reaching into the child list, so adding a cue never needs another wrapper.
## Ring kinds take an optional style: "spawn", "loot", or "regen".
func effect_count(kind: String = "all", style: String = "") -> int:
	var total: int = 0
	for child in get_children():
		match kind:
			"all":
				total += 1
			"attack_arc":
				if child is AttackArcFx:
					total += 1
			"ranged_shot":
				if child is RangedShotFx:
					total += 1
			"no_hatch":
				if child is NoHatchFx:
					total += 1
			"coin_burst":
				if child is CoinBurstFx:
					total += 1
			"world_ring":
				if child is WorldRingFx and (style.is_empty() or str(child.style) == style):
					total += 1
			"restore_sweep":
				if child is RestoreSweepFx:
					total += 1
	return total


## Spawns a trap activation flourish: rising spikes for step/threshold traps,
## blooming fog for vents, and a boulder that drops in then rolls to a corridor
## edge with a dust burst. Driven by the existing `trap_activated` bus event; the
## sim never reads the effect.
func spawn_trap_effect(
	world_position: Vector2, trap_id: String, roll_dir: Vector2 = Vector2.RIGHT
) -> void:
	var fx := TrapFx.new()
	fx.setup(trap_id, roll_dir)
	fx.position = world_position
	_add_effect(fx)

	var lifetime: float = TRAP_FX_LIFETIME
	if trap_id == "boulder":
		lifetime = 0.85
	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void: _advance_trap_fx(fx, progress),
		0.0, 1.0, lifetime
	).set_trans(Tween.TRANS_LINEAR)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


## Pure placement-dust math: the ring grows with an ease-out and fades to
## nothing, so a caller can check the shape without inspecting Canvas calls.
static func placement_ring_radius(progress: float) -> float:
	return FxMath.ring_radius(
		progress, PLACEMENT_RING_MIN_RADIUS, PLACEMENT_RING_MAX_RADIUS
	)


static func placement_ring_alpha(progress: float) -> float:
	return FxMath.fade_alpha(progress) * PLACEMENT_RING_ALPHA


## Spawns the dust ring under a freshly placed token. Presentation only: the
## buy/place has already succeeded before the controller calls this.
func spawn_placement_stamp(world_position: Vector2) -> void:
	var fx := PlacementRingFx.new()
	fx.position = world_position
	_add_effect(fx)
	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void: _advance_placement_ring(fx, progress),
		0.0, 1.0, PLACEMENT_RING_LIFETIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


func _advance_placement_ring(fx: PlacementRingFx, progress: float) -> void:
	if not is_instance_valid(fx):
		return
	fx.progress = progress
	fx.queue_redraw()


## Pure room-reveal math: the wipe grows left-to-right across the room and its
## glow fades after the leading edge passes, so it reads as a bright tile sweep.
static func room_reveal_width(room_width: float, progress: float) -> float:
	var eased: float = 1.0 - pow(1.0 - clampf(progress, 0.0, 1.0), 2.0)
	return room_width * eased


static func room_reveal_alpha(progress: float) -> float:
	return FxMath.pulse_alpha(progress) * ROOM_REVEAL_ALPHA


## Spawns the unlock wipe over a room the corridor purchase just opened.
## Presentation only: the corridor and room were already unlocked by the sim.
func spawn_room_reveal(room_rect: Rect2) -> void:
	if room_rect.size == Vector2.ZERO:
		return
	var fx := RoomRevealFx.new()
	fx.room_rect = room_rect
	_add_effect(fx)
	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void: _advance_room_reveal(fx, progress),
		0.0, 1.0, ROOM_REVEAL_LIFETIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


func _advance_room_reveal(fx: RoomRevealFx, progress: float) -> void:
	if not is_instance_valid(fx):
		return
	fx.progress = progress
	fx.queue_redraw()


## Pure quadratic-arc sampler for the deploy arrow: endpoints fixed, the curve
## lifts above the straight line so the dots read as an arc over the board.
static func deploy_arc_point(start: Vector2, end: Vector2, t: float, lift: float) -> Vector2:
	var p: float = clampf(t, 0.0, 1.0)
	var control: Vector2 = (start + end) * 0.5 + Vector2(0.0, -absf(lift))
	var a: Vector2 = start.lerp(control, p)
	var b: Vector2 = control.lerp(end, p)
	return a.lerp(b, p)


static func deploy_arrow_alpha(progress: float) -> float:
	return FxMath.pulse_alpha(progress)


## Spawns the dotted deploy arc. `screen_start` comes from the HUD reserve card
## (screen space); `world_end` is the room centre (world space). Both are local
## to this layer before drawing, and the sim has already deployed by now.
func spawn_deploy_arrow(screen_start: Vector2, world_end: Vector2) -> void:
	if screen_start == Vector2.ZERO:
		return
	var fx := DeployArrowFx.new()
	fx.start = get_global_transform_with_canvas().affine_inverse() * screen_start
	fx.end = to_local(world_end)
	_add_effect(fx)
	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void: _advance_deploy_arrow(fx, progress),
		0.0, 1.0, DEPLOY_ARROW_LIFETIME
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


func _advance_deploy_arrow(fx: DeployArrowFx, progress: float) -> void:
	if not is_instance_valid(fx):
		return
	fx.progress = progress
	fx.queue_redraw()


func _advance_trap_fx(fx: TrapFx, progress: float) -> void:
	if not is_instance_valid(fx):
		return
	fx.progress = progress
	fx.queue_redraw()


## Spawns a coin readout at the world-space source, then arcs it toward the
## Hoard plate in screen space so gains and losses visibly land in the pool.
## The target may be a Vector2 (fixed screen point) or a Callable returning one;
## the callable form tracks the HUD plate while the raid camera follows heroes.
func spawn_coin(
	world_position: Vector2,
	amount: int,
	positive: bool,
	hoard_position: Variant
) -> void:
	if amount <= 0:
		return
	var label: Label = _make_label(
		("%s%dg" % ["+", amount]) if positive else ("-%dg" % amount),
		COIN_IN_COLOR if positive else COIN_OUT_COLOR,
		COIN_SIZE
	)
	label.position = world_position + Vector2(0.0, -20.0)
	_add_label(label)

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	var start_local: Vector2 = label.position
	if hoard_position is Callable and (hoard_position as Callable).is_valid():
		var screen_provider: Callable = hoard_position
		tween.tween_method(
			func(progress: float) -> void: _move_coin(
				label, start_local, screen_provider, progress
			),
			0.0, 1.0, COIN_FLIGHT
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	else:
		var target_local: Vector2 = (
			get_global_transform_with_canvas().affine_inverse() * Vector2(hoard_position)
		)
		tween.tween_property(label, "position", target_local, COIN_FLIGHT).set_trans(
			Tween.TRANS_QUAD
		).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(label, "scale", Vector2(0.7, 0.7), COIN_FLIGHT)
	tween.tween_property(label, "modulate:a", 0.0, COIN_LIFETIME).set_delay(0.2)
	tween.chain().tween_callback(label.queue_free)


func _move_coin(
	label: Label, start_local: Vector2, screen_provider: Callable, progress: float
) -> void:
	if not is_instance_valid(label):
		return
	var screen: Vector2 = Vector2(screen_provider.call())
	var target_local: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen
	label.position = start_local.lerp(target_local, progress)


func _make_label(text: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", UI_TEXT.clamp_size(font_size))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 1.0))
	label.add_theme_constant_override("outline_size", 3)
	return label


func _spawn_burst(
	world_position: Vector2,
	count: int,
	glyphs: Array[String],
	colors: Array[Color],
	font_size: int,
	min_dist: float,
	max_dist: float,
	lifetime: float,
	seed_index: int = -1,
	meta_key: String = ""
) -> void:
	for i in count:
		var glyph: String = str(glyphs[i % glyphs.size()]) if not glyphs.is_empty() else "*"
		var color: Color = colors[i % colors.size()] if not colors.is_empty() else DAMAGE_COLOR
		var label: Label = _make_label(glyph, color, font_size)
		var angle: float
		var dist: float
		var jitter: Vector2
		if seed_index >= 0:
			# Deterministic presentation: ULT particles replay with the same
			# shape for the same style/band/ATK, while older bursts keep the
			# global RNG path untouched.
			var sample: int = seed_index + i
			angle = (
				FxMath.particle_angle(sample)
				+ (FxMath.particle_seed(sample + 31) - 0.5) * 0.5
			)
			dist = lerpf(min_dist, max_dist, FxMath.particle_seed(sample + 61))
			jitter = Vector2(
				(FxMath.particle_seed(sample + 91) - 0.5) * 6.0,
				(FxMath.particle_seed(sample + 121) - 0.5) * 6.0
			)
		else:
			angle = TAU * float(i) / float(maxi(count, 1)) + randf_range(-0.25, 0.25)
			dist = randf_range(min_dist, max_dist)
			jitter = Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
		var offset := Vector2(cos(angle), sin(angle)) * dist
		label.position = world_position + jitter
		if not meta_key.is_empty():
			label.set_meta(meta_key, true)
			label.set_meta(meta_key + "_color", color)
		label.scale = Vector2(0.7, 0.7)
		_add_label(label)

		var tween: Tween = create_tween()
		tween.set_parallel(true)
		tween.tween_property(label, "position", label.position + offset, lifetime).set_trans(
			Tween.TRANS_CUBIC
		).set_ease(Tween.EASE_OUT)
		tween.tween_property(label, "scale", Vector2(0.25, 0.25), lifetime)
		tween.tween_property(label, "modulate:a", 0.0, lifetime).set_ease(Tween.EASE_IN)
		tween.chain().tween_callback(label.queue_free)


func _add_label(label: Label) -> void:
	_add_effect(label)


## Caps both transient labels and trap effects so a busy raid stays bounded.
func _add_effect(effect: Node) -> void:
	if get_child_count() >= MAX_LABELS:
		var oldest: Node = get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	add_child(effect)


## Red room flash plus a rising NO HATCH caption. Both use EggFx envelopes, so
## headless checks can verify the timing without inspecting draw calls.
class NoHatchFx extends Node2D:
	var room_rect: Rect2 = Rect2()
	var progress: float = 0.0


	func setup(rect: Rect2) -> void:
		room_rect = rect


	func set_progress(value: float) -> void:
		progress = value
		queue_redraw()


	func _draw() -> void:
		var alpha: float = EggFx.no_hatch_alpha(progress)
		if alpha <= 0.0 or room_rect.size == Vector2.ZERO:
			return
		var tint: Color = EggFx.NO_HATCH_COLOR
		tint.a = alpha * 0.32
		draw_rect(room_rect, tint, true)
		tint.a = alpha
		draw_rect(room_rect, tint, false, 2.0)
		var center: Vector2 = room_rect.position + room_rect.size * 0.5
		draw_string(
			FONT,
			center + Vector2(-24.0, -8.0) + EggFx.no_hatch_offset(progress),
			"NO HATCH", HORIZONTAL_ALIGNMENT_CENTER, 48.0,
			NO_HATCH_FONT_SIZE, tint
		)


## One archetype attack flourish. The style registry supplies shape and tint;
## the shared RaidFx helpers supply points and alpha.
class AttackArcFx extends Node2D:
	var from: Vector2 = Vector2.ZERO
	var to: Vector2 = Vector2.ZERO
	var def_id: String = "h1"
	var is_boss: bool = false
	var progress: float = 0.0


	func setup(
		p_from: Vector2, p_to: Vector2, p_def_id: String, p_is_boss: bool = false
	) -> void:
		from = p_from
		to = p_to
		def_id = p_def_id
		is_boss = p_is_boss


	func set_progress(value: float) -> void:
		progress = value
		queue_redraw()


	func _draw() -> void:
		var points: PackedVector2Array = RaidFx.attack_points(
			def_id, from, to, progress, is_boss
		)
		if points.size() < 2:
			return
		var style: Dictionary = RaidFx.attack_style(def_id, is_boss)
		var tint: Color = style["color"]
		tint.a = RaidFx.attack_alpha(progress)
		draw_polyline(points, tint, 1.6 + float(style["sparks"]) * 0.18, true)
		for index in mini(int(style["sparks"]), 5):
			var spark: Vector2 = points[(index * 3) % points.size()]
			draw_circle(spark, 1.4, tint)


## One ranged projectile. The head and trail come from the pure RaidFx helpers;
## this node only turns those points into draw calls.
class RangedShotFx extends Node2D:
	var from: Vector2 = Vector2.ZERO
	var to: Vector2 = Vector2.ZERO
	var style_id: String = ""
	var progress: float = 0.0


	func setup(p_from: Vector2, p_to: Vector2, p_style_id: String) -> void:
		from = p_from
		to = p_to
		style_id = p_style_id


	func set_progress(value: float) -> void:
		progress = value
		queue_redraw()


	func _draw() -> void:
		var style: Dictionary = RaidFx.ranged_style(style_id)
		var tint: Color = RaidFx.ranged_color(style_id)
		tint.a = RaidFx.ranged_alpha(progress)
		if tint.a <= 0.0:
			return
		var head: Vector2 = RaidFx.ranged_head(from, to, progress)
		var trail: PackedVector2Array = RaidFx.ranged_trail(
			from, to, progress, int(style["trail"])
		)
		for index in trail.size():
			var fade: Color = tint
			fade.a *= 1.0 - float(index + 1) / float(trail.size() + 1)
			draw_circle(trail[index], float(style["size"]) * (1.0 - 0.16 * float(index)), fade)
		draw_circle(head, float(style["size"]) + 0.8, tint)
		# A short crossing spark at impact reads as the hit landing.
		var impact_alpha: float = RaidFx.ranged_impact_alpha(progress)
		if impact_alpha > 0.0:
			var impact: Color = tint
			impact.a = impact_alpha
			var radius: float = RaidFx.ranged_impact_radius(progress)
			draw_arc(to, radius, 0.0, TAU, 18, impact, 1.4, true)


## Decorative coin specks on a hero down; no economy state is read.
class CoinBurstFx extends Node2D:
	var progress: float = 0.0


	func set_progress(value: float) -> void:
		progress = value
		queue_redraw()


	func _draw() -> void:
		for index in RaidFx.COIN_PARTICLES:
			var tint: Color = COIN_IN_COLOR
			tint.a = RaidFx.coin_burst_alpha(progress)
			if tint.a <= 0.0:
				continue
			draw_circle(
				RaidFx.coin_burst_point(index, progress), 1.6 + FxMath.particle_seed(index), tint
			)


## One shared world-space ring primitive for the three short raid cues. The
## parent VfxLayer advances `progress`; every shape comes from RaidFx math.
class WorldRingFx extends Node2D:
	var style: String = ""
	var progress: float = 0.0


	func setup(style_id: String) -> void:
		style = style_id


	func set_progress(value: float) -> void:
		progress = value
		queue_redraw()


	func _draw() -> void:
		match style:
			"spawn":
				_draw_spawn()
			"loot":
				_draw_loot()
			"regen":
				_draw_regen()


	func _ring(radius: float, alpha: float, width: float) -> void:
		if alpha <= 0.0:
			return
		var base: Color = SPAWN_PORTAL_COLOR if style == "spawn" else (
			LOOT_AFTERIMAGE_COLOR if style == "loot" else REGEN_COLOR
		)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 28, Color(base.r, base.g, base.b, alpha), width, true)


	func _draw_spawn() -> void:
		var radius: float = RaidFx.spawn_portal_radius(progress)
		var alpha: float = RaidFx.spawn_portal_alpha(progress)
		_ring(radius, alpha, 2.2)
		_ring(radius * 0.66, alpha * 0.45, 1.0)
		for index in 6:
			var point: Vector2 = FxMath.radial_point(
				TAU * float(index) / 6.0 + progress * 0.5, radius
			)
			draw_circle(point, 1.5, Color(SPAWN_PORTAL_COLOR.r, SPAWN_PORTAL_COLOR.g, SPAWN_PORTAL_COLOR.b, alpha))


	func _draw_loot() -> void:
		var radius: float = RaidFx.loot_afterimage_radius(progress)
		var alpha: float = RaidFx.loot_afterimage_alpha(progress)
		var center: Vector2 = RaidFx.loot_afterimage_offset(progress)
		_ring(radius, alpha * 0.8, 1.8)
		# A hollow hero silhouette marks the spot before the instant vanish.
		draw_arc(
			center, VfxLayer.HERO_AFTERIMAGE_RADIUS, 0.0, TAU, 16,
			Color(LOOT_AFTERIMAGE_COLOR.r, LOOT_AFTERIMAGE_COLOR.g, LOOT_AFTERIMAGE_COLOR.b, alpha * 0.6),
			2.0, true
		)


	func _draw_regen() -> void:
		_ring(
			RaidFx.regen_pulse_radius(progress), RaidFx.regen_pulse_alpha(progress), 1.6
		)


## Short-lived Node2D that draws one trap activation flourish in local space.
class TrapFx extends Node2D:
	var trap_id: String = ""
	var kind: String = "spikes"
	var progress: float = 0.0
	var roll_dir: Vector2 = Vector2.RIGHT
	var _tint: Color = Color(1.0, 0.64, 0.24, 1.0)


	func setup(p_trap_id: String, p_roll_dir: Vector2 = Vector2.RIGHT) -> void:
		trap_id = p_trap_id
		roll_dir = p_roll_dir
		if roll_dir.length_squared() <= 0.001:
			roll_dir = Vector2.RIGHT
		else:
			roll_dir = roll_dir.normalized()
		match p_trap_id:
			"choke_vent", "gas_vent":
				kind = "gas"
				_tint = Color(0.62, 0.88, 0.42, 1.0) if p_trap_id == "gas_vent" else Color(0.96, 0.86, 0.30, 1.0)
			"boulder":
				kind = "boulder"
				_tint = Color(0.82, 0.72, 0.52, 1.0)
			_:
				kind = "spikes"
				if p_trap_id == "silent_maw":
					_tint = Color(0.42, 0.16, 0.12, 1.0)
				elif p_trap_id == "mine":
					_tint = Color(1.0, 0.86, 0.28, 1.0)
				else:
					_tint = Color(1.0, 0.64, 0.24, 1.0)
		queue_redraw()


	func _draw() -> void:
		match kind:
			"gas":
				_draw_gas()
			"boulder":
				_draw_boulder()
			_:
				_draw_spikes()


	func _draw_spikes() -> void:
		var count: int = 7 if trap_id == "skullsplitter" else 5
		var height: float = 9.0 + 11.0 * progress
		var alpha: float = 0.85 * (1.0 - progress * 0.65)
		for index in count:
			var angle: float = TAU * float(index) / float(count)
			var direction := Vector2(cos(angle), sin(angle))
			var side := Vector2(-direction.y, direction.x) * 3.2
			var base: Vector2 = direction * 8.0
			var tip: Vector2 = direction * (8.0 + height)
			var left: Vector2 = base - direction * 3.0 + side
			var right: Vector2 = base - direction * 3.0 - side
			draw_colored_polygon(
				PackedVector2Array([tip, left, right]),
				Color(_tint.r, _tint.g, _tint.b, alpha)
			)


	func _draw_gas() -> void:
		var fade: float = 1.0 - progress
		for index in 5:
			var angle: float = TAU * float(index) / 5.0
			var drift: Vector2 = Vector2(cos(angle), sin(angle)) * (4.0 + 9.0 * progress)
			var radius: float = 4.0 + 9.0 * progress
			draw_circle(
				drift, radius, Color(_tint.r, _tint.g, _tint.b, 0.22 * fade)
			)
			draw_circle(
				drift, radius, Color(_tint.r, _tint.g, _tint.b, 0.4 * fade), false, 1.0
			)


	## Boulder: drops in from above the room, rolls toward the corridor edge,
	## then thumps to a stop with dust. Pure presentation driven by the existing
	## trap_activated event; no sim or pathing reads it.
	func _draw_boulder() -> void:
		var p: float = clampf(progress, 0.0, 1.0)
		var fall_t: float = clampf(p / 0.28, 0.0, 1.0)
		var roll_t: float = clampf((p - 0.24) / 0.62, 0.0, 1.0)
		var settle_t: float = clampf((p - 0.86) / 0.14, 0.0, 1.0)
		var fade: float = 1.0 - ease(clampf((p - 0.78) / 0.22, 0.0, 1.0), 1.4)

		# Path: fall from above centre, land, roll to the corridor edge, stop.
		var dir: Vector2 = roll_dir
		var land: Vector2 = -dir * 4.0 + Vector2(0.0, -2.0)
		var start: Vector2 = land + Vector2(-dir.x * 6.0, -56.0)
		var stop: Vector2 = dir * 46.0 + Vector2(0.0, -1.0)
		var pos: Vector2 = start.lerp(land, ease(fall_t, 1.8))
		if p >= 0.24:
			pos = land.lerp(stop, ease(roll_t, 0.85))
		# Small landing bounce and a final thump.
		if p >= 0.24 and p < 0.42:
			pos.y -= sin(((p - 0.24) / 0.18) * PI) * 3.5
		if settle_t > 0.0:
			pos.y -= sin(settle_t * PI) * 1.4

		var radius: float = 7.0
		var spin_dir: float = 1.0 if dir.x >= -0.1 else -1.0
		var spin: float = roll_t * TAU * 1.35 * spin_dir

		# Ground shadow (widens as the boulder falls).
		var shadow_alpha: float = lerpf(0.08, 0.24, ease(fall_t, 0.7)) * fade
		var shadow_w: float = lerpf(3.5, radius + 3.0, ease(fall_t, 0.7))
		draw_colored_polygon(
			_boulder_ellipse(Vector2(pos.x, land.y + radius + 1.0), shadow_w, 2.4),
			Color(0.0, 0.0, 0.0, shadow_alpha)
		)

		# Dust trail while rolling.
		if p >= 0.28 and p < 0.92:
			var trail_t: float = clampf((p - 0.28) / 0.58, 0.0, 1.0)
			for index in 4:
				var k: float = float(index)
				var trail_pos: Vector2 = land.lerp(pos, trail_t) - dir * k * 5.0
				trail_pos.y = land.y + radius - 1.0 - k * 0.8
				var a: float = (0.24 - k * 0.04) * fade
				if a > 0.0:
					draw_circle(trail_pos, 2.2 + k * 0.5, Color(_tint.r, _tint.g, _tint.b, a))

		# Impact dust burst at the corridor edge.
		if p >= 0.72:
			var burst_t: float = clampf((p - 0.72) / 0.28, 0.0, 1.0)
			var burst_fade: float = (1.0 - burst_t) * 0.7
			var ring_center: Vector2 = stop + Vector2(0.0, radius - 1.0)
			var ring_r: float = 4.0 + 14.0 * burst_t
			draw_arc(
				ring_center, ring_r, 0.0, TAU, 20,
				Color(_tint.r, _tint.g, _tint.b, burst_fade), 1.8, true
			)
			for index in 5:
				var angle: float = (-PI * 0.5) + (PI * float(index) / 4.0) + atan2(dir.y, dir.x)
				var speck: Vector2 = ring_center + Vector2(cos(angle), sin(angle)) * (ring_r + 1.0)
				draw_circle(speck, 1.4 * (1.0 - burst_t * 0.4), Color(_tint.r, _tint.g, _tint.b, burst_fade * 0.75))

		# The boulder body.
		var body := Color(0.42, 0.38, 0.34, 0.96 * fade)
		var rim := Color(0.20, 0.18, 0.16, 0.98 * fade)
		var highlight := Color(0.72, 0.68, 0.60, 0.55 * fade)
		draw_circle(pos, radius + 1.2, rim)
		draw_circle(pos, radius, body)
		# Rocky highlight and rotation notch so the roll reads.
		draw_circle(pos + Vector2(-2.2, -2.4), 2.2, highlight)
		for index in 3:
			var a: float = spin + TAU * float(index) / 3.0
			var notch: Vector2 = pos + Vector2(cos(a), sin(a)) * radius * 0.55
			draw_circle(notch, 1.3, Color(0.28, 0.25, 0.22, 0.55 * fade))
		# Small crack line.
		draw_line(
			pos + Vector2(-1.0, -3.0), pos + Vector2(1.5, 1.0),
			Color(0.24, 0.21, 0.19, 0.5 * fade), 1.0, true
		)


	func _boulder_ellipse(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for index in 12:
			var angle: float = TAU * float(index) / 12.0
			points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
		return points


## Short-lived BUILD dust ring drawn in local space under a placed token. The
## parent VfxLayer advances `progress`; the shape is pure time math.
class PlacementRingFx extends Node2D:
	var progress: float = 0.0
	var color: Color = Color(0.86, 0.78, 0.62, 1.0)

	func _draw() -> void:
		var radius: float = VfxLayer.placement_ring_radius(progress)
		var alpha: float = VfxLayer.placement_ring_alpha(progress)
		if alpha <= 0.0:
			return
		var tint := Color(color.r, color.g, color.b, alpha)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, tint, 2.0, true)
		draw_arc(
			Vector2.ZERO, radius * 0.7, 0.0, TAU, 20,
			Color(tint.r, tint.g, tint.b, alpha * 0.5), 1.0, true
		)
		for index in 6:
			var angle: float = TAU * float(index) / 6.0 + progress * 0.6
			var speck: Vector2 = Vector2(cos(angle), sin(angle)) * (radius + 2.0)
			draw_circle(speck, 1.6, tint)


## Short-lived RESULTS -> BUILD restore sweep in local token-row space. The
## parent VfxLayer advances `progress`; the band shape is pure time math.
class RestoreSweepFx extends Node2D:
	var progress: float = 0.0
	var is_restore_sweep: bool = true

	func set_progress(value: float) -> void:
		progress = value
		queue_redraw()

	func _draw() -> void:
		var offset: float = VfxLayer.restore_sweep_offset(progress)
		var alpha: float = VfxLayer.restore_sweep_alpha(progress)
		if alpha <= 0.0:
			return
		var half_height: float = VfxLayer.RESTORE_SWEEP_HEIGHT * 0.5
		var color: Color = VfxLayer.RESTORE_SWEEP_COLOR
		var trail := Rect2(offset - 10.0, -half_height, 12.0, VfxLayer.RESTORE_SWEEP_HEIGHT)
		draw_rect(trail, Color(color.r, color.g, color.b, alpha * 0.16), true)
		draw_line(
			Vector2(offset, -half_height), Vector2(offset, half_height),
			Color(color.r, color.g, color.b, alpha), 2.5, true
		)
		draw_line(
			Vector2(offset - 4.0, -half_height + 2.0),
			Vector2(offset - 4.0, half_height - 2.0),
			Color(color.r, color.g, color.b, alpha * 0.45), 1.0, true
		)


## Short-lived BUILD unlock wipe drawn in world space over the room rect. The
## parent VfxLayer advances `progress`; the fill/edge shape is pure time math.
class RoomRevealFx extends Node2D:
	var room_rect: Rect2 = Rect2()
	var progress: float = 0.0

	func _draw() -> void:
		var width: float = VfxLayer.room_reveal_width(room_rect.size.x, progress)
		var alpha: float = VfxLayer.room_reveal_alpha(progress)
		if width <= 0.0 or alpha <= 0.0:
			return
		var wipe := Rect2(room_rect.position, Vector2(width, room_rect.size.y))
		var warm := Color(1.0, 0.9, 0.58, alpha * 0.5)
		draw_rect(wipe, warm, true)
		var edge_x: float = room_rect.position.x + width
		draw_line(
			Vector2(edge_x, room_rect.position.y),
			Vector2(edge_x, room_rect.end.y),
			Color(1.0, 0.96, 0.78, alpha),
			3.0, true
		)


## Short-lived BUILD deploy arc drawn between the reserve card and the room.
## The parent VfxLayer advances `progress`; dot placement is pure time math.
class DeployArrowFx extends Node2D:
	var start: Vector2 = Vector2.ZERO
	var end: Vector2 = Vector2.ZERO
	var progress: float = 0.0

	func _draw() -> void:
		var alpha: float = VfxLayer.deploy_arrow_alpha(progress)
		if alpha <= 0.0:
			return
		var tint := Color(
			VfxLayer.DEPLOY_ARROW_COLOR.r, VfxLayer.DEPLOY_ARROW_COLOR.g,
			VfxLayer.DEPLOY_ARROW_COLOR.b, alpha
		)
		for index in VfxLayer.DEPLOY_ARROW_DOTS:
			var t: float = float(index) / float(maxi(VfxLayer.DEPLOY_ARROW_DOTS - 1, 1))
			var point: Vector2 = VfxLayer.deploy_arc_point(
				start, end, t, VfxLayer.DEPLOY_ARROW_LIFT
			)
			var twinkle: float = 0.6 + 0.4 * sin(progress * PI * 2.0 + float(index) * 0.7)
			draw_circle(point, 2.2, Color(tint.r, tint.g, tint.b, alpha * twinkle))


## Short-lived world-space ULT flourish. The `recipe` is a resolved UltimateFx
## entry; `shape` picks one of six shared primitives so every monster reads
## differently without a separate drawing code path. The parent VfxLayer drives
## `progress`, and all geometry is a pure function of it plus the recipe.
class UltimateBurstFx extends Node2D:
	var recipe: Dictionary = {}
	var progress: float = 0.0


	func setup(p_recipe: Dictionary) -> void:
		recipe = p_recipe


	func _draw() -> void:
		if recipe.is_empty():
			return
		var strength: float = float(recipe.get("strength", 0.0))
		if strength <= 0.0 or not bool(recipe.get("arc", false)):
			return
		var alpha: float = VfxLayer.ultimate_alpha(progress) * strength
		if alpha <= 0.0:
			return
		var tint: Color = recipe.get("tint", Color(1.0, 0.88, 0.52, 1.0))
		var color := Color(tint.r, tint.g, tint.b, alpha)
		var sweep: float = progress * TAU * 0.55 - PI * 0.2
		var radius: float = VfxLayer.ULTIMATE_BURST_RADIUS * (0.8 + 0.4 * progress)
		match str(recipe.get("shape", "crescent")):
			"wave":
				_draw_wave(color, radius, sweep)
			"fangs":
				_draw_fangs(color, radius, sweep)
			"bolt":
				_draw_bolt(color, radius, sweep)
			"spiral":
				_draw_spiral(color, radius, sweep)
			"ring":
				_draw_ring(color, radius)
			_:
				_draw_crescent(color, radius, sweep)
		_draw_rings(color, radius, int(recipe.get("rings", 1)))
		_draw_sparks(color, int(recipe.get("sparks", 0)))


	func _draw_crescent(color: Color, radius: float, sweep: float) -> void:
		var start: float = sweep - 1.3
		var end: float = sweep + 1.3
		draw_arc(Vector2.ZERO, radius, start, end, 28, color, 6.0, true)
		draw_arc(
			Vector2.ZERO, radius + 5.0, start + 0.1, end - 0.1, 28,
			Color(color.r, color.g, color.b, color.a * 0.4), 2.0, true
		)


	func _draw_wave(color: Color, radius: float, sweep: float) -> void:
		var points := PackedVector2Array()
		var samples: int = 24
		for index in samples + 1:
			var t: float = float(index) / float(samples)
			var y: float = sin(t * PI * 3.0 + sweep) * 6.0
			points.append(Vector2(lerpf(-radius, radius, t), y))
		draw_polyline(points, color, 4.0, true)


	func _draw_fangs(color: Color, radius: float, sweep: float) -> void:
		var direction := Vector2(cos(sweep), sin(sweep))
		var side := Vector2(-direction.y, direction.x)
		for sign in [-1.0, 1.0]:
			var tip: Vector2 = direction * radius
			var outer: Vector2 = -direction * radius * 0.5 + side * 8.0 * sign
			var inner: Vector2 = -direction * radius * 0.5 + side * 2.0 * sign
			draw_colored_polygon(PackedVector2Array([tip, outer, inner]), color)


	func _draw_bolt(color: Color, radius: float, sweep: float) -> void:
		var direction := Vector2(cos(sweep), sin(sweep))
		var side := Vector2(-direction.y, direction.x)
		var points := PackedVector2Array()
		var segments: int = 6
		for index in segments + 1:
			var t: float = float(index) / float(segments)
			var zig: float = (1.0 if index % 2 == 0 else -1.0) * 5.0
			points.append(direction * lerpf(-radius, radius, t) + side * zig)
		draw_polyline(points, color, 3.5, true)


	func _draw_spiral(color: Color, radius: float, sweep: float) -> void:
		var points := PackedVector2Array()
		var samples: int = 40
		for index in samples + 1:
			var t: float = float(index) / float(samples)
			var angle: float = sweep + t * TAU * 1.8
			points.append(Vector2(cos(angle), sin(angle)) * (4.0 + radius * t))
		draw_polyline(points, color, 3.0, true)


	func _draw_ring(color: Color, radius: float) -> void:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, color, 5.0, true)
		draw_arc(
			Vector2.ZERO, radius * 0.6, 0.0, TAU, 28,
			Color(color.r, color.g, color.b, color.a * 0.5), 2.0, true
		)


	func _draw_rings(color: Color, radius: float, count: int) -> void:
		for index in count:
			var scale: float = 0.5 + 0.5 * float(index + 1) / float(maxi(count, 1))
			draw_arc(
				Vector2.ZERO, radius * scale, 0.0, TAU, 28,
				Color(color.r, color.g, color.b, color.a * 0.35), 1.5, true
			)


	func _draw_sparks(color: Color, count: int) -> void:
		var glyph: String = str(recipe.get("spark", "*"))
		var spread: float = 26.0 + 8.0 * progress
		for index in count:
			var angle: float = TAU * float(index) / float(maxi(count, 1)) + progress * 2.0
			var dist: float = spread * (0.6 + 0.4 * float(index % 3) / 2.0)
			var point: Vector2 = Vector2(cos(angle), sin(angle)) * dist
			draw_string(
				VfxLayer.FONT, point, glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, 9,
				Color(color.r, color.g, color.b, color.a * 0.8)
			)


## Short-lived screen-pinned vignette drawn in the world canvas (below the HUD).
## Four edge bands come from the pure UltimateFx helper so coverage stays
## testable; each band is converted from screen to local space on every draw,
## so the frame tracks the viewport as the raid camera follows heroes. The tint
## is selected by the timing band (gold perfect, muted gray miss).
class UltimateVignetteFx extends Node2D:
	var tint: Color = Color(1.0, 1.0, 1.0, 1.0)
	var screen: Rect2 = Rect2()
	var progress: float = 0.0


	func setup(p_tint: Color, p_screen: Rect2) -> void:
		tint = p_tint
		screen = p_screen


	func _draw() -> void:
		var alpha: float = VfxLayer.vignette_alpha(progress) * UltimateFx.VIGNETTE_ALPHA
		if alpha <= 0.0 or screen.size == Vector2.ZERO:
			return
		var bands: Array[Rect2] = UltimateFx.vignette_band_rects(
			screen, UltimateFx.VIGNETTE_BAND_THICKNESS
		)
		var inverse: Transform2D = get_global_transform_with_canvas().affine_inverse()
		for band in bands:
			var top_left: Vector2 = inverse * band.position
			var bottom_right: Vector2 = inverse * band.end
			draw_rect(
				Rect2(top_left, bottom_right - top_left),
				Color(tint.r, tint.g, tint.b, alpha),
				true
			)


## Short-lived embers drawn in raw screen space on the transition CanvasLayer,
## just above the black fade rect. Every point/alpha comes from pure ResultsFx
## helpers, so coverage and timing are testable without inspecting draw calls.
class FadeMotesFx extends Node2D:
	var screen: Rect2 = Rect2()
	var progress: float = 0.0


	func setup(p_screen: Rect2) -> void:
		screen = p_screen


	func _draw() -> void:
		if screen.size == Vector2.ZERO:
			return
		for index in ResultsFx.FADE_MOTES:
			var alpha: float = ResultsFx.mote_alpha(progress, index) * 0.9
			if alpha <= 0.0:
				continue
			var seed: float = FxMath.particle_seed(index)
			var tint := Color(
				ResultsFx.FADE_MOTE_COLOR.r, ResultsFx.FADE_MOTE_COLOR.g,
				ResultsFx.FADE_MOTE_COLOR.b, alpha
			)
			draw_circle(ResultsFx.mote_point(index, progress, screen), 0.8 + seed * 1.6, tint)


## Staggered black row shutters for the BUILD reveal. Pure ResultsFx alpha per
## row keeps the sweep testable; the controller still owns the whole-board fade.
class BoardRevealFx extends Node2D:
	var row_rects: Array[Rect2] = []
	var progress: float = 1.0


	func setup(rects: Array[Rect2]) -> void:
		row_rects = rects.duplicate()
		progress = 0.0


	func _draw() -> void:
		if progress >= 1.0:
			return
		for row in row_rects.size():
			var alpha: float = ResultsFx.row_reveal_alpha(row, progress)
			if alpha <= 0.0:
				continue
			draw_rect(row_rects[row], Color(0.0, 0.0, 0.0, alpha), true)


## Short-lived gold speck burst drawn in world space at the Hoard. Points and
## fade come from the pure ResultsFx burst helpers.
class VictoryBurstFx extends Node2D:
	var progress: float = 0.0
	var is_victory_burst: bool = true


	func _draw() -> void:
		for index in ResultsFx.VICTORY_PARTICLES:
			var alpha: float = ResultsFx.burst_alpha(progress) * (
				0.6 + 0.4 * FxMath.particle_seed(index)
			)
			if alpha <= 0.0:
				continue
			var seed: float = FxMath.particle_seed(index)
			var tint := Color(
				ResultsFx.VICTORY_COLOR.r, ResultsFx.VICTORY_COLOR.g,
				ResultsFx.VICTORY_COLOR.b, alpha
			)
			var point: Vector2 = ResultsFx.burst_point(
				index, progress, ResultsFx.VICTORY_RADIUS
			)
			draw_circle(point, 1.4 + seed * 2.2, tint)
			if index % 4 == 0:
				draw_line(point, point * 0.82, Color(tint.r, tint.g, tint.b, alpha * 0.5), 1.0)
