extends TestBase

## Headless check for the hatched reserve gold border. A monster in the reserve
## has actually hatched, so its card carries a distinct gold rim that reads as
## earned; purchasable roster cards keep the neutral edge. The border survives a
## selection refresh and touches no gold, phase, or build rule.
## Run: godot --headless --path . --script res://tests/test_hatch_gold_border_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var data = ctx.data
	var hud = ctx.hud
	if state == null or data == null or hud == null:
		_finish()
		return

	var slime_def = data.get_monster_def("slime")
	_check(slime_def != null, "slime def loads")
	if slime_def == null:
		_finish()
		return

	# A regular purchasable monster card keeps the neutral border.
	var shop_card: Button = hud.monster_buttons.get("slime", null)
	_check(shop_card != null, "the roster lists a Buy Monster card")
	if shop_card != null:
		var shop_style: StyleBoxFlat = shop_card.get_theme_stylebox("normal") as StyleBoxFlat
		_check(shop_style != null, "the shop card has a flat normal style")
		if shop_style != null:
			_check(
				shop_style.border_color.is_equal_approx(hud.PANEL_EDGE),
				"a purchasable card keeps the neutral edge, not the hatch gold"
			)

	# A hatched monster's reserve card gets the gold rim.
	var slime: MonsterState = MonsterState.new(slime_def, 0, 7001)
	var reserve: Array[MonsterState] = [slime]
	hud.set_reserve(reserve)
	var card: Button = hud.reserve_buttons.get(7001, null)
	_check(card != null, "the reserve lists the hatched slime")
	if card == null:
		_finish()
		return
	var normal: StyleBoxFlat = card.get_theme_stylebox("normal") as StyleBoxFlat
	var pressed: StyleBoxFlat = card.get_theme_stylebox("pressed") as StyleBoxFlat
	_check(normal != null and pressed != null, "the reserve card has flat normal/pressed styles")
	if normal != null and pressed != null:
		_check(
			normal.border_color.is_equal_approx(hud.HATCH_BORDER_COLOR),
			"a hatched card's normal border is gold"
		)
		_check(
			normal.get_border_width(SIDE_LEFT) == hud.HATCH_BORDER_WIDTH,
			"the gold rim uses the hatch border width"
		)
		_check(
			pressed.border_color.is_equal_approx(hud.HATCH_BORDER_COLOR),
			"the gold rim stays on the pressed style"
		)
		_check(
			not normal.border_color.is_equal_approx(hud.PANEL_EDGE),
			"the hatched rim differs from the neutral roster edge"
		)

	# Selecting the card keeps it gold; deselecting restores the distinct rim.
	hud.set_selected_reserve(7001)
	var selected: StyleBoxFlat = card.get_theme_stylebox("normal") as StyleBoxFlat
	_check(selected != null and selected.bg_color.is_equal_approx(hud.GOLD), "the selected card is fully gold")
	hud.clear_stock_selection()
	var restored: StyleBoxFlat = card.get_theme_stylebox("normal") as StyleBoxFlat
	_check(
		restored != null and restored.border_color.is_equal_approx(hud.HATCH_BORDER_COLOR),
		"deselecting restores the hatched gold rim"
	)

	# The border is presentation-only: no economy, phase, or selection fallout.
	_check(hud._selected_kind == hud.SELECT_NONE, "the border check leaves stock unselected")
	_check(state.phase == state.Phase.BUILD, "the border leaves the phase alone")
	_check(state.run.gold == 120, "the border spends no gold")
	_finish("Hatched reserve gold border checks passed (earned rim, neutral roster, selection-safe).")
