extends SceneTree

## Headless M3 acceptance check: the Hoard economy. Killing a hero pays a
## bounty into the same pile, a looting hero still takes its per-level share,
## and a clean escape pays nothing. The run-ending rules (hoard empty; the
## breach rule is currently disabled) are checked in `test_m3_scene.gd`.
## Run: godot --headless --path . --script res://tests/test_m3.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

var _failures: int = 0
var _data: Node = null
var _costs: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_data = root.get_node_or_null("DataDB")
	_check(_data != null, "DataDB autoload exists")
	_costs = {} if _data == null else _data.get_costs()
	if _data != null:
		_check(
			_data.get_theft_per_hero_level() >= 0
				and _data.get_bounty_per_hero_level() >= 0
				and _data.get_late_bounty_per_hero_level() >= 0
				and _data.get_bounty_reduced_from_level() >= 1,
			"the economy rates are usable"
		)
	_test_bounty_math()
	_test_combat_bounty()
	_test_escape_pays_nothing()
	_test_bounty_determinism()
	_finish()


func _loot() -> LootSystem:
	if _data == null:
		return LootSystemScript.new(0, 0)
	return LootSystemScript.new(
		_data.get_theft_per_hero_level(),
		_data.get_bounty_per_hero_level(),
		_data.get_bounty_reduced_from_level(),
		_data.get_late_bounty_per_hero_level()
	)


func _start_gold() -> int:
	if _data == null:
		return 0
	return maxi(0, _data.get_start_gold())


func _test_bounty_math() -> void:
	var run = DungeonRunScript.new(0, _start_gold())
	var loot = _loot()
	var start_gold: int = run.gold
	var theft_one: int = loot.theft_for(1)
	_check(theft_one == loot.theft_per_hero_level, "theft scales linearly from level one")
	_check(loot.theft_for(2) > theft_one, "theft grows with hero level")
	var early: int = loot.bounty_reduced_from_level - 1
	_check(
		loot.bounty_for(1) == loot.bounty_per_hero_level,
		"the early bounty uses the base rate"
	)
	_check(
		loot.bounty_for(early) == loot.bounty_per_hero_level * early,
		"the early bounty stays linear"
	)
	_check(
		loot.bounty_for(loot.bounty_reduced_from_level)
			== loot.bounty_per_hero_level * early + loot.late_bounty_per_hero_level,
		"the bounty growth tapers at the configured level"
	)
	_check(
		loot.bounty_for(DungeonRun.MAX_LEVEL)
			> loot.bounty_for(loot.bounty_reduced_from_level),
		"late bounties keep growing"
	)
	var payout: int = loot.pay_bounty(run, 2)
	_check(payout == loot.bounty_for(2), "pay_bounty returns the earned gold")
	_check(run.gold == start_gold + payout, "the bounty lands in the hoard")
	_check(loot.pay_bounty(run, 0) == 0, "a level-0 bounty pays nothing")
	_check(run.gold == start_gold + payout, "a zero bounty leaves the hoard alone")
	var broke = DungeonRunScript.new(0, 0)
	_check(loot.steal(broke, 2) == 0, "an empty hoard cannot be stolen from")
	_check(broke.gold == 0, "theft never drives the hoard negative")


func _test_combat_bounty() -> void:
	var graph = DungeonGraphScript.new()
	var defs: Dictionary = _defs()
	var skeleton_cost: int = int(defs["skeleton"].cost)
	var run = DungeonRunScript.new(0, maxi(_start_gold(), skeleton_cost + 1))
	var opening_gold: int = run.gold
	var build = BuildSystemScript.new(graph, run, _costs, defs)
	_check(build.place_monster(1, "skeleton"), "the bounty room gets a skeleton")
	_check(
		run.gold == opening_gold - skeleton_cost,
		"the skeleton's roster price leaves the hoard"
	)
	var hero = HeroStateScript.archetype(HeroStateScript.PEASANT, 2)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, _loot(), heroes)
	_check(sim.start(), "the bounty raid starts")
	var guard: int = 0
	while not sim.is_finished() and guard < 4000:
		sim.step()
		guard += 1
	_check(sim.is_finished(), "the bounty raid finishes")
	_check(hero.state == HeroStateScript.State.DOWNED, "the skeleton downs the level-2 peasant")
	_check(sim.kills == 1, "the sim records the kill")
	_check(sim.theft_total == 0, "a downed hero never loots")
	var expected_bounty: int = _loot().bounty_for(hero.level)
	_check(sim.bounty_total == expected_bounty, "the kill pays the hero's bounty")
	_check(
		run.gold == opening_gold - skeleton_cost + expected_bounty,
		"the skeleton price and the bounty net out"
	)
	_check(
		int(sim.summary().get("bounty", 0)) == expected_bounty,
		"the summary reports the bounty"
	)


func _test_escape_pays_nothing() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, _start_gold())
	var opening_gold: int = run.gold
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, _loot(), heroes)
	_check(sim.start(), "the empty-board raid starts")
	var guard: int = 0
	while not sim.is_finished() and guard < 3000:
		sim.step()
		guard += 1
	_check(hero.state == HeroStateScript.State.EXIT, "the peasant loots and leaves")
	var expected_theft: int = _loot().theft_for(hero.level)
	_check(sim.theft_total == expected_theft, "the escape takes the hero's share")
	_check(sim.bounty_total == 0, "an escaping hero pays no bounty")
	_check(run.gold == opening_gold - expected_theft, "only the theft leaves the hoard")


func _test_bounty_determinism() -> void:
	var first: Dictionary = _run_bounty_raid()
	var second: Dictionary = _run_bounty_raid()
	_check(first["summary"] == second["summary"], "the same raid produces the same summary")
	_check(
		int(first["summary"].get("bounty", 0)) == _loot().bounty_for(2),
		"the deterministic raid pays the configured bounty"
	)
	_check(int(first["gold"]) == int(second["gold"]), "the same raid leaves the same hoard")


func _run_bounty_raid() -> Dictionary:
	var graph = DungeonGraphScript.new()
	var defs: Dictionary = _defs()
	var skeleton_cost: int = int(defs["skeleton"].cost)
	var run = DungeonRunScript.new(0, maxi(_start_gold(), skeleton_cost + 1))
	var build = BuildSystemScript.new(graph, run, _costs, defs)
	build.place_monster(1, "skeleton")
	var hero = HeroStateScript.archetype(HeroStateScript.PEASANT, 2)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, _loot(), heroes)
	sim.start()
	var guard: int = 0
	while not sim.is_finished() and guard < 4000:
		sim.step()
		guard += 1
	return {"summary": sim.summary(), "gold": run.gold}


## Synthetic fixture for the bounty/combat check; the live §5 statline is
## validated by the scene tests, and this stays small for a deterministic fight.
func _defs() -> Dictionary:
	var defs: Dictionary = {}
	var skeleton = null if _data == null else _data.get_monster_def("skeleton")
	defs["skeleton"] = MonsterDefScript.from_dict({
		"id": "skeleton",
		"name": "skeleton" if skeleton == null else skeleton.display_name,
		"role": "tank", "hp": 30,
		"attack": 5, "speed": "med", "attack_interval": 1.0,
		"trait": "revives", "cost": 0 if skeleton == null else skeleton.cost, "regen": 1.0,
	})
	return defs


func _finish() -> void:
	if _failures == 0:
		print("M3 logic checks passed (hoard theft, tapered bounties, escape pays nothing).")
		quit(0)
	else:
		push_error("M3 logic checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
