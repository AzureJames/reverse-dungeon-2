extends TestBase

## L12 BUILD onboarding check: returning from L11 teaches the Turtle Knight
## armor counter exactly once, with the centre-screen ARMOR card's exact copy.
## Run: godot --headless --path . --script res://tests/test_tutorial_scene.gd

const ARMOR_TITLE: String = "ARMOR"
const ARMOR_BODY: String = (
	"Turtle Knights are heavily armored, make sure you have something with "
	+ "armor penetration..."
)


func _run() -> void:
	var booted: Dictionary = await boot_dungeon()
	var state: Node = booted.get("state", null)
	var dungeon: Node = booted.get("dungeon", null)
	var hud: Node = booted.get("hud", null)
	if state == null or dungeon == null or hud == null:
		_finish("L12 tutorial checks failed (no dungeon).")
		return

	# The boot card is unrelated; clear it so only the L12 hint can be observed.
	hud.reset_tutorials()
	_check(not hud.is_tutorial_visible(), "no tutorial is live before L12")

	_return_from_level(11, state, dungeon)
	_check(state.phase == state.Phase.BUILD, "RESULTS returns to BUILD")
	_check(int(state.run.level) == 12, "the returned board is armed for L12")
	_check(hud.is_tutorial_visible(), "the L12 BUILD return shows a tutorial")
	_check(hud.tutorial_title.text == ARMOR_TITLE, "the L12 card is titled ARMOR")
	_check(hud.tutorial_body.text == ARMOR_BODY, "the L12 card uses the armor copy")

	hud.dismiss_tutorial()
	_check(not hud.is_tutorial_visible(), "the ARMOR card can be dismissed")

	_return_from_level(11, state, dungeon)
	_check(int(state.run.level) == 12, "a second L11->L12 return reaches BUILD again")
	_check(not hud.is_tutorial_visible(), "the ARMOR card is one-shot")

	_finish("L12 armor tutorial checks passed.")


func _return_from_level(level: int, state: Node, dungeon: Node) -> void:
	state.run.level = level
	state._set_phase(state.Phase.RESULTS)
	dungeon._begin_results_exit()
	_check(dungeon._confirm_results(), "RESULTS accepts the click-to-continue")
	dungeon._finish_results()
