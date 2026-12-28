extends TestBase

## Headless check for the forged BUILD popup layer: PLACE HERE / SELL / MOVE /
## EQUIP draw in UnitView's absolute-z ForgedPopups child, above BuildOverlay's
## absolute-z RoomLabels layer so room name/open labels never hide them.
## Run: godot --headless --path . --script res://tests/test_forged_popup_layer.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(41)
	var dungeon: Node = ctx.get("dungeon", null)
	if dungeon == null:
		_finish()
		return
	var overlay: Node = dungeon.get_node_or_null("BuildOverlay")
	var unit_view: Node = dungeon.get_node_or_null("UnitView")
	var raid_view: Node = dungeon.get_node_or_null("RaidView")
	if overlay == null or unit_view == null or raid_view == null:
		_finish()
		return
	var room_labels: Node = overlay.get_node_or_null("RoomLabels")
	var forged: Node = unit_view.get_node_or_null("ForgedPopups")
	_check(room_labels != null, "BuildOverlay owns the room label layer")
	_check(forged != null, "UnitView owns the forged popup layer")
	if room_labels == null or forged == null:
		_finish()
		return
	_check(
		not room_labels.get("z_as_relative") and not forged.get("z_as_relative"),
		"both label and popup layers use absolute z"
	)
	var labels_z: int = int(room_labels.get("z_index"))
	var popup_z: int = int(forged.get("z_index"))
	var raid_z: int = int(raid_view.get("z_index"))
	_check(
		labels_z == 4,
		"room name/open labels stay on their absolute z 4 layer"
	)
	_check(
		popup_z > labels_z and popup_z > raid_z,
		"forged PLACE HERE popups draw above room labels and RaidView"
	)
	_check(
		unit_view.has_method("_draw_forged_popups"),
		"the popup layer delegates to UnitView's forged draw pass"
	)
	_finish("Forged popup layer checks passed (PLACE HERE above room labels).")
