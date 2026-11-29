class_name DisplayMode
extends RefCounted

## Presentation-only fullscreen helpers. Kept free of scene/autoload references so
## headless tests can verify the shortcut and mode math without touching a real
## DisplayServer window.

## F11 or Alt+Enter, pressed once. The physical key is a fallback for layouts that
## leave `keycode` unset on function/enter keys.
static func is_fullscreen_shortcut(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return false
	var code: int = key_event.keycode
	if code == 0:
		code = key_event.physical_keycode
	if code == KEY_F11:
		return true
	return key_event.alt_pressed and (code == KEY_ENTER or code == KEY_KP_ENTER)


## Fullscreen toggles back to a normal window; both fullscreen modes count.
static func next_window_mode(mode: int) -> int:
	if (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	):
		return DisplayServer.WINDOW_MODE_WINDOWED
	return DisplayServer.WINDOW_MODE_FULLSCREEN
