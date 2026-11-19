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

const DAMAGE_SIZE: int = 13
const ULTIMATE_SIZE: int = 16
const COIN_SIZE: int = 14
const DAMAGE_RISE: float = 18.0
const DAMAGE_LIFETIME: float = 0.62
const COIN_FLIGHT: float = 0.5
const COIN_LIFETIME: float = 0.68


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


## Spawns a coin readout at the world-space source, then arcs it toward the
## Hoard plate in screen space so gains and losses visibly land in the pool.
func spawn_coin(
	world_position: Vector2,
	amount: int,
	positive: bool,
	hoard_screen_position: Vector2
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

	var target_local: Vector2 = (
		get_global_transform_with_canvas().affine_inverse() * hoard_screen_position
	)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position", target_local, COIN_FLIGHT).set_trans(
		Tween.TRANS_QUAD
	).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(label, "scale", Vector2(0.7, 0.7), COIN_FLIGHT)
	tween.tween_property(label, "modulate:a", 0.0, COIN_LIFETIME).set_delay(0.2)
	tween.chain().tween_callback(label.queue_free)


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


func _add_label(label: Label) -> void:
	if get_child_count() >= MAX_LABELS:
		var oldest: Node = get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	add_child(label)
