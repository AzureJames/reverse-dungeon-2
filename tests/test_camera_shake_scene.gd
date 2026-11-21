extends SceneTree

## Headless check for presentation-only camera shake. The camera listens to
## existing EventBus facts (downs, boss wave, perfect ULT) and nudges `offset`
## only; the followed `position`, zoom, and raid sim are untouched. Shakes clear
## on phase snap so BUILD never inherits a RAID kick.
## Run: godot --headless --path . --script res://tests/test_camera_shake_scene.gd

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

	var camera = dungeon.get_node_or_null("Camera2D")
	_check(camera != null, "the dungeon camera exists")
	if camera == null:
		_finish()
		return
	camera.set_process(false)  # drive _process manually for deterministic checks

	# Bus signals arrive during RAID; an ordinary wave has no boss kick.
	_check(state.start_raid(), "a level-1 raid starts for the bus checks")
	camera._process(0.016)
	_check(camera.offset == Vector2.ZERO, "non-boss spawns do not shake")

	var held_position: Vector2 = camera.position
	var held_zoom: Vector2 = camera.zoom
	bus.emit_signal("hero_downed", 1, 1)
	camera._process(0.016)
	_check(
		camera.offset.length() > 0.0 and camera.offset.length() <= 2.0,
		"a hero down adds a tiny offset kick"
	)
	_check(
		camera.position.distance_to(held_position) < 0.01
			and camera.zoom.distance_to(held_zoom) < 0.01,
		"the shake leaves followed position and zoom alone"
	)

	camera._clear_shake()
	bus.emit_signal("unit_downed", 999, 1)
	camera._process(0.016)
	_check(camera.offset.length() > 0.0, "a unit down also shakes")

	camera._clear_shake()
	bus.emit_signal("ultimate_resolved", 1, "perfect", 41)
	camera._process(0.016)
	_check(camera.offset.length() > 0.0, "a perfect ULT shakes")

	camera._clear_shake()
	bus.emit_signal("ultimate_resolved", 1, "good", 20)
	camera._process(0.016)
	_check(camera.offset == Vector2.ZERO, "a good ULT does not shake")

	# Boss waves shake after the phase snap; ordinary waves do not.
	state.new_run(17)
	state.run.level = 5
	_check(state.start_raid(), "the level-5 boss raid starts")
	camera._process(0.016)
	_check(camera.offset.length() > 0.0, "a boss entry shakes the camera")

	state.new_run(17)
	_check(state.start_raid(), "a fresh level-1 raid starts")
	camera._process(0.016)
	_check(camera.offset == Vector2.ZERO, "a non-boss wave does not shake")

	# A phase snap wipes any live kick, and the offset decays on its own.
	bus.emit_signal("hero_downed", 1, 1)
	camera._process(0.016)
	_check(camera.offset.length() > 0.0, "a shake is live before the phase change")
	state.new_run(17)
	_check(camera.offset == Vector2.ZERO, "returning to BUILD clears the shake")

	camera.shake(1.6)
	camera._process(0.016)
	_check(camera.offset.length() > 0.0, "a direct shake starts the offset kick")
	camera._process(1.0)
	_check(camera.offset == Vector2.ZERO, "the shake decays back to zero offset")

	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Camera shake checks passed (event kicks, offset-only, decay, phase reset).")
		quit(0)
	else:
		push_error("Camera shake checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
