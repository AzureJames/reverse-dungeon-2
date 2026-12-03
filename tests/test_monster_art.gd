extends TestBase

## Headless check for the presentation-only MonsterArt registry: every wired
## monster resolves a real texture and loops only cells that fit the sheet, and
## the Wraith -> Seer rename left no stale data id behind.
## Run: godot --headless --path . --script res://tests/test_monster_art.gd

const EXPECTED_ART: Array[String] = [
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

## Authored idle frame counts (row 0 of each sheet). The ghost sheet is a single
## static frame; every other row loops a hand-picked strip.
const IDLE_FRAMES: Dictionary = {
	"dragon_whelp": 3,
	"blue_dragon": 3,
	"slime": 6,
	"bat": 7,
	"skeleton": 3,
	"ghost": 1,
	"seer": 4,
	"golem": 7,
	"imp": 4,
}


func _run() -> void:
	_test_registry()
	_test_frames_loop()
	_test_seer_rename()
	_finish("MonsterArt checks passed (wired textures, idle frame strips, Seer rename).")


func _test_registry() -> void:
	for def_id in EXPECTED_ART:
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
		_check(
			count == int(IDLE_FRAMES.get(def_id, 0)),
			"%s loops its authored idle frame count (%d)" % [def_id, count]
		)
		_check(MonsterArt.fps_for(def_id) > 0.0, "%s runs a positive idle fps" % def_id)
		var drawn: Vector2 = MonsterArt.draw_size_for(def_id)
		var cap: float = MonsterArt.max_draw_size_for_baseline(MonsterArt.MONSTER_BASELINE_PX)
		_check(
			drawn.x > 0.0 and drawn.y > 0.0 and drawn.x <= cap and drawn.y <= cap,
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
	_check(not MonsterArt.has_art("wraith"), "the retired wraith art id is gone")
	_check(MonsterArt.art_ids().size() == EXPECTED_ART.size(), "the registry holds the expected rows")


func _test_frames_loop() -> void:
	for def_id in EXPECTED_ART:
		var row: Dictionary = MonsterArt.SPRITES.get(def_id, {})
		if row.is_empty():
			continue
		var count: int = MonsterArt.frame_count_for(def_id)
		var fps: float = MonsterArt.fps_for(def_id)
		var seen: Dictionary = {}
		for frame in count:
			seen[MonsterArt.region_for(def_id, frame)] = true
		_check(
			seen.size() == count,
			"%s idle strip uses distinct atlas cells (no accidental duplicate)" % def_id
		)
		_check(MonsterArt.frame_index(def_id, 0.0) == 0, "%s starts on its first frame" % def_id)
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


func _test_seer_rename() -> void:
	var db: Node = root.get_node_or_null("DataDB")
	_check(db != null, "DataDB autoload exists")
	if db == null:
		return
	var seer: MonsterDef = db.get_monster_def("seer")
	_check(seer != null, "DataDB loads the Seer monster row")
	if seer != null:
		_check(seer.display_name == "Seer", "the Seer display name replaced Wraith")
		_check(seer.cost == 380, "the Seer keeps the same roster price")
	_check(db.get_monster_def("wraith") == null, "the old wraith monster id is gone")

	var egg: EggDef = db.get_egg_def("seer_egg")
	_check(egg != null, "the Seer egg row loads at seer_egg")
	if egg != null:
		_check(egg.monster_id == "seer", "the Seer egg hatches a Seer")
		_check(egg.display_name == "Seer Egg", "the Seer egg name follows the rename")
	_check(db.get_egg_def("wraith_egg") == null, "the old wraith egg id is gone")

	var unlock: SoulUnlockDef = db.get_soul_unlock("unlock_seer")
	_check(unlock != null, "the Seer Souls unlock loads at unlock_seer")
	if unlock != null:
		_check(unlock.display_name == "Seer", "the Seer unlock card shows the new name")
		_check(unlock.ref_id == "seer", "the Seer unlock gates the Seer row")
	_check(
		db.get_soul_unlock("unlock_wraith") == null,
		"the old wraith unlock id is gone"
	)
