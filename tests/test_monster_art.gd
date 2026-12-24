extends TestBase

## Headless check for the presentation-only MonsterArt registry: every wired
## monster resolves a real texture and loops only cells that fit its sheet, and
## the Wraith -> Seer rename left no stale data id behind.
##
## The per-row frame strips are hand-tuned art values, so this checks structure
## (real asset, in-bounds cells, positive fps, looping) rather than freezing exact
## frame counts; the monsters wired for the initial art pass must stay wired.
## Run: godot --headless --path . --script res://tests/test_monster_art.gd

const REQUIRED_ART: Array[String] = [
	"dragon_whelp",
	"blue_dragon",
	"slime",
	"bat",
	"skeleton",
	"ghost",
	"seer",
	"golem",
	"imp",
]


func _run() -> void:
	_test_registry()
	_test_frames_loop()
	_test_clips()
	_test_seer_rename()
	_finish("MonsterArt checks passed (wired textures, in-bounds idle strips, state clips, Seer rename/ranged).")


func _test_registry() -> void:
	for def_id in MonsterArt.art_ids():
		var row: Dictionary = MonsterArt.SPRITES.get(def_id, {})
		_check(not row.is_empty(), "%s has a sprite registry row" % def_id)
		if row.is_empty():
			continue
		var path: String = MonsterArt.texture_path_for(def_id)
		_check(not path.is_empty(), "%s names a texture" % def_id)
		_check(ResourceLoader.exists(path), "%s texture exists at %s" % [def_id, path])
		var texture: Texture2D = MonsterArt.texture_for(def_id)
		_check(texture != null, "%s loads its texture" % def_id)
		if texture == null:
			continue
		var frame_size: Vector2 = row.get("frame_size", Vector2.ZERO)
		_check(
			frame_size.x > 0.0 and frame_size.y > 0.0,
			"%s declares a positive frame size" % def_id
		)
		var count: int = MonsterArt.frame_count_for(def_id)
		_check(count >= 1, "%s loops at least one frame" % def_id)
		_check(MonsterArt.fps_for(def_id) > 0.0, "%s runs a positive idle fps" % def_id)
		var drawn: Vector2 = MonsterArt.draw_size_for(def_id)
		var cap: float = MonsterArt.max_draw_size_for_baseline(MonsterArt.MONSTER_BASELINE_PX)
		_check(
			drawn.x >= 0.0 and drawn.y >= 0.0 and drawn.x <= cap and drawn.y <= cap,
			"%s draws inside the shared per-axis cap" % def_id
		)
		for frame in count:
			var region: Rect2 = MonsterArt.region_for(def_id, frame)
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
	for def_id in REQUIRED_ART:
		_check(MonsterArt.has_art(def_id), "%s stays wired to sprite art" % def_id)
	_check(not MonsterArt.has_art("wraith"), "the retired wraith art id is gone")


func _test_frames_loop() -> void:
	for def_id in MonsterArt.art_ids():
		var count: int = MonsterArt.frame_count_for(def_id)
		if count < 1:
			continue
		_check(MonsterArt.frame_index(def_id, 0.0) == 0, "%s starts on its first frame" % def_id)
		var fps: float = MonsterArt.fps_for(def_id)
		_check(
			MonsterArt.frame_index(def_id, float(count) / fps) == 0,
			"%s wraps after one full idle loop" % def_id
		)
		if count > 1:
			_check(
				MonsterArt.frame_index(def_id, 1.0 / fps) == 1,
				"%s advances one frame per 1/fps" % def_id
			)
		var desync: int = MonsterArt.frame_index(def_id, 0.0, 3)
		_check(
			desync == wrapi(3, 0, count),
			"%s instance phase offsets desync same-type tokens" % def_id
		)


func _test_clips() -> void:
	for def_id in MonsterArt.art_ids():
		var row: Dictionary = MonsterArt.SPRITES.get(def_id, {})
		var clips: Variant = row.get("clips", {})
		if not (clips is Dictionary):
			continue
		for clip in (clips as Dictionary).keys():
			var clip_name: String = str(clip)
			_check(MonsterArt.has_clip(def_id, clip_name), "%s exposes its %s clip" % [def_id, clip_name])
			if not MonsterArt.has_clip(def_id, clip_name):
				continue
			var path: String = MonsterArt.clip_texture_path_for(def_id, clip_name)
			_check(ResourceLoader.exists(path), "%s %s texture exists at %s" % [def_id, clip_name, path])
			var texture: Texture2D = MonsterArt.clip_texture_for(def_id, clip_name)
			_check(texture != null, "%s %s loads its texture" % [def_id, clip_name])
			if texture == null:
				continue
			var count: int = MonsterArt.clip_frame_count_for(def_id, clip_name)
			_check(count >= 1, "%s %s has at least one frame" % [def_id, clip_name])
			_check(MonsterArt.clip_fps_for(def_id, clip_name) > 0.0, "%s %s runs a positive fps" % [def_id, clip_name])
			_check(
				MonsterArt.clip_loops(def_id, clip_name) == (clip_name == "walk"),
				"%s %s loops only when it is the walk clip" % [def_id, clip_name]
			)
			for frame in count:
				var region: Rect2 = MonsterArt.clip_region_for(def_id, clip_name, frame)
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
			if MonsterArt.clip_loops(def_id, clip_name):
				_check(
					MonsterArt.clip_frame_index(def_id, clip_name, 0.0) == 0,
					"%s %s starts on its first frame" % [def_id, clip_name]
				)
			else:
				var end_time: float = MonsterArt.clip_duration_s(def_id, clip_name) * 2.0
				_check(
					MonsterArt.clip_frame_index(def_id, clip_name, end_time) == count - 1,
					"%s %s holds its last frame" % [def_id, clip_name]
				)


## A correctly sliced cell carries visible pixels; an empty cell means the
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


func _test_seer_rename() -> void:
	var db: Node = root.get_node_or_null("DataDB")
	_check(db != null, "DataDB autoload exists")
	if db == null:
		return
	var seer: MonsterDef = db.get_monster_def("seer")
	_check(seer != null, "DataDB loads the Seer monster row")
	if seer != null:
		_check(seer.display_name == "Seer", "the Seer display name replaced Wraith")
		_check(seer.cost == 400, "the Seer keeps its tuned roster price")
		_check(seer.ranged, "the Seer is a ranged monster")
	_check(db.get_monster_def("wraith") == null, "the old wraith monster id is gone")

	var egg: EggDef = db.get_egg_def("seer_egg")
	_check(egg == null, "the trimmed egg pool no longer carries a Seer egg")
	_check(db.get_egg_def("wraith_egg") == null, "the old wraith egg id is gone")
	var bat_egg: EggDef = db.get_egg_def("bat_egg")
	_check(bat_egg != null, "the four-row pool still loads surviving eggs")
	if bat_egg != null:
		_check(bat_egg.display_name == "Bat Egg", "the Bat egg display name is unchanged")

	var unlock: SoulUnlockDef = db.get_soul_unlock("unlock_seer")
	_check(unlock != null, "the Seer Souls unlock loads at unlock_seer")
	if unlock != null:
		_check(unlock.display_name == "Seer", "the Seer unlock card shows the new name")
		_check(unlock.ref_id == "seer", "the Seer unlock gates the Seer row")
	_check(
		db.get_soul_unlock("unlock_wraith") == null,
		"the old wraith unlock id is gone"
	)
