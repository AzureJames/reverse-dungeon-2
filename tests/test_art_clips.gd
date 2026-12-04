extends TestBase

## Headless check for the view-side animation state machine: UnitView and
## RaidView pick idle/walk/attack/death from read-only raid state, fall back to
## idle for unwired rows, and only swap to walk while a raid is live. The clip
## data itself lives in MonsterArt/HeroArt and is covered by their own tests.
## Run: godot --headless --path . --script res://tests/test_art_clips.gd

const MonsterDefScript = preload("res://scripts/model/monster_def.gd")
const GameStateScript = preload("res://scripts/autoload/game_state.gd")


func _run() -> void:
	_test_monster_clips()
	_test_hero_clips()
	_finish("Art clip checks passed (idle/walk/attack/death selection + fallbacks).")


func _monster(def_id: String) -> MonsterState:
	var def: MonsterDef = MonsterDefScript.from_dict({
		"id": def_id,
		"name": def_id.capitalize(),
		"role": "guard",
		"hp": 100,
		"attack": 5,
		"speed": "med",
		"attack_interval": 1.0,
		"trait": "none",
		"cost": 25,
		"regen": 0.0,
	})
	return MonsterState.new(def, 1, 7)


func _test_monster_clips() -> void:
	var view := UnitView.new()
	var state: Node = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		view.free()
		return
	var previous_phase: int = int(state.phase)
	state.phase = GameStateScript.Phase.RAID
	view._monster_art_time = 5.0
	var golem: MonsterState = _monster("golem")

	_check(view.call("_monster_clip", golem) == "idle", "a still golem idles")
	view._monster_moving[golem.instance_id] = true
	_check(view.call("_monster_clip", golem) == "walk", "a stepping golem walks")

	view._monster_attack_start[golem.instance_id] = 5.0
	_check(view.call("_monster_clip", golem) == "attack", "an attacking golem overrides walk")
	view._monster_art_time = 5.0 + MonsterArt.clip_duration_s("golem", "attack") + 0.01
	_check(view.call("_monster_clip", golem) == "walk", "the attack clip ends after its frames")

	view._monster_moving[golem.instance_id] = false
	view._monster_art_time += 1.0
	_check(view.call("_monster_clip", golem) == "idle", "a settled golem returns to idle")

	golem.hp = 0
	golem.state = MonsterState.State.DOWNED
	_check(view.call("_monster_clip", golem) == "death", "a downed golem plays its death clip")
	_check(
		MonsterArt.clip_texture_path_for("golem", "death").ends_with("golem-die.png"),
		"the golem death clip loads the die sheet"
	)
	_check(
		MonsterArt.clip_frame_index(
			"golem", "death", MonsterArt.clip_duration_s("golem", "death") * 3.0
		) == MonsterArt.clip_frame_count_for("golem", "death") - 1,
		"the golem death clip holds its final frame"
	)

	# A monster with no clip rows keeps its idle loop even while downed.
	var slime: MonsterState = _monster("slime")
	slime.hp = 0
	slime.state = MonsterState.State.DOWNED
	view._monster_moving[slime.instance_id] = true
	_check(view.call("_monster_clip", slime) == "idle", "a clip-less monster falls back to idle")

	# Walk is a raid-only state; BUILD never animates placement as movement.
	state.phase = GameStateScript.Phase.BUILD
	var imp: MonsterState = _monster("imp")
	view._monster_moving[imp.instance_id] = true
	_check(view.call("_monster_clip", imp) == "idle", "BUILD ignores the walk clip")
	state.phase = previous_phase

	view.free()


func _test_hero_clips() -> void:
	var view := RaidView.new()
	view._raid_time = 3.0
	var peasant: HeroState = HeroState.archetype("h1", 1)
	peasant.id = 4

	peasant.state = HeroState.State.ADVANCE
	_check(view.call("_hero_clip", peasant) == "walk", "an advancing peasant walks")
	peasant.state = HeroState.State.FLEE
	_check(view.call("_hero_clip", peasant) == "walk", "a fleeing peasant walks")
	peasant.state = HeroState.State.FETCH_KEY
	_check(view.call("_hero_clip", peasant) == "walk", "a key-fetching peasant walks")

	peasant.state = HeroState.State.FIGHT
	_check(view.call("_hero_clip", peasant) == "idle", "a fighting peasant idles between swings")

	view._hero_attack_start[peasant.id] = 3.0
	_check(view.call("_hero_clip", peasant) == "attack", "a landed hit plays the attack clip")
	view._raid_time = 3.0 + HeroArt.clip_duration_s("h1", "attack") + 0.01
	_check(view.call("_hero_clip", peasant) == "idle", "the attack clip returns to idle")

	peasant.state = HeroState.State.DOWNED
	view._hero_death_start[peasant.id] = view._raid_time
	_check(view.call("_hero_clip", peasant) == "death", "a downed peasant plays its death clip")

	var knight: HeroState = HeroState.archetype("h6", 1)
	knight.id = 5
	knight.state = HeroState.State.ADVANCE
	_check(view.call("_hero_clip", knight) == "idle", "an unwired hero keeps the idle fallback")

	view.free()
