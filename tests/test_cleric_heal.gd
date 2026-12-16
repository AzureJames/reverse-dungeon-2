extends TestBase

## Headless check for the cleric's swap: when a living non-cleric ally shares its
## room, the cleric heals that ally for its ATK instead of damaging a defender.
## Cap at max HP, no cleric-to-cleric healing, no cross-room healing, and the
## normal attack cooldown still applies. A lone cleric attacks as before. A heal
## reuses the attack action cue so the attack clip plays.
## Run: godot --headless --path . --script res://tests/test_cleric_heal.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

const COSTS := {"corridor": 10}

class Capture:
	var heals: Array[Dictionary] = []
	var attacks: Array[Dictionary] = []

	func heal(hero_id: int, room_id: int, amount: int) -> void:
		heals.append({"hero_id": hero_id, "room_id": room_id, "amount": amount})

	func attack(
		hero_id: int, room_id: int, def_id: String, is_boss: bool
	) -> void:
		attacks.append({
			"hero_id": hero_id, "room_id": room_id,
			"def_id": def_id, "is_boss": is_boss,
		})


func _run() -> void:
	_test_heal_cap_and_cooldown()
	_test_lone_cleric_attacks()
	_test_room_and_cleric_exclusions()
	_test_apply_heal_guards()
	_finish("Cleric heal checks passed (flat ATK, action cue, capped, room-gated).")


func _test_heal_cap_and_cooldown() -> void:
	var fixture: Dictionary = _fixture(HeroStateScript.FIGHTER)
	var cleric: HeroState = fixture.cleric
	var ally: HeroState = fixture.ally
	var slime: MonsterState = fixture.slime
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	ally.hp = 10

	sim.call("_fight", cleric)
	_check(
		ally.hp == 10 + cleric.attack,
		"a cleric heals a same-room non-cleric for its ATK"
	)
	_check(slime.hp == slime.max_hp, "the heal replaces the regular defender attack")
	_check(
		capture.heals.size() == 1
			and int(capture.heals[0]["hero_id"]) == ally.id
			and int(capture.heals[0]["room_id"]) == 1
			and int(capture.heals[0]["amount"]) == cleric.attack,
		"the heal reports the ally's id and actual restored HP"
	)
	# Healing reuses the attack action beat so the cleric plays its attack clip;
	# only the damage is replaced by the heal.
	_check(
		capture.attacks.size() == 1
			and str(capture.attacks[0]["def_id"]) == HeroStateScript.CLERIC,
		"a healing tick still emits the cleric's action cue"
	)
	_check(
		cleric.kills == 0 and sim.monsters_downed_total == 0,
		"the untouched defender records no kill"
	)
	_check(
		int(sim.summary().get("hero_heal", -1)) == cleric.attack,
		"the raid summary counts actual hero healing"
	)

	var healed_hp: int = ally.hp
	sim.call("_fight", cleric)
	_check(
		ally.hp == healed_hp and capture.heals.size() == 1,
		"healing spends the cleric's normal attack cooldown"
	)

	# A second tick after the cooldown heals only the missing HP, never overheals.
	cleric.attack_cooldown_ticks = 0
	ally.hp = ally.max_hp - 2
	sim.call("_fight", cleric)
	_check(ally.hp == ally.max_hp, "healing caps at max HP")
	_check(
		int(capture.heals.back()["amount"]) == 2
			and int(sim.summary().get("hero_heal", -1)) == cleric.attack + 2,
		"the summary counts the capped amount, not the full ATK"
	)


func _test_lone_cleric_attacks() -> void:
	var fixture: Dictionary = _fixture("")
	var cleric: HeroState = fixture.cleric
	var slime: MonsterState = fixture.slime
	var sim = fixture.sim
	var capture: Capture = fixture.capture

	sim.call("_fight", cleric)
	_check(
		slime.hp == slime.max_hp - cleric.attack,
		"a cleric with no non-cleric ally attacks normally"
	)
	_check(capture.heals.is_empty(), "no heal fact fires for a lone cleric")
	_check(
		capture.attacks.size() == 1
			and str(capture.attacks[0]["def_id"]) == HeroStateScript.CLERIC,
		"the lone cleric's regular attack still emits its archetype arc"
	)


func _test_room_and_cleric_exclusions() -> void:
	var split: Dictionary = _fixture(HeroStateScript.FIGHTER)
	var split_ally: HeroState = split.ally
	var split_slime: MonsterState = split.slime
	split_ally.room_id = 2
	split.sim.call("_fight", split.cleric)
	_check(
		split_slime.hp == split_slime.max_hp - split.cleric.attack
			and split.capture.heals.is_empty(),
		"an ally in another room does not turn the cleric into a healer"
	)

	var peers: Dictionary = _fixture(HeroStateScript.CLERIC)
	var peer_ally: HeroState = peers.ally
	peer_ally.hp = 10
	var targets: Array = peers.sim.call(
		"cleric_heal_targets", peers.cleric
	)
	_check(targets.is_empty(), "cleric_heal_targets excludes other clerics")
	peers.sim.call("_fight", peers.cleric)
	_check(
		peer_ally.hp == 10
			and peers.slime.hp == peers.slime.max_hp - peers.cleric.attack,
		"clerics do not heal each other"
	)


func _test_apply_heal_guards() -> void:
	var hero := HeroStateScript.archetype(HeroStateScript.PEASANT, 1)
	hero.hp = 5
	_check(
		hero.apply_heal(7) == 7 and hero.hp == 12,
		"apply_heal restores the requested HP below the cap"
	)
	hero.hp = hero.max_hp
	_check(
		hero.apply_heal(5) == 0 and hero.hp == hero.max_hp,
		"a full-health hero cannot overheal"
	)
	hero.take_damage(hero.max_hp)
	_check(
		hero.apply_heal(5) == 0 and hero.state == HeroStateScript.State.DOWNED,
		"a downed hero never heals"
	)


func _fixture(ally_def_id: String) -> Dictionary:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 120)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, "slime"), "cleric fixture gets its room guard")
	var cleric := HeroStateScript.archetype(HeroStateScript.CLERIC, 1)
	var heroes: Array[HeroState] = [cleric]
	var ally: HeroState = null
	if not ally_def_id.is_empty():
		ally = HeroStateScript.archetype(ally_def_id, 1)
		heroes.append(ally)
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the cleric fixture raid starts")
	var capture := Capture.new()
	sim.hero_healed.connect(capture.heal)
	sim.hero_attacked.connect(capture.attack)
	# The guard stands on its token row; pin the melee cleric beside it so the
	# direct _fight() calls exercise attacks instead of the approach tick.
	var guard_position: Vector2 = graph.get_room(1).monsters[0].position_px
	if guard_position == Vector2.ZERO:
		guard_position = graph.room_center_px(1)
	for hero in heroes:
		hero.room_id = 1
		hero.position_px = guard_position
		hero.state = HeroStateScript.State.FIGHT
		hero.attack_cooldown_ticks = 0
		hero.hp = hero.max_hp
	return {
		"graph": graph,
		"sim": sim,
		"cleric": cleric,
		"ally": ally,
		"slime": graph.get_room(1).monsters[0],
		"capture": capture,
	}


func _defs() -> Dictionary:
	return {
		"slime": MonsterDefScript.from_dict({
			"id": "slime", "name": "Slime", "role": "growth", "hp": 25,
			"attack": 3, "speed": "slow", "attack_interval": 1.2,
			"trait": "splits", "cost": 15, "splits_when_alone": true,
			"regen": 0.0,
		}),
	}
