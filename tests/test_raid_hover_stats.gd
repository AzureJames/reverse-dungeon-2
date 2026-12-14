extends TestBase

## RAID hover console: the bottom-left status strip reports a hovered body's live
## stats during a raid — placed monsters (now current/max HP) and heroes (ATK/HP,
## reload, speed, detect, plus armor/pierce/ranged when the archetype has them).
## The hover line overrides normal event messages until the pointer leaves the
## body, then the newest message comes back.
## Run: godot --headless --path . --script res://tests/test_raid_hover_stats.gd

const OFFSCREEN: Vector2 = Vector2(-500.0, -500.0)


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(43)
	var state: Node = boot.get("state", null)
	var dungeon: Node = boot.get("dungeon", null)
	var hud: Node = boot.get("hud", null)
	if state == null or dungeon == null or hud == null:
		_finish("Raid hover checks failed (no dungeon).")
		return
	var controller: Node = dungeon
	var unit_view: Node = dungeon.get_node_or_null("UnitView")
	var raid_view: Node = dungeon.get_node_or_null("RaidView")
	_check(unit_view != null and raid_view != null, "the scene owns UnitView and RaidView")
	if unit_view == null or raid_view == null:
		_finish("Raid hover checks failed (no views).")
		return

	# Place one cheap guard in the open room 1, then start the fight.
	var room_center: Vector2 = state.graph.room_center_px(1)
	controller.select_stock("monster", "slime")
	controller._update_hover_at(room_center)
	controller._handle_click_at(room_center)
	var room: RoomState = state.graph.get_room(1)
	_check(room != null and room.monsters.size() == 1, "a slime guard is placed")
	if room == null or room.monsters.is_empty():
		_finish("Raid hover checks failed (no guard).")
		return
	var monster: MonsterState = room.monsters[0]
	var hero_point: Vector2 = state.graph.room_center_px(0)
	_check(
		raid_view.hero_at_position(hero_point) == null,
		"heroes are not hoverable before the raid"
	)

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the raid starts")
	if state.raid == null or state.raid.heroes.is_empty():
		_finish("Raid hover checks failed (no raid).")
		return
	var hero: HeroState = state.raid.heroes[0]

	# Nothing under the pointer outside a body, so the normal feed shows.
	controller._set_status("normal feed")
	controller._update_hover_at(OFFSCREEN)
	_check(
		hud.status_label.text == "normal feed",
		"empty board space leaves the normal console line"
	)

	# Monster hover keeps working in RAID, with live current/max HP.
	var monster_point: Vector2 = unit_view.monster_position(monster.instance_id)
	controller._update_hover_at(monster_point)
	var monster_line: String = hud.status_label.text
	_check(
		monster_line.begins_with(monster.display_name + ":"),
		"hovering a guard during the raid shows its stat line"
	)
	_check(
		monster_line.contains("HP %d/%d" % [monster.hp, monster.max_hp]),
		"the raid monster line reads current/max HP"
	)
	monster.hp = maxi(monster.hp - 4, 1)
	controller._refresh_raid_hover_status(monster_point)
	_check(
		hud.status_label.text.contains("HP %d/%d" % [monster.hp, monster.max_hp]),
		"the monster line refreshes as the guard takes damage"
	)

	# A normal event message must not steal the console while a body is hovered.
	controller._set_status("trap fires")
	_check(
		hud.status_label.text.contains(monster.display_name + ":"),
		"the hovered monster line outranks a raid event message"
	)
	controller._update_hover_at(OFFSCREEN)
	_check(
		hud.status_label.text == "trap fires",
		"leaving the body restores the newest event message"
	)

	# Heroes get their own line from the same anchors RaidView draws.
	var hero_token: Vector2 = raid_view.hero_world_position(hero)
	_check(
		raid_view.hero_at_position(hero_token) == hero,
		"the hero token is hit-testable during the raid"
	)
	controller._update_hover_at(hero_token)
	var hero_line: String = hud.status_label.text
	_check(
		hero_line.begins_with("%s L%d:" % [hero.display_name, hero.level]),
		"hovering a hero shows its name and level"
	)
	_check(
		hero_line.contains("ATK %d" % hero.attack),
		"the hero line carries its attack value"
	)
	_check(
		hero_line.contains("HP %d/%d" % [hero.hp, hero.max_hp]),
		"the hero line carries current/max HP"
	)
	_check(
		hero_line.contains("Detect %d%%" % roundi(hero.detect * 100.0)),
		"the hero line carries its detect chance"
	)

	# Live values keep updating without a new hover event.
	controller._set_status("hero down")
	_check(
		hud.status_label.text == hero_line,
		"the hovered hero line outranks a raid event message"
	)
	hero.hp = maxi(hero.hp - 2, 1)
	controller._refresh_raid_hover_status(hero_token)
	_check(
		hud.status_label.text.contains("HP %d/%d" % [hero.hp, hero.max_hp]),
		"the hero line refreshes as the hero takes damage"
	)
	_check(
		hud.status_label.text != hero_line,
		"the refresh replaces the stale stat line"
	)

	# A finished raid drops the override so RESULTS/RUN_END read their own copy.
	TestHelpers.step_raid_to_end(state)
	_check(state.phase != state.Phase.RAID, "the test raid finishes")
	_check(
		str(hud.get("_hover_status_text")).is_empty(),
		"leaving RAID clears the hover override"
	)
	_check(
		raid_view.hero_at_position(hero_token) == null,
		"heroes stop being hoverable after the raid"
	)

	_finish("Raid hover checks passed (live monster + hero console stats, message override).")
