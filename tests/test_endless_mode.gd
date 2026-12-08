extends TestBase

## Endless-mode rule checks: the L20 victory continues in the same run at level
## 21, waves are six seeded non-boss heroes with compounding HP/ATK, and
## bounty/theft/Souls rewards stay at their L20 values. Regular 20-level waves,
## bosses, and the capped advance path are untouched.
## Run: godot --headless --path . --script res://tests/test_endless_mode.gd


func _run() -> void:
	var state: Node = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	state.new_run(4242)

	var win_state: Dictionary = _reach_victory(state)
	var gold_at_win: int = int(win_state["gold"])
	var souls_at_win: int = int(win_state["souls"])
	var seed_at_win: int = int(win_state["seed"])
	_check(int(state.run.level) == DungeonRun.MAX_LEVEL, "the regular run reaches L20")
	_check(state.run.endless == false, "a regular run is not endless before continuing")
	_check(state.phase == state.Phase.RUN_END and str(state.end_reason) == "win", "the L20 boss is downed")

	# The win screen can only continue once; the fresh BUILD cannot re-enter it.
	_check(state.continue_endless(), "ENDLESS continues the victory")
	_check(state.phase == state.Phase.BUILD, "ending returns to the same BUILD board")
	_check(int(state.run.level) == DungeonRun.ENDLESS_START_LEVEL, "endless starts at level 21")
	_check(state.run.endless, "the run is marked endless")
	_check(int(state.run.gold) == gold_at_win, "the Hoard carries into endless")
	_check(int(state.run.souls) == souls_at_win, "the win Souls stay banked")
	_check(int(state.run.run_seed) == seed_at_win, "the run seed is unchanged")
	_check(str(state.end_reason) == "" and int(state.last_souls_award) == 0, "continuing pays no extra Souls")
	_check(state.raid == null, "the old raid is cleared")
	_check(not state.continue_endless(), "BUILD refuses another endless continuation")

	# L21: six random non-boss heroes on a compounding statline, rewards capped.
	_check(state.start_raid(), "the endless raid starts from BUILD")
	_check(state.raid != null, "the endless raid exists")
	if state.raid == null:
		_finish("Endless mode checks failed (no raid).")
		return
	var wave: Array[HeroState] = state.raid.heroes
	var loot: LootSystem = state.raid.loot
	_check(loot != null, "the endless raid carries economy rates for capped rewards")
	if loot == null:
		_finish("Endless mode checks failed (no economy rates).")
		return
	_check(wave.size() == WaveSpawner.ENDLESS_PARTY_SIZE, "endless fields six heroes")
	_check(TestHelpers.all_at_level(wave, DungeonRun.ENDLESS_START_LEVEL), "the wave carries level 21")
	var has_boss: bool = false
	var has_elite: bool = false
	for hero in wave:
		has_boss = has_boss or hero.is_boss
		has_elite = has_elite or hero.elite
	_check(not has_boss, "endless waves have no fixed bosses")
	_check(not has_elite, "endless waves have no L16-L19 elites")
	_check(_stats_match(wave, DungeonRun.ENDLESS_START_LEVEL), "L21 stats use the endless scale")

	var first_scale: float = HeroState.endless_scale_for(DungeonRun.ENDLESS_START_LEVEL)
	var next_scale: float = HeroState.endless_scale_for(DungeonRun.ENDLESS_START_LEVEL + 1)
	_check(
		first_scale > 1.0
			and TestHelpers.approx(
				next_scale, first_scale * HeroState.ENDLESS_SCALE_PER_LEVEL, 0.0001
			),
		"endless stats compound by the model's per-level scale"
	)

	# Rewards use the capped hero level even though the statline keeps climbing.
	var capped_bounty: int = loot.bounty_for(DungeonRun.MAX_LEVEL)
	var capped_theft: int = loot.theft_for(DungeonRun.MAX_LEVEL)
	_check(wave[0].reward_level() == DungeonRun.MAX_LEVEL, "endless rewards use the L20 cap")
	var bounty_before: int = int(state.run.gold)
	state.raid._down_hero(wave[0])
	_check(
		int(state.run.gold) == bounty_before + capped_bounty,
		"an endless bounty pays the capped L20 rate"
	)
	_check(
		int(state.raid.bounty_total) == capped_bounty,
		"the bounty total records the capped rate"
	)
	var theft_before: int = int(state.run.gold)
	state.raid._loot(wave[1])
	_check(
		int(wave[1].theft_gold) == capped_theft * 2
			and int(state.run.gold) == theft_before - capped_theft * 2,
		"an endless hero steals double the capped L20 rate"
	)

	# Same seed + level replays the same six-hero party; stats rise each level.
	var a: Array[HeroState] = WaveSpawner.spawn_endless(23, seed_at_win)
	var b: Array[HeroState] = WaveSpawner.spawn_endless(23, seed_at_win)
	_check(_same_party(a, b), "endless draws replay from run seed + level")
	_check(_stats_match(a, 23), "L23 stats compound three endless steps")
	_check(not _same_party(a, WaveSpawner.spawn_endless(24, seed_at_win)), "each endless level rerolls")

	# Endless levels keep climbing after RESULTS, and a later loss pays the cap.
	_check(int(state.run.advance_level()) == DungeonRun.ENDLESS_START_LEVEL + 1, "endless advances past 20")
	for hero in state.raid.heroes:
		hero.state = HeroState.State.DOWNED
	state.run.gold = 0
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "an empty Hoard still ends an endless run")
	_check(str(state.end_reason) == "hoard_empty", "the endless loss reports the Hoard")
	var capped_loss_souls: int = RunScoring.souls_award(DungeonRun.MAX_LEVEL, "loss")
	_check(
		int(state.last_souls_award) == capped_loss_souls,
		"an endless loss pays the capped L20 loss award"
	)
	_check(
		int(state.run.souls) == souls_at_win + capped_loss_souls,
		"the endless loss adds only the capped award"
	)

	_finish("Endless mode checks passed (continuation, seeded six-hero waves, compounding stats, capped rewards).")


func _reach_victory(state: Node) -> Dictionary:
	state.run.level = DungeonRun.MAX_LEVEL
	state.run.gold = 1000
	_check(state.start_raid(), "the L20 raid starts")
	for hero in state.raid.heroes:
		state.raid._down_hero(hero)
	TestHelpers.step_raid_to_end(state)
	return {
		"gold": state.run.gold,
		"souls": state.run.souls,
		"seed": state.run.run_seed,
	}


func _stats_match(wave: Array[HeroState], level: int) -> bool:
	var multiplier: float = HeroState.endless_scale_for(level)
	for hero in wave:
		var base: HeroState = HeroState.archetype(hero.def_id, HeroState.MAX_LEVEL)
		var expected_hp: int = maxi(1, roundi(float(base.max_hp) * multiplier))
		var expected_attack: int = maxi(1, roundi(float(base.attack) * multiplier))
		if (
			int(hero.endless_depth) != level - HeroState.MAX_LEVEL
			or int(hero.max_hp) != expected_hp
			or int(hero.attack) != expected_attack
		):
			return false
	return true


func _same_party(a: Array[HeroState], b: Array[HeroState]) -> bool:
	if a.size() != b.size():
		return false
	for index in a.size():
		if (
			a[index].def_id != b[index].def_id
			or a[index].max_hp != b[index].max_hp
			or a[index].attack != b[index].attack
		):
			return false
	return true
