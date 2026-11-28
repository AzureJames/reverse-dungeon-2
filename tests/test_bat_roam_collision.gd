extends TestBase

## Headless check for bat roam collision handling. A bat planning a hop does not
## fly down a corridor a hero is walking, and a bat already in flight aborts
## back to its room if a hero enters that corridor. It then fights in the room
## instead of passing the hero mid-corridor. Flight remains untargetable and the
## seeded roam RNG is untouched by the guard.
## Run: godot --headless --path . --script res://tests/test_bat_roam_collision.gd

const DungeonGraphScript = preload("res://scripts/model/dungeon_graph.gd")
const DungeonRunScript = preload("res://scripts/model/dungeon_run.gd")
const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const HeroStateScript = preload("res://scripts/model/hero_state.gd")
const BuildSystemScript = preload("res://scripts/systems/build_system.gd")
const LootSystemScript = preload("res://scripts/systems/loot_system.gd")
const RaidSimScript = preload("res://scripts/systems/raid_sim.gd")

const COSTS := {"corridor": 15}
const LAIR_ROOM: int = 5
const HERO_ROOM: int = 2


func _run() -> void:
	_test_planned_hop_holds_for_incoming_hero()
	_test_in_flight_hop_aborts_for_incoming_hero()
	_finish("Bat roam collision checks passed (hold, abort, room fight).")


func _test_planned_hop_holds_for_incoming_hero() -> void:
	var fixture: Dictionary = _fixture()
	var bat: MonsterState = fixture.bat
	var hero: HeroState = fixture.hero
	var sim = fixture.sim
	var graph: DungeonGraph = fixture.graph
	var center: Vector2 = graph.room_center_px(LAIR_ROOM)
	bat.roam_pause_ticks = 0

	var stayed_put: bool = true
	var arrived: bool = false
	for _index in 200:
		sim.step()
		if hero.room_id == LAIR_ROOM:
			arrived = true
			break
		if bat.is_roaming() or bat.room_id != LAIR_ROOM:
			stayed_put = false
		if bat.position_px.distance_to(center) > 0.001:
			stayed_put = false

	_check(arrived, "the hero walks the corridor into the bat's room")
	_check(stayed_put, "a bat does not fly past a hero walking its corridor")
	_check(bat.room_id == LAIR_ROOM and not bat.is_roaming(), "the bat stays settled in its room")
	_check(hero.state == HeroStateScript.State.FIGHT, "the arriving hero fights the settled bat")
	var hp_before: int = hero.hp
	for _index in 40:
		sim.step()
	_check(hero.hp < hp_before, "the bat that held its room lands attacks on the hero")
	_check(graph.get_room(LAIR_ROOM).monsters.has(bat), "the bat is still a room defender, not a corridor token")


func _test_in_flight_hop_aborts_for_incoming_hero() -> void:
	var fixture: Dictionary = _fixture()
	var bat: MonsterState = fixture.bat
	var hero: HeroState = fixture.hero
	var sim = fixture.sim
	var graph: DungeonGraph = fixture.graph
	# Put the bat at the start of the 5 -> 2 hop; without the guard its first
	# movement step would carry it toward the hero in that same corridor.
	bat.roam_last_room = 8
	bat.roam_target_room = HERO_ROOM
	bat.position_px = graph.room_center_px(LAIR_ROOM)

	sim.step()

	_check(hero.room_id == HERO_ROOM, "the hero is still in the corridor's far room")
	_check(
		hero.position_px.distance_to(graph.room_center_px(HERO_ROOM)) > 0.001,
		"the hero entered the shared corridor this tick"
	)
	_check(not bat.is_roaming(), "a bat that would meet a hero cancels its hop")
	_check(bat.roam_target_room == -1, "the aborted hop leaves no flight target")
	_check(bat.room_id == LAIR_ROOM, "the aborted bat remains in its source room")
	_check(
		bat.position_px.distance_to(graph.room_center_px(LAIR_ROOM)) <= 0.001,
		"the aborted bat settles back at the room centre"
	)
	_check(
		bat.roam_pause_ticks == RaidSimScript.ROAM_PAUSE_TICKS,
		"the aborted bat waits a full pause before choosing again"
	)


func _fixture() -> Dictionary:
	var graph = DungeonGraphScript.new()
	var run = DungeonRunScript.new(7, 200)
	var build = BuildSystemScript.new(graph, run, COSTS, _defs())
	_check(build.place_monster(LAIR_ROOM, "bat"), "the collision test places a bat")
	var bat: MonsterState = graph.get_room(LAIR_ROOM).monsters[0]

	var hero = HeroStateScript.peasant(1)
	hero.speed_tiles = 3.0
	hero.attack = 0
	hero.max_hp = 9999
	hero.hp = 9999
	var heroes: Array[HeroState] = [hero]
	var sim = RaidSimScript.new(graph, run, LootSystemScript.new(7, 10), heroes)
	_check(sim.start(), "the collision raid starts")
	# Override the entrance route after start: this hero walks straight at the
	# bat's room so the corridor guard is exercised deterministically.
	var route: Array[int] = [HERO_ROOM, LAIR_ROOM]
	hero.room_id = HERO_ROOM
	hero.position_px = graph.room_center_px(HERO_ROOM)
	hero.route = route
	hero.route_index = 0
	hero.state = HeroStateScript.State.ADVANCE
	hero.target_unit_id = 0
	hero.target_kind = HeroStateScript.TargetKind.NONE
	hero.attack_cooldown_ticks = 0
	return {
		"graph": graph,
		"run": run,
		"bat": bat,
		"hero": hero,
		"sim": sim,
	}


func _defs() -> Dictionary:
	var defs: Dictionary = {}
	defs["bat"] = MonsterDefScript.from_dict({
		"id": "bat", "name": "Bat", "role": "harasser", "hp": 20,
		"attack": 4, "speed": "fast", "attack_interval": 0.7,
		"trait": "flies", "cost": 35, "roams_between_rooms": true,
		"regen": 0.0,
	})
	return defs
