extends TestBase

## Presentation-only check for crisp readable text. The imported project face
## and the HUD's serif body face both rasterize glyphs at 2x oversampling, which
## keeps the 12px+ UI/VFX copy readable without changing layout or sim state.
## Run: godot --headless --path . --script res://tests/test_font_crispness.gd


func _run() -> void:
	var project_font: Font = load("res://MedievalSharp-Regular.ttf") as Font
	_check(project_font != null, "the MedievalSharp project font loads")
	if project_font == null:
		_finish()
		return
	_check(
		is_equal_approx(project_font.get_oversampling(), 2.0),
		"the project font rasterizes glyphs at 2x oversampling"
	)
	_check(
		project_font.get_string_size(
			"ULT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12
		).x > 0.0,
		"the oversampled project font still measures text"
	)

	var boot: Dictionary = await boot_dungeon(23)
	var hud = boot.get("hud")
	if hud == null:
		_finish()
		return
	var body_font: Font = hud.call("_get_body_font") as Font
	_check(body_font != null, "the HUD exposes its serif body font")
	if body_font != null:
		_check(
			is_equal_approx(body_font.get_oversampling(), 2.0),
			"the HUD body font matches the 2x oversampling"
		)
		_check(
			body_font.get_string_size(
				"monsters", HORIZONTAL_ALIGNMENT_LEFT, -1, 13
			).x > 0.0,
			"the oversampled body font still measures text"
		)
	_finish("Font crispness checks passed.")
