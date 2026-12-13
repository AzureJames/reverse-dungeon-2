extends TestBase

## The Hoard/health lesson: the first paid BUILD purchase explains that the one
## gold pool both builds defenses and absorbs theft, and the first drop into the
## danger band repeats the same card later in the run. Both are one-shot per run.
## Run: godot --headless --path . --script res://tests/test_hoard_tutorial_scene.gd

const HOARD_TITLE: String = "THE HOARD IS YOUR HEALTH"
const HOARD_BODY: String = (
	"Your gold is your health. Spend it to build monsters, traps, and rooms — "
	+ "heroes steal what's left, and an empty hoard ends the run."
)


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(31)
	var state: Node = boot.get("state", null)
	var dungeon: Node = boot.get("dungeon", null)
	var hud: Node = boot.get("hud", null)
	if state == null or dungeon == null or hud == null:
		_finish("Hoard tutorial checks failed (no dungeon).")
		return

	# The boot card is unrelated; clear it so only a purchase can show a card.
	hud.reset_tutorials()
	_check(not hud.is_tutorial_visible(), "no tutorial is live before the first purchase")

	_check(state.build.buy_corridor(0, 3), "the first purchase buys a corridor")
	_check(hud.is_tutorial_visible(), "the first paid purchase shows the Hoard lesson")
	_check(hud.tutorial_title.text == HOARD_TITLE, "the purchase card is titled THE HOARD IS YOUR HEALTH")
	_check(hud.tutorial_body.text == HOARD_BODY, "the purchase card explains spending and theft")
	hud.dismiss_tutorial()
	_check(not hud.is_tutorial_visible(), "the purchase card can be dismissed")

	_check(state.build.buy_corridor(3, 4), "a second purchase is legal")
	_check(not hud.is_tutorial_visible(), "the first-purchase card does not repeat")

	# Spend down into the danger band: the same lesson returns at the warning moment.
	_check(
		state.run.spend(state.run.gold - 20),
		"the test can leave the Hoard in the danger band"
	)
	_check(hud.is_tutorial_visible(), "dropping to the danger band shows the Hoard lesson")
	_check(hud.tutorial_title.text == HOARD_TITLE, "the danger card keeps the same title")
	_check(hud.tutorial_body.text == HOARD_BODY, "the danger card keeps the same copy")
	hud.dismiss_tutorial()

	_check(state.run.spend(20), "the Hoard can be emptied in BUILD")
	_check(not hud.is_tutorial_visible(), "the danger card is one-shot per run")

	# A fresh run re-arms both moments through the normal new-run reset.
	dungeon._start_new_run()
	_check(not hud.is_tutorial_visible(), "a fresh run starts with no live card")
	_check(state.build.buy_corridor(0, 3), "the fresh run can make its first purchase")
	_check(hud.is_tutorial_visible(), "a fresh run re-arms the first-purchase lesson")
	_check(hud.tutorial_title.text == HOARD_TITLE, "the re-armed card keeps the Hoard title")

	_finish("Hoard tutorial checks passed (first purchase + low Hoard, one-shot per run).")
