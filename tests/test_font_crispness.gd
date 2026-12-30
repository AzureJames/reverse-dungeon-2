extends TestBase

## Checks the 3x text oversampling pass: the imported MedievalSharp UI face,
## the HUD's serif SystemFont body face, and the default sans face used by the
## dungeon board labels/tooltips. Presentation-only; no build or sim rule reads it.
## Run: godot --headless --path . --script res://tests/test_font_crispness.gd

const EXPECTED: float = 3.0


func _run() -> void:
	var boot: Dictionary = await boot_dungeon()
	var hud: Node = boot.get("hud", null)
	_check(hud != null, "the dungeon has a HUD")
	var ui_font: Font = load("res://MedievalSharp-Regular.ttf")
	_check(
		ui_font != null and is_equal_approx(float(ui_font.get("oversampling")), EXPECTED),
		"the imported MedievalSharp face oversamples at 3x"
	)
	if hud != null:
		var body_font: Font = hud._get_body_font()
		_check(
			body_font != null
			and is_equal_approx(float(body_font.get("oversampling")), EXPECTED),
			"the HUD serif body face oversamples at 3x"
		)
	_check(
		is_equal_approx(BoardFont.default_sans_oversampling(), EXPECTED),
		"the default sans face used by dungeon room labels oversamples at 3x"
	)
	_finish("Font crispness checks passed (3x on UI, serif body, and board sans).")
