extends TestBase

## Headless check for the shaman's swap: when a living non-shaman monster ally
## shares its room, the shaman heals that ally for its ATK instead of attacking.
## Cap at max HP, no shaman-to-shaman healing, no cross-room healing, and the
## normal attack cooldown still applies. A lone shaman attacks as before.
## Run: godot --headless --path . --script res://tests/test_shaman_heal.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

const COSTS := {"corridor": 15}
const SHAMAN := "shaman"
const ZOMBIE := "zombie"


class Capture:
	var heals: Array[Dictionary] = []
	var hero_damage: Array[Dictionary] = []

	func heal(unit_id: int, room_id: int, amount: int) -> void:
		heals.append({"unit_id": unit_id, "room_id": room_id, "amount": amount})

	func damaged(hero_id: int, room_id: int, damage: int, source: String) -> void:
		hero_damage.append({
			"hero_id": hero_id, "room_id": room_id,
			"damage": damage, "source": source,
		})


func _run() -> void:
	_test_heal_cap_and_cooldown()
	_test_lone_shaman_attacks()
	_test_room_and_shaman_exclusions()
	_test_apply_heal_guards()
	_finish("Shaman heal checks passed (flat ATK, no attack, capped, room-gated).")


func _test_heal_cap_and_cooldown() -> void:
	var fixture: Dictionary = _fixture(ZOMBIE)
	var shaman: MonsterState = fixture.shaman
	var ally: MonsterState = fixture.ally
	var hero: HeroState = fixture.hero
	var room: RoomState = fixture.room
	var sim = fixture.sim
	var capture: Capture = fixture.capture
	ally.hp = 10

	sim.call("_step_monster", shaman, room)
	_check(
		ally.hp == 10 + shaman.attack,
		"a shaman heals a same-room non-shaman for its ATK"
	)
	_check(
		hero.hp == hero.max_hp,
		"the heal replaces the shaman's regular attack"
	)
	_check(
		capture.heals.size() == 1
			and int(capture.heals[0]["unit_id"]) == ally.instance_id
			and int(capture.heals[0]["room_id"]) == 1
			and int(capture.heals[0]["amount"]) == shaman.attack,
		"the heal reports the ally's id and actual restored HP"
	)
	_check(capture.hero_damage.is_empty(), "no hero damage fires for a healing tick")
	_check(
		int(sim.summary().get("monster_heal", -1)) == shaman.attack,
		"the raid summary counts actual monster healing"
	)

	var healed_hp: int = ally.hp
	sim.call("_step_monster", shaman, room)
	_check(
		ally.hp == healed_hp and capture.heals.size() == 1,
		"healing spends the shaman's normal attack cooldown"
	)

	# A second tick after the cooldown heals only the missing HP, never overheals.
	shaman.attack_cooldown_ticks = 0
	ally.hp = ally.max_hp - 2
	sim.call("_step_monster", shaman, room)
	_check(ally.hp == ally.max_hp, "healing caps at max HP")
	_check(
		int(capture.heals.back()["amount"]) == 2
			and int(sim.summary().get("monster_heal", -1)) == shaman.attack + 2,
		"the summary counts the capped amount, not the full ATK"
	)


func _test_lone_shaman_attacks() -> void:
	var fixture: Dictionary = _fixture("")
	var shaman: MonsterState = fixture.shaman
	var hero: HeroState = fixture.hero
	var room: RoomState = fixture.room
	var sim = fixture.sim
	var capture: Capture = fixture.capture

	sim.call("_step_monster", shaman, room)
	_check(
		hero.hp == hero.max_hp - shaman.attack,
		"a shaman with no non-shaman ally attacks normally"
	)
	_check(capture.heals.is_empty(), "no heal fact fires for a lone shaman")
	_check(
		capture.hero_damage.size() == 1
			and int(capture.hero_damage[0]["damage"]) == shaman.attack,
		"the lone shaman's regular attack still damages the hero"
	)


func _test_room_and_shaman_exclusions() -> void:
	var split: Dictionary = _fixture(ZOMBIE)
	var split_ally: MonsterState = split.ally
	var split_hero: HeroState = split.hero
	# Actually relocate the ally to another room's monster list; just changing
	# room_id would leave it in room 1's array and still healable.
	split.room.monsters.erase(split_ally)
	var other_room: RoomState = split.graph.get_room(2)
	other_room.monsters.append(split_ally)
	split_ally.room_id = 2
	split.sim.call("_step_monster", split.shaman, split.room)
	_check(
		split_hero.hp == split_hero.max_hp - split.shaman.attack
			and split.capture.heals.is_empty(),
		"an ally in another room does not turn the shaman into a healer"
	)

	var peers: Dictionary = _fixture(SHAMAN)
	var peer_ally: MonsterState = peers.ally
	peer_ally.hp = 10
	var targets: Array = peers.sim.call(
		"shaman_heal_targets", peers.shaman, peers.room
	)
	_check(targets.is_empty(), "shaman_heal_targets excludes other shamans")
	peers.sim.call("_step_monster", peers.shaman, peers.room)
	_check(
		peer_ally.hp == 10
			and peers.hero.hp == peers.hero.max_hp - peers.shaman.attack,
		"shamans do not heal each other"
	)


func _test_apply_heal_guards() -> void:
	var zombie := MonsterStateScript.new(
		_defs()[ZOMBIE], 1, 99
	)
	zombie.hp = 5
	_check(
		zombie.apply_heal(7) == 7 and zombie.hp == 12,
		"apply_heal restores the requested HP below the cap"
	)
	zombie.hp = zombie.max_hp
	_check(
		zombie.apply_heal(5) == 0 and zombie.hp == zombie.max_hp,
		"a full-health monster cannot overheal"
	)
	zombie.take_damage(zombie.max_hp)
	_check(
		zombie.apply_heal(5) == 0 and zombie.state == MonsterStateScript.State.DOWNED,
		"a downed monster never heals"
	)


func _fixture(ally_def_id: String) -> Dictionary:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(0, 1000)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(1, SHAMAN), "shaman fixture gets its room guard")
	if not ally_def_id.is_empty():
		_check(build.place_monster(1, ally_def_id), "shaman fixture gets its ally")
	var hero := HeroStateScript.archetype(HeroStateScript.FIGHTER, 1)
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the shaman fixture raid starts")
	var capture := Capture.new()
	sim.monster_healed.connect(capture.heal)
	sim.hero_damaged.connect(capture.damaged)
	var room: RoomState = graph.get_room(1)
	var shaman: MonsterState = null
	var ally: MonsterState = null
	for monster in room.monsters:
		if monster.def_id == SHAMAN and shaman == null:
			shaman = monster
		elif monster.def_id != SHAMAN and ally == null:
			ally = monster
	_check(shaman != null, "shaman fixture finds the shaman")
	hero.room_id = 1
	# Pin the melee hero on the shaman's token so a lone shaman attacks rather
	# than spending its turn closing the gap.
	hero.position_px = (
		shaman.position_px if shaman.position_px != Vector2.ZERO
		else graph.room_center_px(1)
	)
	hero.state = HeroStateScript.State.FIGHT
	hero.hp = hero.max_hp
	shaman.attack_cooldown_ticks = 0
	return {
		"graph": graph,
		"sim": sim,
		"shaman": shaman,
		"ally": ally,
		"hero": hero,
		"room": room,
		"capture": capture,
	}


func _defs() -> Dictionary:
	return {
		SHAMAN: MonsterDefScript.from_dict({
			"id": "shaman", "name": "Shaman", "role": "healer", "hp": 100,
			"attack": 5, "speed": "med", "attack_interval": 1.2,
			"trait": "heals", "cost": 265, "regen": 0.0,
		}),
		ZOMBIE: MonsterDefScript.from_dict({
			"id": "zombie", "name": "Zombie", "role": "tank", "hp": 80,
			"attack": 5, "speed": "slow", "attack_interval": 1.2,
			"trait": "tank", "cost": 165, "regen": 0.0,
		}),
	}
