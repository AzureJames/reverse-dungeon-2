extends TestBase

## Debug-jump button checks: a tiny HUD control jumps straight to the final
## regular level with a fixed 6000g Hoard from BUILD, a live RAID, and an
## endless continuation. The board, seed, Souls, and vault survive; endless and
## run-end state are cleared so the normal L20 boss rules apply again.
## Run: godot --headless --path . --script res://tests/test_debug_jump_scene.gd

## Headless --script tests compile before autoloads are registered, so expected
## values and phase ints are literals here. Naming GameState/HUD in this file
## would force their dependent scripts to compile outside the project context.
const EXPECTED_LEVEL: int = 20
const EXPECTED_ENDLESS_LEVEL: int = 21
const EXPECTED_ENDLESS_PARTY: int = 6
const EXPECTED_GOLD: int = 6000
const VISIBLE_TEXT_FLOOR: int = 12


func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(4242)
	var state: Node = ctx.get("state", null)
	var hud: Node = ctx.get("hud", null)
	var dungeon: Node = ctx.get("dungeon", null)
	if state == null or hud == null or dungeon == null:
		_finish()
		return
	var controller: Node = dungeon
	controller.set_process(false)

	var debug: Button = hud.get("debug_button")
	_check(debug != null, "the HUD owns a debug jump button")
	if debug == null:
		_finish()
		return
	_check(debug.get_parent() == hud, "the debug button lives at HUD level")
	_check(debug.text == "DBG L20", "the debug button has compact copy")
	_check(debug.tooltip_text.contains("6000g"), "the tooltip names the stipend")
	_check(debug.visible, "the debug button is available in BUILD")
	_check(debug.focus_mode == Control.FOCUS_NONE, "the debug button never steals focus")
	_check(
		int(debug.get_theme_font_size("font_size")) >= VISIBLE_TEXT_FLOOR,
		"the tiny button still respects the visible-text floor"
	)
	_check(
		debug.size.x <= 80.0 and debug.size.y <= 32.0,
		"the button stays tiny"
	)

	var debug_endless: Button = hud.get("debug_endless_button")
	_check(debug_endless != null, "the HUD owns a direct endless debug button")
	if debug_endless == null:
		_finish()
		return
	_check(debug_endless.get_parent() == hud, "the endless debug button lives at HUD level")
	_check(debug_endless.text == "DBG ENDLESS", "the endless debug button has compact copy")
	_check(debug_endless.tooltip_text.contains("level 21"), "the endless tooltip names L21")
	_check(debug_endless.visible, "the endless debug button is available in BUILD")
	_check(debug_endless.focus_mode == Control.FOCUS_NONE, "the endless debug button never steals focus")
	_check(
		int(debug_endless.get_theme_font_size("font_size")) >= VISIBLE_TEXT_FLOOR,
		"the endless debug button respects the visible-text floor"
	)
	_check(
		debug_endless.size.x <= 120.0 and debug_endless.size.y <= 32.0,
		"the endless debug button stays tiny"
	)

	# A placed defender and the run identity survive the jump.
	var seed_at_start: int = int(state.run.run_seed)
	var souls_at_start: int = int(state.run.souls)
	var board: Object = state.graph
	_check(state.build.place_monster(1, "slime"), "a slime is placed before the jump")
	debug.pressed.emit()
	_check(state.phase == state.Phase.BUILD, "the jump lands in BUILD")
	_check(int(state.run.level) == EXPECTED_LEVEL, "the jump sets level 20")
	_check(int(state.run.gold) == EXPECTED_GOLD, "the jump sets 6000g")
	_check(not state.run.endless, "the jump clears endless mode")
	_check(int(state.run.run_seed) == seed_at_start, "the jump preserves the seed")
	_check(int(state.run.souls) == souls_at_start, "the jump preserves banked Souls")
	_check(state.graph == board, "the jump preserves the same board")
	var room: RoomState = state.graph.get_room(1)
	_check(room != null and room.monsters.size() == 1, "placed defenders survive")
	_check(hud.phase_label.text == "BUILD · 20", "the phase chip follows the jump")
	_check("Debug" in hud.status_label.text, "the status names the debug jump")

	# A live raid is abandoned cleanly rather than left ticking under BUILD.
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the final raid starts")
	debug.pressed.emit()
	_check(state.phase == state.Phase.BUILD, "the jump interrupts the raid into BUILD")
	_check(state.raid == null, "the live raid is cleared")
	_check(int(state.run.level) == EXPECTED_LEVEL, "the interrupted raid still jumps to L20")
	_check(int(state.run.gold) == EXPECTED_GOLD, "the interrupted raid still pays 6000g")

	# Victory -> endless is rolled back to a fresh regular L20 attempt.
	state.run.level = EXPECTED_LEVEL
	state.run.gold = 1000
	controller._handle_space()
	for hero in state.raid.heroes:
		state.raid._down_hero(hero)
	TestHelpers.step_raid_to_end(state)
	_check(
		state.phase == state.Phase.RUN_END and str(state.end_reason) == "win",
		"the L20 win is reached before the endless jump"
	)
	_check(state.continue_endless(), "the victory continues into endless")
	_check(state.run.endless and int(state.run.level) == 21, "endless starts at L21")
	debug.pressed.emit()
	_check(state.phase == state.Phase.BUILD, "the jump returns from endless to BUILD")
	_check(not state.run.endless, "the jump clears the endless flag")
	_check(int(state.run.level) == EXPECTED_LEVEL, "the jump returns to L20")
	_check(int(state.run.gold) == EXPECTED_GOLD, "the jump resets the Hoard")
	_check(str(state.end_reason) == "" and int(state.last_souls_award) == 0, "run-end state is cleared")
	_check(not hud.get("endless_button").visible, "the win button hides after the jump")

	# The second shortcut enters endless directly, without a VICTORY beat or a
	# second Souls award, and hands the next wave to the six-hero endless spawner.
	var seed_before_endless: int = int(state.run.run_seed)
	var souls_before_endless: int = int(state.run.souls)
	var board_before_endless: Object = state.graph
	debug_endless.pressed.emit()
	_check(state.phase == state.Phase.BUILD, "the endless shortcut lands in BUILD")
	_check(state.run.endless, "the endless shortcut sets the endless flag")
	_check(int(state.run.level) == EXPECTED_ENDLESS_LEVEL, "the endless shortcut sets L21")
	_check(int(state.run.gold) == EXPECTED_GOLD, "the endless shortcut pays the same stipend")
	_check(int(state.run.run_seed) == seed_before_endless, "the endless shortcut preserves the seed")
	_check(int(state.run.souls) == souls_before_endless, "the endless shortcut pays no extra Souls")
	_check(state.graph == board_before_endless, "the endless shortcut preserves the board")
	_check(int(state.last_souls_award) == 0, "the endless shortcut keeps the award cleared")
	_check(str(state.end_reason) == "", "the endless shortcut clears run-end state")
	_check(hud.phase_label.text == "BUILD · 21", "the phase chip follows the endless jump")
	_check("Debug endless" in hud.status_label.text, "the status names the endless jump")
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the endless jump starts its next wave")
	_check(
		state.raid != null and state.raid.heroes.size() == EXPECTED_ENDLESS_PARTY,
		"the endless jump spawns a six-hero endless party"
	)

	_finish("Debug jump checks passed (L20 + direct endless buttons, preserved run, clean phase resets).")
