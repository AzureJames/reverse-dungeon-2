extends TestBase

## Headless check for the opt-in demo flag (`[demo] enabled` / `demo.enabled`):
## the run wins after L5 and run end pays 0 Souls; normal rules are unchanged when
## the flag is off. Pure presentation/config wrapper over GameState rules.
## Run: godot --headless --path . --script res://tests/test_demo_mode.gd

const FLAG_KEY: String = "demo.enabled"


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(17)
	var state: Node = boot.get("state", null)
	var dungeon: Node = boot.get("dungeon", null)
	var hud: Node = boot.get("hud", null)
	_check(state != null and dungeon != null and hud != null, "the dungeon boots")
	if state == null or dungeon == null or hud == null:
		_finish()
		return
	var original: Variant = ProjectSettings.get_setting(FLAG_KEY, null)
	ProjectSettings.set_setting(FLAG_KEY, false)
	_check(not state.is_demo_mode(), "demo mode is off by default")

	# Normal rules: L5 is not a win, and a run-end win still pays Souls.
	state.new_run(17)
	state.run.level = 5
	_check(state._run_end_reason({}) == "", "without the demo flag L5 does not win")
	state.run.level = DungeonRun.MAX_LEVEL
	_check(state._run_end_reason({}) == "win", "without the demo flag L20 still wins")
	var normal_award: int = state._award_souls("win")
	_check(normal_award == RunScoring.souls_award(DungeonRun.MAX_LEVEL, "win"), "normal wins pay Souls")
	state.run.souls -= normal_award

	# Demo mode on: L4 is still a normal raid, L5 wins even with an empty Hoard,
	# and no Souls are paid at run end.
	ProjectSettings.set_setting(FLAG_KEY, true)
	_check(state.is_demo_mode(), "the demo flag turns demo mode on")
	state.new_run(17)
	state.run.level = 4
	state.run.gold = 50
	_check(state._run_end_reason({}) == "", "demo mode does not win before L5")
	var souls_before: int = int(state.run.souls)
	state.run.level = 5
	state.run.gold = 0
	_check(state._run_end_reason({}) == "win", "demo mode wins at L5")
	_check(state._award_souls("win") == 0, "demo mode pays no Souls on a win")
	_check(int(state.run.souls) == souls_before, "the Souls total is untouched")

	# Full end-of-raid path: ready L5 with an empty Hoard, down all heroes, then
	# step to the end and confirm VICTORY with zero award and no endless button.
	dungeon._handle_space()
	_check(state.phase == state.Phase.RAID, "the demo L5 raid starts")
	if state.raid == null:
		ProjectSettings.set_setting(FLAG_KEY, original)
		_finish()
		return
	for hero in state.raid.heroes:
		hero.state = HeroState.State.DOWNED
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "the demo L5 raid ends the run")
	_check(state.end_reason == "win", "the demo run ends in VICTORY")
	_check(int(state.last_souls_award) == 0, "the demo run end awards 0 Souls")
	_check(int(state.run.souls) == souls_before, "the demo victory adds no Souls")
	_check(not hud.endless_button.visible, "ENDLESS MODE stays hidden in demo mode")
	_check(not state.continue_endless(), "continue_endless refuses in demo mode")

	ProjectSettings.set_setting(FLAG_KEY, original)
	var section_key: String = "demo/enabled"
	var section_before: Variant = ProjectSettings.get_setting(section_key, null)
	ProjectSettings.set_setting(section_key, true)
	_check(state.is_demo_mode(), "the [demo] enabled section spelling works")
	ProjectSettings.set_setting(section_key, section_before)
	_finish("Demo mode checks passed (L5 victory, 0 Souls, no endless mode).")
