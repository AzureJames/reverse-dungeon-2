class_name VfxLayer
extends Node2D

## Transient combat/economy juice. The raid sim never reads this layer: callers
## hand it a world position and a short-lived Label drifts/fades out. Kept in
## one place so damage and coin feedback share the same font and timing.

const FONT = preload("res://MedievalSharp-Regular.ttf")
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


## Spawns a big verdict stamp over a room when the rhythm ultimate resolves.
## Presentation-only: the sim has already applied damage and recorded the band.
func spawn_verdict(world_position: Vector2, band: String) -> void:
	var text: String = ""
	var color: Color = DAMAGE_COLOR
	var font_size: int = 18
	match band:
		"perfect":
			text = "PERFECT!"
			color = ULTIMATE_COLOR
			font_size = 22
		"good":
			text = "GOOD"
			color = TRAP_COLOR
			font_size = 19
		"baseline":
			text = "HIT"
			color = Color(0.92, 0.92, 0.86, 1.0)
			font_size = 16
		"miss":
			text = "MISS"
			color = Color(0.72, 0.72, 0.76, 1.0)
			font_size = 18
		_:
			return
	var label: Label = _make_label(text, color, font_size)
	label.position = world_position + Vector2(-20.0, -26.0)
	label.scale = Vector2(0.7, 0.7)
	_add_label(label)

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "scale", Vector2(1.15, 1.15), 0.12).set_trans(
		Tween.TRANS_BACK
	).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2(1.0, 1.0), 0.18).set_delay(0.12)
	tween.tween_property(label, "position:y", label.position.y - 14.0, 0.85).set_trans(
		Tween.TRANS_CUBIC
	).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.85).set_delay(0.15).set_ease(
		Tween.EASE_IN
	)
	tween.chain().tween_callback(label.queue_free)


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


## Spawns a trap activation flourish: rising spikes for step/threshold traps,
## blooming fog for vents, and a rolling boulder with a dust ring. Driven by the
## existing `trap_activated` bus event; the sim never reads the effect.
func spawn_trap_effect(world_position: Vector2, trap_id: String) -> void:
	var fx := TrapFx.new()
	fx.setup(trap_id)
	fx.position = world_position
	_add_effect(fx)

	var tween: Tween = create_tween()
	tween.tween_method(
		func(progress: float) -> void: _advance_trap_fx(fx, progress),
		0.0, 1.0, TRAP_FX_LIFETIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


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
	label.add_theme_font_size_override("font_size", font_size)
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
	lifetime: float
) -> void:
	for i in count:
		var glyph: String = str(glyphs[i % glyphs.size()]) if not glyphs.is_empty() else "*"
		var color: Color = colors[i % colors.size()] if not colors.is_empty() else DAMAGE_COLOR
		var label: Label = _make_label(glyph, color, font_size)
		var angle: float = TAU * float(i) / float(maxi(count, 1)) + randf_range(-0.25, 0.25)
		var dist: float = randf_range(min_dist, max_dist)
		var offset := Vector2(cos(angle), sin(angle)) * dist
		label.position = world_position + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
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


## Short-lived Node2D that draws one trap activation flourish in local space.
class TrapFx extends Node2D:
	var trap_id: String = ""
	var kind: String = "spikes"
	var progress: float = 0.0
	var _tint: Color = Color(1.0, 0.64, 0.24, 1.0)


	func setup(p_trap_id: String) -> void:
		trap_id = p_trap_id
		match p_trap_id:
			"choke_vent", "gas_vent":
				kind = "gas"
				_tint = Color(0.62, 0.88, 0.42, 1.0) if p_trap_id == "gas_vent" else Color(0.72, 0.78, 0.62, 1.0)
			"boulder":
				kind = "dust"
				_tint = Color(0.82, 0.72, 0.52, 1.0)
			_:
				kind = "spikes"
				_tint = Color(0.42, 0.16, 0.12, 1.0) if p_trap_id == "silent_maw" else Color(1.0, 0.64, 0.24, 1.0)
		queue_redraw()


	func _draw() -> void:
		match kind:
			"gas":
				_draw_gas()
			"dust":
				_draw_dust()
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


	func _draw_dust() -> void:
		var fade: float = 1.0 - progress
		var ring_radius: float = 5.0 + 17.0 * progress
		draw_arc(
			Vector2.ZERO, ring_radius, 0.0, TAU, 28,
			Color(_tint.r, _tint.g, _tint.b, 0.65 * fade), 2.0, true
		)
		for index in 6:
			var angle: float = TAU * float(index) / 6.0
			var speck: Vector2 = Vector2(cos(angle), sin(angle)) * (ring_radius + 2.0)
			draw_circle(speck, 1.5 + progress, Color(_tint.r, _tint.g, _tint.b, 0.5 * fade))
		var roll_x: float = -12.0 + 24.0 * progress
		draw_circle(
			Vector2(roll_x, -2.0), 5.0,
			Color(0.32, 0.29, 0.25, 0.8 * fade)
		)
