extends TestBase

## Phase 0 characterization: HUD's public surface is the façade contract that
## the later HUD split must preserve — signals, setters, and test-visible nodes.

const SIGNALS: Array[String] = [
	"monster_pressed", "trap_pressed", "item_pressed", "egg_pressed",
	"reserve_pressed", "lock_pressed", "soul_unlock_pressed",
	"seed_copy_pressed", "action_pressed", "new_run_pressed", "endless_pressed",
	"speed_pressed", "debug_jump_pressed", "debug_endless_pressed",
	"debug_save_load_pressed", "debug_save_clear_pressed",
]

const SETTERS: Array[String] = [
	"clear_stock_selection", "set_selected_monster", "set_selected_trap",
	"set_selected_item", "set_selected_egg", "set_selected_reserve",
	"set_selected_lock", "select_tab",
	"set_soul_layer_open", "open_soul_layer", "close_soul_layer",
	"toggle_soul_layer", "is_soul_layer_open",
	"set_hoard", "set_souls", "set_phase", "set_status", "set_hover_status", "set_help",
	"show_results", "set_results_confirmed", "show_tutorial", "dismiss_tutorial",
	"is_tutorial_visible", "pulse_hoard", "pulse_egg_status",
	"set_saved_profile", "hoard_screen_position", "reserve_card_screen_position",
	"set_speed_multiplier", "set_debug_visible", "toggle_debug_visible",
	"is_debug_visible",
]

const NODE_FIELDS: Array[String] = [
	"gold_label", "souls_label", "status_label", "help_label", "phase_label",
	"monster_rows", "monster_buttons", "monster_egg_buttons", "monster_egg_details",
	"trap_buttons", "item_buttons", "lock_button", "lock_detail_label", "reserve_buttons",
	"egg_list", "egg_description_label",
	"tab_buttons", "unlock_layer_button", "soul_list", "seed_card_label",
	"seed_copy_button", "action_button", "egg_status_label", "speed_button",
	"debug_button", "debug_endless_button", "debug_save_load_button",
	"debug_save_clear_button",
	"saved_totals_label", "results_prompt_label",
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

	_check(hud.tab_buttons.size() == 4, "the sidebar registers four stock tabs")
	_check(hud.tab_buttons.has(hud.TAB_EGGS), "the EGGS tab is registered beside UNLOCKS")
	_check(
		not hud.get_script().get_script_constant_map().has("TAB_SOULS"),
		"the retired Souls tab constant is gone"
	)
	var unlock_button: Button = hud.unlock_layer_button
	_check(unlock_button != null, "the drawer has its own button")
	_check(not hud.is_soul_layer_open(), "the UNLOCKS layer starts closed")
	_check(
		hud.soul_list != null and not hud.soul_list.is_visible_in_tree(),
		"the vault list starts hidden"
	)
	hud.call("open_soul_layer")
	_check(
		hud.is_soul_layer_open() and hud.soul_list.is_visible_in_tree()
			and not hud._card_scroll.visible,
		"opening the drawer shows unlocks instead of stock"
	)
	hud.call("select_tab", hud.TAB_TRAPS)
	_check(
		not hud.is_soul_layer_open() and hud._trap_scroll.visible
			and not hud.soul_list.is_visible_in_tree(),
		"a stock tab closes the drawer"
	)
	hud.call("toggle_soul_layer")
	_check(hud.is_soul_layer_open(), "toggle opens a closed drawer")
	hud.call("close_soul_layer")
	_check(not hud.is_soul_layer_open(), "close leaves the drawer closed")

	_check_selection(hud, "set_selected_monster", ["slime"], "monster", "_selected_monster_id", "slime")
	_check_selection(hud, "set_selected_trap", ["spike_pit"], "trap", "_selected_trap_id", "spike_pit")
	_check_selection(hud, "set_selected_item", ["whetstone"], "item", "_selected_item_id", "whetstone")
	_check_selection(hud, "set_selected_egg", ["slime_egg"], "egg", "_selected_egg_id", "slime_egg")
	_check_selection(hud, "set_selected_reserve", [99], "reserve", "_selected_reserve_id", 99)
	_check_selection(hud, "set_selected_lock", [], "lock", "", "")
	hud.call("clear_stock_selection")
	_check(str(hud.get("_selected_kind")) == "", "clearing leaves no stock armed")

	var lock_card: Button = hud.lock_button
	var lock_detail: Label = hud.lock_detail_label
	_check(not lock_detail.visible, "the lock warning starts collapsed")
	lock_card.mouse_entered.emit()
	_check(lock_detail.visible, "hovering the lock card expands its placement warning")
	lock_card.mouse_exited.emit()
	_check(not lock_detail.visible, "leaving the lock card collapses the warning")

	hud.call("set_status", "normal feed")
	hud.call("set_hover_status", "hovered monster stats")
	_check(
		hud.status_label.text == "hovered monster stats",
		"a monster hover overrides the bottom-left console"
	)
	hud.call("set_hover_status", "")
	_check(
		hud.status_label.text == "normal feed",
		"leaving the monster restores the normal console feed"
	)
	var slime_stats: Label = hud.monster_descriptions.get("slime", null)
	var stat_text: String = "" if slime_stats == null else slime_stats.text
	_check(slime_stats != null, "the slime row keeps its stat footer")
	_check(stat_text.contains("ATK SPD:"), "the footer spells out ATK SPD")
	_check(stat_text.contains("HP REGEN:"), "the footer spells out HP REGEN")
	_check(not stat_text.contains("ROF:"), "the old ROF abbreviation is gone")
	_finish("HUD contract checks passed (signals, API, nodes, selection mirrors, lock hover, console hover, stat labels).")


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
