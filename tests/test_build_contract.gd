extends TestBase

## Phase 0 characterization: controller and HUD keep one visible selection, and
## the ghost preview agrees with the phase/hover state. Phase 1 adds the shared
## BuildSelection object and authoritative predicates behind this surface.

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(17)
	var dungeon: Node = ctx.get("dungeon", null)
	var hud: Node = ctx.get("hud", null)
	_check(dungeon != null and hud != null, "build contract boots the dungeon")
	if dungeon == null or hud == null:
		_finish("Build contract checks failed (no dungeon/HUD).")
		return
	var overlay: Node = dungeon.get_node_or_null("BuildOverlay")
	_check(overlay != null, "the build overlay exists")
	if overlay == null:
		_finish("Build contract checks failed (no overlay).")
		return

	dungeon.hovered_room = 1
	_check_pick(dungeon, hud, "_select_monster", ["slime"], "monster", "selected_monster_id", "_selected_monster_id", "slime", overlay, "monster")
	_check_pick(dungeon, hud, "_select_trap", ["spike_pit"], "trap", "selected_trap_id", "_selected_trap_id", "spike_pit", overlay, "trap")
	_check_pick(dungeon, hud, "_select_item", ["whetstone"], "item", "selected_item_id", "_selected_item_id", "whetstone", overlay, "")
	_check_pick(dungeon, hud, "_select_egg", ["slime_egg"], "egg", "selected_egg_id", "_selected_egg_id", "slime_egg", overlay, "egg")
	_check_pick(dungeon, hud, "_select_lock", [], "lock", "", "", "", overlay, "")
	_check(
		dungeon.pending_lock_edge == DungeonGraph.INVALID_EDGE,
		"arming the lock card starts with no staged corridor"
	)

	dungeon.call("clear_stock_selection")
	_check(str(dungeon.get("selected_kind")) == "", "clearing resets the controller kind")
	_check(str(hud.get("_selected_kind")) == "", "clearing resets the HUD kind")
	_finish("Build contract checks passed (selection mirrors and ghost kinds).")


func _check_pick(
	dungeon: Node,
	hud: Node,
	method_name: String,
	args: Array,
	kind: String,
	controller_field: String,
	hud_field: String,
	expected_id: Variant,
	overlay: Node,
	ghost_kind: String
) -> void:
	dungeon.callv(method_name, args)
	_check(str(dungeon.get("selected_kind")) == kind, "%s sets controller kind" % method_name)
	_check(str(hud.get("_selected_kind")) == kind, "%s sets HUD kind" % method_name)
	if not controller_field.is_empty():
		_check(dungeon.get(controller_field) == expected_id, "%s sets %s" % [method_name, controller_field])
	if not hud_field.is_empty():
		_check(hud.get(hud_field) == expected_id, "%s mirrors %s to HUD" % [method_name, hud_field])
	dungeon.call("_update_build_ghost")
	_check(str(overlay.get("ghost_kind")) == ghost_kind, "%s sets ghost kind %s" % [method_name, ghost_kind])
