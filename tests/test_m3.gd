extends SceneTree

## Headless M3 acceptance check: the Hoard economy. Killing a hero pays a
## bounty into the same pile (`10g x level` through L7, then
## `10g x 7 + 5g x (L - 7)` from L8, flagged §17), a looting hero still takes
## `7g x hero level`, and a clean
## escape pays nothing. The run-ending rules (hoard empty; the breach rule is
## currently disabled) are checked in `test_m3_scene.gd`.
## Run: godot --headless --path . --script res://tests/test_m3.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

const COSTS := {"corridor": 15}

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data = root.get_node_or_null("DataDB")
	_check(data != null, "DataDB autoload exists")
	if data != null:
		_check(data.get_theft_per_hero_level() == 7, "economy theft is 7g per hero level")
		_check(data.get_bounty_per_hero_level() == 10, "economy bounty is 10g per hero level")
		_check(
			data.get_bounty_reduced_from_level() == 8,
			"economy bounty growth drops from L8"
		)
		_check(
			data.get_late_bounty_per_hero_level() == 5,
			"economy late bounty grows 5g per hero level"
		)
	_test_bounty_math()
	_test_combat_bounty()
	_test_escape_pays_nothing()
	_test_bounty_determinism()
	_finish()


func _test_bounty_math() -> void:
	var run = DungeonRunScript.new(0, 100)
	var loot = LootSystemScript.new(7, 10, 8, 5)
	_check(loot.theft_for(1) == 7, "a level-1 theft is 7g")
	_check(loot.bounty_for(1) == 10, "a level-1 bounty is 10g")
	_check(loot.bounty_for(5) == 50, "a level-5 bounty is 50g")
	_check(loot.bounty_for(7) == 70, "bounty growth is linear through L7")
	_check(loot.bounty_for(8) == 75, "the bounty growth drops from L8")
	_check(loot.bounty_for(20) == 135, "a level-20 bounty is 135g")
	_check(loot.pay_bounty(run, 2) == 20, "pay_bounty returns the earned gold")
	_check(run.gold == 120, "the bounty lands in the hoard")
	_check(loot.pay_bounty(run, 0) == 0, "a level-0 bounty pays nothing")
	_check(run.gold == 120, "a zero bounty leaves the hoard alone")
	var broke = DungeonRunScript.new(0, 0)
	_check(loot.steal(broke, 2) == 0, "an empty hoard cannot be stolen from")
	_check(broke.gold == 0, "theft never drives the hoard negative")


func _test_combat_bounty() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, "skeleton"), "the bounty room gets a skeleton")
	_check(run.gold == 85, "the skeleton costs 35g")
	var hero = HeroStateScript.archetype(HeroStateScript.PEASANT, 2)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the bounty raid starts")
	var guard: int = 0
	while not sim.is_finished() and guard < 4000:
		sim.step()
		guard += 1
	_check(sim.is_finished(), "the bounty raid finishes")
	_check(hero.state == HeroStateScript.State.DOWNED, "the skeleton downs the level-2 peasant")
	_check(sim.kills == 1, "the sim records the kill")
	_check(sim.theft_total == 0, "a downed hero never loots")
	_check(sim.bounty_total == 20, "the level-2 kill pays a 20g bounty")
	_check(run.gold == 105, "the 35g skeleton and the 20g bounty net out")
	_check(int(sim.summary().get("bounty", 0)) == 20, "the summary reports the bounty")


func _test_escape_pays_nothing() -> void:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var hero = HeroStateScript.peasant(1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the empty-board raid starts")
	var guard: int = 0
	while not sim.is_finished() and guard < 3000:
		sim.step()
		guard += 1
	_check(hero.state == HeroStateScript.State.EXIT, "the peasant loots and leaves")
	_check(sim.theft_total == 7, "the escape steals 7g")
	_check(sim.bounty_total == 0, "an escaping hero pays no bounty")
	_check(run.gold == 113, "only the theft leaves the hoard")


func _test_bounty_determinism() -> void:
	var first: Dictionary = _run_bounty_raid()
	var second: Dictionary = _run_bounty_raid()
	_check(first["summary"] == second["summary"], "the same raid produces the same summary")
	_check(int(first["summary"].get("bounty", 0)) == 20, "the deterministic raid pays the same bounty")
	_check(int(first["gold"]) == int(second["gold"]), "the same raid leaves the same hoard")


func _run_bounty_raid() -> Dictionary:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	build.place_monster(1, "skeleton")
	var hero = HeroStateScript.archetype(HeroStateScript.PEASANT, 2)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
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
	defs["skeleton"] = MonsterDefScript.from_dict({
		"id": "skeleton", "name": "Skeleton", "role": "tank", "hp": 30,
		"attack": 5, "speed": "med", "attack_interval": 1.0,
		"trait": "revives", "cost": 35, "regen": 1.0,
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
