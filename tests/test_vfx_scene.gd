extends SceneTree

## Headless check for the two new presentation-only VFX: trap activation bursts
## and the ULT windup/preview view feeds. Trap effects are driven by the existing
## EventBus.trap_activated signal; the sim never reads the layer. Progress helpers
## on RhythmUltimate feed RaidView's ring and preview sweep (covered in test_m2).
## Run: godot --headless --path . --script res://tests/test_vfx_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1152, 648)
	var state = root.get_node_or_null("GameState")
	var bus = root.get_node_or_null("EventBus")
	_check(state != null and bus != null, "GameState and EventBus autoloads exist")
	if state == null or bus == null:
		_finish()
		return
	state.new_run(17)

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await process_frame
	dungeon.set_process(false)

	var vfx = dungeon.get_node_or_null("VfxLayer")
	_check(vfx != null, "the runtime VfxLayer exists")
	if vfx == null:
		_finish()
		return

	# Trap bursts map to three silhouettes without touching trap rules.
	var center := Vector2(140.0, 180.0)
	var expected := {
		"spike_pit": "spikes",
		"silent_maw": "spikes",
		"skullsplitter": "spikes",
		"choke_vent": "gas",
		"gas_vent": "gas",
		"boulder": "dust",
		"unknown_trap": "spikes",
	}
	for trap_id in expected.keys():
		vfx.spawn_trap_effect(center, trap_id)
		var fx: Node = vfx.get_child(vfx.get_child_count() - 1)
		_check(str(fx.get("trap_id")) == trap_id, "%s keeps its trap id" % trap_id)
		_check(
			str(fx.get("kind")) == str(expected[trap_id]),
			"%s uses the %s silhouette" % [trap_id, expected[trap_id]]
		)
		_check(fx.position == center, "%s anchors at the world position" % trap_id)

	# The controller maps the existing bus event to the new effect.
	var before: int = _trap_fx_count(vfx)
	bus.emit_signal("trap_activated", 1, "gas_vent")
	_check(_trap_fx_count(vfx) == before + 1, "trap_activated spawns one trap effect")
	var signal_fx: Node = vfx.get_child(vfx.get_child_count() - 1)
	_check(
		signal_fx.position == state.graph.room_center_px(1),
		"the bus effect anchors at the firing room"
	)

	# The transient effects clean themselves up after their short lifetime.
	await create_timer(0.7).timeout
	_check(_trap_fx_count(vfx) == 0, "trap effects free themselves after the burst")

	_finish()


func _trap_fx_count(vfx: Node) -> int:
	var count: int = 0
	for child in vfx.get_children():
		if child.has_method("setup"):
			count += 1
	return count


func _finish() -> void:
	if _failures == 0:
		print("VFX checks passed (trap bursts, bus wiring, cleanup).")
		quit(0)
	else:
		push_error("VFX checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
