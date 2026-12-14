extends TestBase

## Headless check for BuildOverlay view-only affordances: the validation routes
## are hidden by default and mirror the corridor-sale guards, while room labels
## are phase-gated (dropped during RAIDs). Neither changes gold, phase, or board
## rules; both helpers are pure reads.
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

	# Room-name/status labels are phase-gated: a RAID drops them, RESULTS restores
	# the same board affordance. The helper is a pure read. Phase ints come from
	# the live autoload: naming GameState.Phase in a headless --script test would
	# compile the autoload script outside the project context.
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
	_check(not build_labels.is_empty(), "BUILD shows the room label lines")
	_check(raid_labels.is_empty(), "RAID hides the room label lines")
	_check(not results_labels.is_empty(), "RESULTS restores the room label lines")
	_check(
		state.phase == phase_build
			and state.graph.get_room(1) == room_two,
		"label queries never change phase or board state"
	)

	# Legal gaps advertise their price with a leading "+" so the slot reads as a
	# purchase; the helper is a pure read and never changes gold or phase.
	var price_text: String = overlay.corridor_price_text()
	_check(
		price_text.begins_with("+") and price_text.ends_with("g"),
		"purchasable gaps show a +price label"
	)
	_check(
		state.run.gold == gold_before and state.phase == phase_before,
		"reading the gap price changes no gold or phase"
	)

	# The Hoard path is the corridor-sale guard's protected route on the board.
	var hoard_route: Array[int] = overlay.validation_route(
		state.graph, DungeonGraph.HOARD_ID
	)
	_check(
		hoard_route == [0, 1, 5, 6, 10, 11, 15],
		"the overlay walks the starting path from Entrance to Hoard"
	)
	# With the one lock installed, the Key Room path avoids the door just like
	# RoomValidator's sale check; the closed lock cuts the Hoard route entirely.
	_check(state.build.buy_lock(10, 11), "the route test installs its lock")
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
