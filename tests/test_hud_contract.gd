extends TestBase

## Phase 0 characterization: HUD's public surface is the façade contract that
## the later HUD split must preserve — signals, setters, and test-visible nodes.

const SIGNALS: Array[String] = [
	"monster_pressed", "trap_pressed", "item_pressed", "egg_pressed",
	"reserve_pressed", "lock_pressed", "soul_unlock_pressed",
	"seed_copy_pressed", "action_pressed", "new_run_pressed", "endless_pressed",
	"debug_jump_pressed", "debug_endless_pressed",
]

const SETTERS: Array[String] = [
	"clear_stock_selection", "set_selected_monster", "set_selected_trap",
	"set_selected_item", "set_selected_egg", "set_selected_reserve",
	"set_selected_lock", "select_tab",
	"set_souls_tab_visible", "is_souls_tab_visible",
	"set_hoard", "set_souls", "set_phase", "set_status", "set_help",
	"show_results", "set_results_confirmed", "show_tutorial", "dismiss_tutorial",
	"is_tutorial_visible", "pulse_hoard", "pulse_egg_status",
	"hoard_screen_position", "reserve_card_screen_position",
]

const NODE_FIELDS: Array[String] = [
	"gold_label", "souls_label", "status_label", "help_label", "phase_label",
	"monster_rows", "monster_buttons", "monster_egg_buttons", "monster_egg_details",
	"trap_buttons", "item_buttons", "lock_button", "reserve_buttons",
	"tab_buttons", "action_button", "egg_status_label", "debug_button",
	"debug_endless_button", "results_prompt_label",
]


func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(17)
	var hud: Node = ctx.get("hud", null)
	_check(hud != null, "the façade contract has a HUD")
	if hud == null:
		_finish("HUD contract checks failed (no HUD).")
		return
	for signal_name in SIGNALS:
		_check(hud.has_signal(signal_name), "HUD keeps signal %s" % signal_name)
	for method_name in SETTERS:
		_check(hud.has_method(method_name), "HUD keeps API %s()" % method_name)
	for field_name in NODE_FIELDS:
		_check(hud.get(field_name) != null, "HUD keeps node field %s" % field_name)

	var souls_tab: Button = hud.tab_buttons[hud.TAB_SOULS]
	_check(not hud.is_souls_tab_visible(), "the store Souls tab starts hidden")
	_check(souls_tab != null and not souls_tab.visible, "the hidden Souls tab button is not drawn")
	hud.call("select_tab", hud.TAB_SOULS)
	_check(
		str(hud.get("_tab")) == hud.TAB_MONSTERS and not hud._soul_scroll.visible,
		"the hidden Souls id cannot be selected"
	)
	hud.call("set_souls_tab_visible", true)
	_check(hud.is_souls_tab_visible() and souls_tab.visible, "the view flag reveals the Souls tab")
	hud.call("select_tab", hud.TAB_SOULS)
	_check(
		str(hud.get("_tab")) == hud.TAB_SOULS and hud._soul_scroll.visible,
		"the revealed Souls tab opens"
	)
	hud.call("set_souls_tab_visible", false)
	_check(
		not souls_tab.visible and not hud._soul_scroll.visible
			and str(hud.get("_tab")) == hud.TAB_MONSTERS,
		"hiding the active Souls tab falls back to Monsters"
	)

	_check_selection(hud, "set_selected_monster", ["slime"], "monster", "_selected_monster_id", "slime")
	_check_selection(hud, "set_selected_trap", ["spike_pit"], "trap", "_selected_trap_id", "spike_pit")
	_check_selection(hud, "set_selected_item", ["whetstone"], "item", "_selected_item_id", "whetstone")
	_check_selection(hud, "set_selected_egg", ["slime_egg"], "egg", "_selected_egg_id", "slime_egg")
	_check_selection(hud, "set_selected_reserve", [99], "reserve", "_selected_reserve_id", 99)
	_check_selection(hud, "set_selected_lock", [], "lock", "", "")
	hud.call("clear_stock_selection")
	_check(str(hud.get("_selected_kind")) == "", "clearing leaves no stock armed")
	_finish("HUD contract checks passed (signals, API, nodes, selection mirrors).")


func _check_selection(
	hud: Node,
	method_name: String,
	args: Array,
	kind: String,
	id_field: String,
	expected_id: Variant
) -> void:
	hud.callv(method_name, args)
	_check(str(hud.get("_selected_kind")) == kind, "%s sets the kind" % method_name)
	if not id_field.is_empty():
		_check(hud.get(id_field) == expected_id, "%s sets %s" % [method_name, id_field])
