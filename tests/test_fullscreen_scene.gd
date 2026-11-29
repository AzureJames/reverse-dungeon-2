extends TestBase

## Fullscreen is presentation-only: F11 or Alt+Enter toggles the window before
## GUI input, and the controller reports the new mode in the status strip.
## Run: godot --headless --path . --script res://tests/test_fullscreen_scene.gd

const DisplayModeScript = preload("res://scripts/ui/display_mode.gd")


func _run() -> void:
	_check(
		DisplayModeScript.is_fullscreen_shortcut(_key(KEY_F11)),
		"F11 toggles fullscreen"
	)
	_check(
		DisplayModeScript.is_fullscreen_shortcut(_key(KEY_ENTER, true)),
		"Alt+Enter toggles fullscreen"
	)
	_check(
		DisplayModeScript.is_fullscreen_shortcut(_key(KEY_KP_ENTER, true)),
		"Alt+numpad Enter toggles fullscreen"
	)
	_check(
		not DisplayModeScript.is_fullscreen_shortcut(_key(KEY_ENTER)),
		"plain Enter is not a fullscreen shortcut"
	)
	_check(
		not DisplayModeScript.is_fullscreen_shortcut(_key(KEY_F11, false, false)),
		"a released F11 is ignored"
	)
	_check(
		not DisplayModeScript.is_fullscreen_shortcut(_key(KEY_F11, false, true, true)),
		"key echo is ignored"
	)
	var physical := _key(0)
	physical.physical_keycode = KEY_F11
	_check(
		DisplayModeScript.is_fullscreen_shortcut(physical),
		"the physical key fallback recognizes F11"
	)

	_check(
		DisplayModeScript.next_window_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			== DisplayServer.WINDOW_MODE_FULLSCREEN,
		"windowed switches to fullscreen"
	)
	_check(
		DisplayModeScript.next_window_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			== DisplayServer.WINDOW_MODE_WINDOWED,
		"fullscreen switches back to a window"
	)
	_check(
		DisplayModeScript.next_window_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			== DisplayServer.WINDOW_MODE_WINDOWED,
		"exclusive fullscreen also switches back to a window"
	)

	# Do not call the real display toggle headless: some DisplayServer backends
	# block on window-mode changes. The shortcut and mode math are the contract.
	var booted: Dictionary = await boot_dungeon(17)
	var dungeon: Node = booted.get("dungeon", null)
	if dungeon == null:
		_finish("Fullscreen checks failed (no dungeon).")
		return
	_check(dungeon.has_method("_input"), "the controller listens for the global shortcut")
	_check(
		dungeon.has_method("_toggle_fullscreen"),
		"the controller owns the display toggle"
	)

	_finish("Fullscreen shortcut and window-mode checks passed.")


func _key(
	code: int, alt: bool = false, pressed: bool = true, echo: bool = false
) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.alt_pressed = alt
	event.pressed = pressed
	event.echo = echo
	return event
