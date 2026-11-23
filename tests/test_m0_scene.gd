extends SceneTree

## Headless M0 scene check: the main scene boots, the HUD reads run state, and
## the starting L (top row + right column) is open while the remaining rooms
## can be bought with corridors.
## Run: godot --headless --path . --script res://tests/test_m0_scene.gd

const STARTING_ROOMS := [0, 1, 2, 5, 8, 11]

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	await process_frame

	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	_check(state.run.gold == 120, "run starts with 120g")
	_check(state.graph.rooms.size() == 12, "board has 12 rooms")
	_check(state.graph.corridor_count() == 5, "starting L has five corridors")
	for room_id in STARTING_ROOMS:
		_check(state.graph.get_room(room_id).unlocked, "starting room %d is open" % room_id)
	_check(not state.graph.get_room(3).unlocked, "room 3 starts locked")

	var overlay = scene.get_node_or_null("BuildOverlay")
	_check(overlay != null, "the build overlay exists")
	if overlay != null:
		_check(
			overlay.corridor_price_text() == "15g",
			"corridor gaps carry the 15g price label"
		)
		_check(
			overlay._state_text(state.graph.get_room(3)) == "available",
			"sealed rooms no longer repeat the corridor price"
		)

	var hud = scene.get_node_or_null("UI/HUD")
	_check(hud != null, "the HUD is a contained scene node")
	if hud == null:
		scene.queue_free()
		_finish()
		return
	var gold_label: Label = hud.gold_label
	var status_label: Label = hud.status_label
	var help_label: Label = hud.help_label
	var phase_label: Label = hud.phase_label
	var controller: Node = scene
	_check(gold_label != null and status_label != null and help_label != null, "HUD widgets exist")
	if gold_label == null or status_label == null or help_label == null:
		scene.queue_free()
		_finish()
		return
	_check(gold_label.text == "120g", "HUD shows the hoard")
	_check(phase_label.text == "BUILD · 1", "the phase chip shows build and the level")
	_check(hud.monster_buttons.size() == 12, "the sidebar lists the full roster")
	_check(help_label.text.strip_edges().is_empty(), "the help bar stays quiet in build")

	controller.hovered_room = -1
	controller.hovered_edge = Vector2i(0, 3)
	controller._handle_click()
	_check(state.graph.get_room(3).unlocked, "click unlocks room 3 from its gap")
	_check(state.graph.has_corridor(0, 3), "the clicked gap buys corridor 0-3")
	_check(state.run.gold == 105, "click charges 15g")
	_check("15g" in status_label.text, "status reports the corridor price")
	_check("Room 4" in status_label.text, "status names the opened room")
	_check(gold_label.text == "105g", "HUD follows the hoard")

	_check(not state.build.buy_corridor(0, 3), "an existing corridor cannot be bought again")
	_check(state.run.gold == 105, "a repeat corridor purchase charges nothing")

	controller.hovered_room = 6
	controller.hovered_edge = Vector2i(-1, -1)
	controller._handle_click()
	_check(not state.graph.get_room(6).unlocked, "a sealed-room click does not buy")
	_check(state.run.gold == 105, "the sealed-room refusal costs nothing")
	_check("gap" in status_label.text, "the HUD points at the gap")

	controller.hovered_room = -1
	controller.hovered_edge = Vector2i(4, 5)
	controller._handle_click()
	_check(state.graph.get_room(4).unlocked, "click unlocks room 4 from room 5")
	_check(state.graph.has_corridor(4, 5), "the clicked 4-5 gap is recorded")
	_check(state.run.gold == 90, "second corridor charges 15g")

	hud.new_run_button.pressed.emit()
	_check(state.run.gold == 120, "new run restores starting gold")
	_check(not state.graph.get_room(3).unlocked, "new run resets the board")
	_check(state.graph.corridor_count() == 5, "new run restores the starting L")

	scene.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M0 scene checks passed (starting L, HUD, corridors).")
		quit(0)
	else:
		push_error("M0 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
