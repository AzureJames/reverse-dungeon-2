extends TestBase

## Headless check for the presentation-only monster sprite registry: the dragon
## whelp uses the bundled red flying-dragon sheet, other monsters keep their
## geometric tokens, and UnitView advances only a view clock. No build rule,
## target anchor, or sim state reads the registry.
## Run: godot --headless --path . --script res://tests/test_monster_art.gd

const MonsterArtScript = preload("res://scripts/ui/monster_art.gd")
const MonsterStateScript = preload("res://scripts/model/monster_state.gd")
const DRAGON_PATH: String = "res://isometric-parts-02/flying_dragon-1.1/PNG/144x128/flying_dragon-red.png"


func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var data = ctx.data
	var dungeon = ctx.dungeon
	var view: Node = dungeon.get_node_or_null("UnitView") if dungeon != null else null
	var raid_view: Node = dungeon.get_node_or_null("RaidView") if dungeon != null else null
	if state == null or data == null or view == null or raid_view == null:
		_finish("Monster art checks failed (no scene).")
		return
	var gold_before: int = state.run.gold

	# The registry is the one place to convert a geometric monster to a sprite.
	_check(MonsterArtScript.art_ids() == ["dragon_whelp"], "only the whelp has registered art")
	_check(not MonsterArtScript.has_art("slime"), "unlisted monsters keep geometric tokens")
	_check(
		MonsterArtScript.texture_path_for("dragon_whelp") == DRAGON_PATH,
		"the whelp points at the bundled red flying-dragon sheet"
	)
	var texture: Texture2D = MonsterArtScript.texture_for("dragon_whelp")
	_check(texture != null, "the registered dragon texture loads")
	if texture != null:
		_check(
			texture.get_size().is_equal_approx(Vector2(432.0, 512.0)),
			"the sheet is the 3x4 set of 144x128 frames"
		)
	_check(
		view.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
			and raid_view.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"UnitView and RaidView sample registered atlas art with nearest filtering"
	)

	# South-facing row: cells 6-8, three-frame flap, cycling at the registry fps.
	_check(MonsterArtScript.frame_count_for("dragon_whelp") == 3, "the whelp animates three frames")
	var fps: float = MonsterArtScript.fps_for("dragon_whelp")
	_check(MonsterArtScript.frame_index("dragon_whelp", 0.0) == 0, "the flap starts at frame 0")
	_check(
		MonsterArtScript.frame_index("dragon_whelp", 1.0 / fps + 0.001) == 1,
		"the flap advances by one frame per fps tick"
	)
	_check(
		MonsterArtScript.frame_index("dragon_whelp", 3.0 / fps + 0.001) == 0,
		"the flap wraps back to frame 0"
	)
	_check(
		MonsterArtScript.frame_index("dragon_whelp", 0.0, 2) == 2,
		"an instance offset desyncs repeated tokens"
	)
	var region: Rect2 = MonsterArtScript.region_for("dragon_whelp", 0)
	_check(
		region.position.is_equal_approx(Vector2(0.0, 256.0))
			and region.size.is_equal_approx(Vector2(144.0, 128.0)),
		"frame 0 reads the first cell of the third sheet row"
	)
	_check(
		MonsterArtScript.region_for("dragon_whelp", 2).position.is_equal_approx(
			Vector2(288.0, 256.0)
		),
		"frame 2 reads the last cell of that row"
	)
	_check(
		MonsterArtScript.draw_size_for("dragon_whelp").x > view.TOKEN_RADIUS * 2.0,
		"the sprite is drawn larger than the old token but still within its slot"
	)

	# Both views share one per-axis allowance: 64px, or double a larger future
	# geometric baseline so an existing token is never capped below its size.
	_check(
		is_equal_approx(
			MonsterArtScript.max_draw_size_for_baseline(
				MonsterArtScript.MONSTER_BASELINE_PX
			),
			64.0
		)
			and is_equal_approx(
				MonsterArtScript.max_draw_size_for_baseline(
					MonsterArtScript.HERO_BASELINE_PX
				),
				64.0
			),
		"current monster and hero baselines both allow 64px sprites"
	)
	_check(
		is_equal_approx(MonsterArtScript.max_draw_size_for_baseline(50.0), 100.0),
		"a future baseline over 32px keeps double its geometry"
	)
	var capped_monster: Vector2 = MonsterArtScript.capped_draw_size(
		Vector2(128.0, 80.0), MonsterArtScript.MONSTER_BASELINE_PX
	)
	_check(
		capped_monster.is_equal_approx(Vector2(64.0, 64.0)),
		"each monster sprite axis caps independently at 64px"
	)
	var hero_row: Dictionary = {"draw_size": Vector2(96.0, 48.0)}
	var capped_hero: Vector2 = MonsterArtScript.draw_size_from_row(
		hero_row, MonsterArtScript.HERO_BASELINE_PX
	)
	_check(
		capped_hero.is_equal_approx(Vector2(64.0, 48.0)),
		"a hero sprite row obeys the same per-axis cap"
	)
	_check(
		MonsterArtScript.hero_art_ids().is_empty()
			and MonsterArtScript.hero_draw_size_for("h1") == Vector2.ZERO,
		"heroes keep geometric tokens until a registry row is added"
	)

	# A live whelp only starts the view clock; placement rules and the Hoard are
	# untouched. A direct Buy Monster remains illegal (the whelp is egg-only).
	var def: MonsterDef = data.get_monster_def("dragon_whelp")
	var whelp: MonsterState = MonsterStateScript.new(def, 1, 999)
	state.graph.get_room(1).monsters.append(whelp)
	_check(view._has_animated_monster(), "a live whelp starts the sprite clock")
	var before: float = view._monster_art_time
	view._process(0.25)
	_check(view._monster_art_time > before, "the view clock advances for the sprite")
	_check(
		not state.build.can_place_monster(2, "dragon_whelp").is_empty(),
		"the registry does not make the egg-only monster directly buyable"
	)
	_check(state.run.gold == gold_before, "sprite art does not spend gold")
	_check(state.phase == state.Phase.BUILD, "sprite art does not change phase")
	_finish("Monster art checks passed (registry, red dragon frames, view-only clock).")
