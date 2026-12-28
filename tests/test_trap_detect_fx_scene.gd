extends TestBase

## Headless check for hero-detected trap cues: the blue pulsing room border in
## BuildOverlay, the cyan eye badge + ring in UnitView, and the transient
## SPOTTED callout in VfxLayer. All are presentation-only; no sim, gold, or
## pathing rule reads them.
## Run: godot --headless --path . --script res://tests/test_trap_detect_fx_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(17)
	var state: Node = ctx.get("state", null)
	var dungeon: Node = ctx.get("dungeon", null)
	if state == null or dungeon == null:
		_finish()
		return
	var overlay: Node = dungeon.get_node_or_null("BuildOverlay")
	var unit_view: Node = dungeon.get_node_or_null("UnitView")
	var vfx: Node = dungeon.get_node_or_null("VfxLayer")
	_check(overlay != null, "the dungeon owns a BuildOverlay")
	_check(unit_view != null, "the dungeon owns a UnitView")
	_check(vfx != null, "the dungeon owns a VfxLayer")
	if overlay == null or unit_view == null or vfx == null:
		_finish()
		return
	var OverlayScript := load("res://scripts/ui/build_overlay.gd")
	var UnitViewScript := load("res://scripts/ui/unit_view.gd")
	var CombatLayoutScript := load("res://scripts/model/combat_layout.gd")
	_check(state.build.place_trap(1, "spike_pit"), "the cue test places a Spike Pit in room 1")
	var gold_before: int = int(state.run.gold)
	var corridors_before: int = state.graph.corridors.size()
	_check(
		not OverlayScript.has_revealed_trap(state.graph),
		"an armed trap draws no blue room border"
	)
	_check(not unit_view.has_revealed_trap(), "an armed trap draws no eye badge")
	var period: float = float(OverlayScript.REVEALED_TRAP_PULSE_PERIOD_SECONDS)
	var alpha_start: float = float(OverlayScript.revealed_trap_border_alpha(0.0))
	var alpha_peak: float = float(OverlayScript.revealed_trap_border_alpha(period * 0.25))
	_check(
		alpha_start > 0.0 and alpha_start < 1.0
		and not is_equal_approx(alpha_start, alpha_peak),
		"the blue border breathes between a soft and bright alpha"
	)
	var eye_period: float = float(UnitViewScript.TRAP_REVEALED_PULSE_PERIOD)
	var ring_start: float = float(UnitViewScript.trap_revealed_ring_radius(0.0))
	var ring_peak: float = float(UnitViewScript.trap_revealed_ring_radius(eye_period * 0.25))
	_check(
		not is_equal_approx(ring_start, ring_peak),
		"the cyan trap ring pulses on a view clock"
	)
	_check(
		unit_view.trap_world_position(1) == (
			state.graph.room_center_px(1)
			+ Vector2(0.0, float(CombatLayoutScript.TOKEN_OFFSET_Y))
		),
		"the SPOTTED anchor matches the drawn trap glyph"
	)
	state.graph.get_room(1).trap.revealed = true
	_check(OverlayScript.has_revealed_trap(state.graph), "a revealed trap lights the blue border")
	_check(unit_view.has_revealed_trap(), "a revealed trap shows the eye badge")
	var bus: Node = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload exists")
	if bus != null:
		bus.trap_revealed.emit(1, "spike_pit", 0)
	var spotted: int = 0
	for child in vfx.get_children():
		if child is Label and str(child.text) == "SPOTTED":
			spotted += 1
	_check(spotted == 1, "detection emits one transient SPOTTED label")
	_check(int(vfx.effect_count("all")) >= 1, "detection emits one transient cyan ring")
	_check(int(state.run.gold) == gold_before, "the cue never changes gold")
	_check(state.graph.corridors.size() == corridors_before, "the cue never changes corridors")
	_check(state.graph.get_room(1).trap.revealed, "detection state stays owned by the sim")
	state.graph.get_room(1).trap.end_raid()
	_check(
		not OverlayScript.has_revealed_trap(state.graph),
		"end_raid clears the blue room border"
	)
	_check(not unit_view.has_revealed_trap(), "end_raid clears the eye badge")
	_finish("Trap detection cue checks passed (blue border, eye badge, SPOTTED).")
