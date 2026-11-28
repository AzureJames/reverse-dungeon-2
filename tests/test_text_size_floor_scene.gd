extends TestBase

## Presentation-only check for the shared 12px visible-text floor. It walks the
## built HUD for visible labels/buttons and reads each view's text-size constants,
## so the store, board, raid, and VFX copy cannot drift below the monster-row
## body size. Hidden metadata labels are exempt; no build or sim rule reads it.
## Run: godot --headless --path . --script res://tests/test_text_size_floor_scene.gd


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(31)
	var hud = boot.get("hud")
	var dungeon = boot.get("dungeon")
	if hud == null or dungeon == null:
		_finish()
		return

	var consts: Dictionary = hud.get_script().get_script_constant_map()
	var floor_size: int = int(consts.get("MIN_TEXT_SIZE", 0))
	_check(floor_size == 12, "the shared visible-text floor is 12px")
	_check(int(hud.call("text_size", 9)) == floor_size, "text_size clamps a below-floor request")

	# Both label factories clamp; only hidden metadata labels opt out.
	var small_label: Label = hud.call("_small_label", "x", 9, Color.WHITE) as Label
	small_label.visible = false
	_check(
		int(small_label.get_theme_font_size("font_size")) == floor_size,
		"_small_label clamps visible copy to the floor"
	)
	small_label.queue_free()
	var small_made: Label = hud.call(
		"_make_label", hud, "x", Vector2.ZERO, Vector2(20.0, 20.0), 9, Color.WHITE
	) as Label
	small_made.visible = false
	_check(
		int(small_made.get_theme_font_size("font_size")) == floor_size,
		"_make_label clamps visible copy to the floor"
	)
	small_made.queue_free()

	var undersized: Array[String] = []
	_collect_small_text(hud, floor_size, undersized)
	_check(
		undersized.is_empty(),
		"every visible HUD label/button is at least 12px (%s)" % ", ".join(undersized)
	)

	for view_name in ["BuildOverlay", "RaidView", "UnitView", "VfxLayer"]:
		var view: Node = dungeon.get_node_or_null(str(view_name))
		_check(view != null, "%s exists for the text-size check" % str(view_name))
		if view == null:
			continue
		var view_consts: Dictionary = view.get_script().get_script_constant_map()
		var small_keys: Array[String] = []
		for key in view_consts:
			var key_name: String = str(key)
			if not key_name.contains("SIZE"):
				continue
			var value: Variant = view_consts[key]
			if value is int and int(value) < floor_size:
				small_keys.append("%s=%d" % [key_name, int(value)])
		_check(
			small_keys.is_empty(),
			"%s text sizes meet the floor (%s)" % [str(view_name), ", ".join(small_keys)]
		)

	_finish("Visible UI text uses the 12px floor.")


func _collect_small_text(node: Node, floor_size: int, failures: Array[String]) -> void:
	for child in node.get_children():
		_collect_small_text(child, floor_size, failures)
	if not (node is Control):
		return
	var control: Control = node as Control
	if not control.visible:
		return
	var text: String = ""
	if control is Label:
		text = (control as Label).text
	elif control is Button:
		text = (control as Button).text
	if text.strip_edges().is_empty():
		return
	var size: int = int(control.get_theme_font_size("font_size"))
	if size < floor_size:
		failures.append("%s:%d" % [control.name, size])
