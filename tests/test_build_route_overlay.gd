extends TestBase

## Headless check for BuildOverlay view-only affordances: the gold Entrance ->
## Hoard path and pale Entrance -> Key Room path are hidden by default and mirror
## the corridor-sale guards, while room name/status labels drop during RAIDs.
## Neither changes gold, phase, or board rules; both helpers are pure reads.
## Run: godot --headless --path . --script res://tests/test_build_route_overlay.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	var overlay: Node = dungeon.get_node_or_null("BuildOverlay") if dungeon != null else null
	if state == null or overlay == null:
		_finish("BUILD route overlay checks failed (no scene).")
		return

	# Hidden by default: the guard is a debugging affordance, not a new HUD tab.
	_check(not overlay.validation_routes_visible, "validation routes are hidden by default")
	var gold_before: int = state.run.gold
	var phase_before: int = state.phase
	overlay.validation_routes_visible = true
	_check(overlay.validation_routes_visible, "validation routes can be enabled explicitly")
	_check(
		state.run.gold == gold_before and state.phase == phase_before,
		"toggling validation routes changes no gold or phase"
	)
	overlay.validation_routes_visible = false

	# Room-name/status copy ("Room 2", "open") is a BUILD affordance. A RAID
	# drops both lines; RESULTS restores the same board copy. The helper is pure.
	# Phase ints come from the live autoload: naming GameState.Phase in a headless
	# --script test would compile the autoload script outside the project context.
	var phase_build: int = state.phase
	var phase_raid: int = phase_build + 1
	var phase_results: int = phase_build + 2
	var room_two: RoomState = state.graph.get_room(1)
	var build_labels: PackedStringArray = overlay.room_label_texts(
		room_two, phase_build
	)
	var raid_labels: PackedStringArray = overlay.room_label_texts(
		room_two, phase_raid
	)
	var results_labels: PackedStringArray = overlay.room_label_texts(
		room_two, phase_results
	)
	_check(
		build_labels.size() == 2
			and build_labels[0] == "Room 2" and build_labels[1] == "open",
		"BUILD shows the room name and open-state line"
	)
	_check(raid_labels.is_empty(), "RAID hides both the room name and status line")
	_check(
		results_labels.size() == 2
			and results_labels[0] == "Room 2" and results_labels[1] == "open",
		"RESULTS restores the room labels on the same board"
	)
	_check(
		state.phase == phase_build
			and state.graph.get_room(1) == room_two,
		"label queries never change phase or board state"
	)

	# The Hoard path is the corridor-sale guard's protected route on the board.
	var hoard_route: Array[int] = overlay.validation_route(
		state.graph, DungeonGraph.HOARD_ID
	)
	_check(
		hoard_route == [0, 1, 2, 5, 8, 11],
		"the overlay walks the starting L from Entrance to Hoard"
	)
	_check(
		overlay.VALIDATION_HOARD_COLOR.r > 0.9
			and overlay.VALIDATION_HOARD_COLOR.g > 0.6
			and overlay.VALIDATION_HOARD_COLOR.b < 0.4,
		"the Hoard guard route reads as gold"
	)

	# With the one lock installed, the Key Room path avoids the door just like
	# RoomValidator's sale check; the closed lock cuts the Hoard route entirely.
	_check(state.build.buy_lock(8, 11), "the route test installs its lock")
	var graph: DungeonGraph = state.graph
	_check(graph.key_room_id == 1, "the key waits in room 1")
	var corridors_before: int = graph.corridor_count()
	var key_route: Array[int] = overlay.validation_route(
		graph, graph.key_room_id, graph.lock_edge
	)
	_check(key_route == [0, 1], "the Key Room route stops on the entrance side")
	_check(
		overlay.validation_route(graph, DungeonGraph.HOARD_ID, graph.lock_edge).is_empty(),
		"the overlay respects a blocked locked edge"
	)
	_check(
		graph.corridor_count() == corridors_before and graph.has_lock(),
		"route queries never mutate the board"
	)

	_finish("BUILD overlay checks passed (view-only Hoard/Key guards, phase-gated labels).")
