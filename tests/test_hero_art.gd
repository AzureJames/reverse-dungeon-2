extends TestBase

## Headless check for the presentation-only HeroArt registry: every wired hero
## resolves a real texture and loops only cells that fit its sheet, and heroes no
## longer piggyback on the MonsterArt registry.
##
## The per-row frame strips are hand-tuned art values, so this checks structure
## (real asset, in-bounds cells, positive fps, looping) rather than freezing exact
## frame counts; the six wired hero sheets must stay wired.
## Run: godot --headless --path . --script res://tests/test_hero_art.gd

const REQUIRED_ART: Array[String] = ["h1", "h2", "h3", "h4", "h5", "h6"]


func _run() -> void:
	_test_registry()
	_test_frames_loop()
	_test_clips()
	_test_split_from_monsters()
	_finish("HeroArt checks passed (wired hero sheets, in-bounds idle strip, state clips, separate from MonsterArt).")


func _test_registry() -> void:
	for def_id in HeroArt.art_ids():
		var row: Dictionary = HeroArt.SPRITES.get(def_id, {})
		_check(not row.is_empty(), "%s has a sprite registry row" % def_id)
		if row.is_empty():
			continue
		var path: String = HeroArt.texture_path_for(def_id)
		_check(not path.is_empty(), "%s names a texture" % def_id)
		_check(ResourceLoader.exists(path), "%s texture exists at %s" % [def_id, path])
		var texture: Texture2D = HeroArt.texture_for(def_id)
		_check(texture != null, "%s loads its texture" % def_id)
		if texture == null:
			continue
		var frame_size: Vector2 = row.get("frame_size", Vector2.ZERO)
		_check(
			frame_size.x > 0.0 and frame_size.y > 0.0,
			"%s declares a positive frame size" % def_id
		)
		var count: int = HeroArt.frame_count_for(def_id)
		_check(count >= 1, "%s loops at least one frame" % def_id)
		_check(HeroArt.fps_for(def_id) > 0.0, "%s runs a positive idle fps" % def_id)
		var drawn: Vector2 = HeroArt.draw_size_for(def_id)
		var cap: float = HeroArt.max_draw_size_for_baseline(HeroArt.HERO_BASELINE_PX)
		_check(
			drawn.x >= 0.0 and drawn.y >= 0.0 and drawn.x <= cap and drawn.y <= cap,
			"%s draws inside the shared per-axis cap" % def_id
		)
		for frame in count:
			var region: Rect2 = HeroArt.region_for(def_id, frame)
			_check(
				region.size.is_equal_approx(frame_size),
				"%s frame %d uses the declared cell size" % [def_id, frame]
			)
			_check(
				region.position.x >= 0.0 and region.position.y >= 0.0
					and region.end.x <= float(texture.get_width())
					and region.end.y <= float(texture.get_height()),
				"%s frame %d stays inside its sheet" % [def_id, frame]
			)
			_check(
				_cell_has_pixels(texture, region),
				"%s frame %d actually contains a body" % [def_id, frame]
			)
	for def_id in REQUIRED_ART:
		_check(HeroArt.has_art(def_id), "%s stays wired to sprite art" % def_id)
	_check(not HeroArt.has_art("h99"), "unwired heroes keep the geometric fallback")


## A correctly sliced idle cell carries visible pixels; an empty cell means the
## row/column index drifted off the sheet's animation block.
func _cell_has_pixels(texture: Texture2D, region: Rect2) -> bool:
	var image: Image = texture.get_image()
	if image == null:
		return false
	var cell: Image = image.get_region(Rect2i(region))
	if cell == null:
		return false
	for y in cell.get_height():
		for x in cell.get_width():
			if cell.get_pixel(x, y).a > 0.05:
				return true
	return false


func _test_frames_loop() -> void:
	for def_id in HeroArt.art_ids():
		var count: int = HeroArt.frame_count_for(def_id)
		if count < 1:
			continue
		_check(HeroArt.frame_index(def_id, 0.0) == 0, "%s starts on its first frame" % def_id)
		var fps: float = HeroArt.fps_for(def_id)
		_check(
			HeroArt.frame_index(def_id, float(count) / fps) == 0,
			"%s wraps after one full idle loop" % def_id
		)
		if count > 1:
			_check(
				HeroArt.frame_index(def_id, 1.0 / fps) == 1,
				"%s advances one frame per 1/fps" % def_id
			)
		var desync: int = HeroArt.frame_index(def_id, 0.0, 3)
		_check(
			desync == wrapi(3, 0, count),
			"%s instance phase offsets desync same-type tokens" % def_id
		)


func _test_clips() -> void:
	for def_id in HeroArt.art_ids():
		var row: Dictionary = HeroArt.SPRITES.get(def_id, {})
		var clips: Variant = row.get("clips", {})
		if not (clips is Dictionary):
			continue
		for clip in (clips as Dictionary).keys():
			var clip_name: String = str(clip)
			_check(HeroArt.has_clip(def_id, clip_name), "%s exposes its %s clip" % [def_id, clip_name])
			if not HeroArt.has_clip(def_id, clip_name):
				continue
			var path: String = HeroArt.clip_texture_path_for(def_id, clip_name)
			_check(ResourceLoader.exists(path), "%s %s texture exists at %s" % [def_id, clip_name, path])
			var texture: Texture2D = HeroArt.clip_texture_for(def_id, clip_name)
			_check(texture != null, "%s %s loads its texture" % [def_id, clip_name])
			if texture == null:
				continue
			var count: int = HeroArt.clip_frame_count_for(def_id, clip_name)
			_check(count >= 1, "%s %s has at least one frame" % [def_id, clip_name])
			_check(HeroArt.clip_fps_for(def_id, clip_name) > 0.0, "%s %s runs a positive fps" % [def_id, clip_name])
			_check(
				HeroArt.clip_loops(def_id, clip_name) == (clip_name == "walk"),
				"%s %s loops only when it is the walk clip" % [def_id, clip_name]
			)
			for frame in count:
				var region: Rect2 = HeroArt.clip_region_for(def_id, clip_name, frame)
				_check(
					region.position.x >= 0.0 and region.position.y >= 0.0
						and region.end.x <= float(texture.get_width())
						and region.end.y <= float(texture.get_height()),
					"%s %s frame %d stays inside its sheet" % [def_id, clip_name, frame]
				)
				_check(
					_cell_has_pixels(texture, region),
					"%s %s frame %d actually contains a body" % [def_id, clip_name, frame]
				)
			if HeroArt.clip_loops(def_id, clip_name):
				_check(
					HeroArt.clip_frame_index(def_id, clip_name, 0.0) == 0,
					"%s %s starts on its first frame" % [def_id, clip_name]
				)
			else:
				var end_time: float = HeroArt.clip_duration_s(def_id, clip_name) * 2.0
				_check(
					HeroArt.clip_frame_index(def_id, clip_name, end_time) == count - 1,
					"%s %s holds its last frame" % [def_id, clip_name]
				)


func _test_split_from_monsters() -> void:
	_check(not MonsterArt.has_art("h1"), "the hero no longer lives in MonsterArt")
	_check(
		not MonsterArt.art_ids().has("h1"),
		"MonsterArt only lists monsters",
	)
	_check(
		HeroArt.art_ids().has("h1"),
		"HeroArt lists the peasant",
	)
