class_name MonsterArt
extends RefCounted

## Presentation-only sprite registry for UnitView monsters and RaidView heroes.
##
## Every token starts as geometry. To switch one to an animated atlas sprite, add
## ONE row to [member SPRITES] (monsters) or [member HERO_SPRITES] (heroes) — no
## model, data, sim, hit-test, or controller changes. `frames` holds absolute
## atlas cell indices in play order, so a 3-column sheet's second row is
## `[3, 4, 5]` and its third is `[6, 7, 8]`. `draw_size` / `offset` are view-space
## pixels around the unchanged token anchor. Each axis is capped at the larger
## of **64px** and **2× the geometric token baseline**, so a larger baseline is
## never shrunk. Views advance only their own clocks; the sim reads none of this.

## Per-axis sprite allowance. Monster geometry is 12px across (UnitView's
## TOKEN_RADIUS × 2), hero geometry is 10px across (RaidView's HERO_RADIUS × 2),
## so both currently resolve to the 64px ceiling. The `2× baseline` half keeps
## the rule honest if those geometric tokens ever grow past 32px.
const MAX_DRAW_SIZE_PX: float = 64.0
const MONSTER_BASELINE_PX: float = 12.0
const HERO_BASELINE_PX: float = 10.0

const SPRITES: Dictionary = {
	"dragon_whelp": {
		"texture": "res://isometric-parts-02/flying_dragon-1.1/PNG/144x128/flying_dragon-red.png",
		"frame_size": Vector2(144.0, 128.0),
		"columns": 3,
		# Row 2, cells 6-8: the south-facing three-frame wing flap.
		"frames": [6, 7, 8],
		"fps": 9.0,
		"draw_size": Vector2(51.0, 46.0),
		"offset": Vector2(0.0, -1.0),
	},
	"blue_dragon": {
		"texture": "res://isometric-parts-02/flying_dragon-1.1/PNG/144x128/flying_twin_headed_dragon-blue.png",
		"frame_size": Vector2(144.0, 128.0),
		"columns": 3,
		# Same 3x4 atlas as the whelp: row 2, cells 6-8, south-facing flap.
		"frames": [6, 7, 8],
		"fps": 8.0,
		"draw_size": Vector2(144.0, 128.0),
		"offset": Vector2(0.0, -2.0),
	},
	# The `art/` sheets below each loop one authored row as the monster's idle
	# stance. Row 0 is the front-facing loop on every multi-row sheet; wider
	# sheets use only the cells that carry the body (extra cells are cast/die or
	# duplicate rows and are intentionally left out).
	"slime": {
		"texture": "res://art/slime.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 8,
		# Row 0: six-frame squash/stretch hop.
		"frames": [0, 1, 2, 3, 4, 5],
		"fps": 8.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, 0.0),
	},
	"bat": {
		"texture": "res://art/bat.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 7,
		# Row 0: seven-frame wing flap.
		"frames": [1, 2, 3, 4, 5, 6],
		"fps": 12.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, 0.0),
	},
	"spider": {
		"texture": "res://art/spider11.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 10,
		# Row 0: seven-frame wing flap.
		"frames": [0,1,2,1],
		"fps": 2.0,
		"draw_size": Vector2(24.0, 24.0),
		"offset": Vector2(0.0, 0.0),
	},
	"zombie": {
		"texture": "res://art/threeformsPJ2.png",
		"frame_size": Vector2(106.0, 106.0),
		"columns": 3,
		# Row 0: seven-frame wing flap.
		"frames": [0],
		"fps": 2.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, 0.0),
	},
	"goblin_chief": {
		"texture": "res://art/male_wolfbrown_normal_wolf_all.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 9,
		# Row 0: seven-frame wing flap.
		"frames": [9,10,11],
		"fps": 2.0,
		"draw_size": Vector2(64.0, 64.0),
		"offset": Vector2(0.0, 0.0),
	},
	"shaman": {
		"texture": "res://art/adt_minotaur_shaman.png",
		"frame_size": Vector2(128.0, 128.0),
		"columns": 9,
		# Row 0: seven-frame wing flap.
		"frames": [0,1,2,1],
		"fps": 2.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, 0.0),
	},
	"skeleton": {
		"texture": "res://art/Skele_War.png",
		"frame_size": Vector2(32.0, 32.0),
		"columns": 4,
		# Row 0, cells 0-2: three-frame idle bob.
		"frames": [0, 1, 2],
		"fps": 6.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, 0.0),
	},
	"ghost": {
		"texture": "res://art/green-ghost.png",
		"frame_size": Vector2(32.0, 32.0),
		"columns": 1,
		# A single static frame; its roaming streak/flutter stays view-only.
		"frames": [0],
		"fps": 1.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, 0.0),
	},
	"mimic": {
		"texture": "res://art/chest_mimic.png",
		"frame_size": Vector2(16.0, 24.0),
		"columns": 5,
		# A single static frame; its roaming streak/flutter stays view-only.
		"frames": [1,0,3,4,4,3,0,1],
		"fps": 4.0,
		"draw_size": Vector2(32.0, 48.0),
		"offset": Vector2(0.0, 0.0),
	},	
	"goblin": {
		"texture": "res://art/goblin.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 11,
		# A single static frame; its roaming streak/flutter stays view-only.
		"frames": [0,1,2,3,4,5],
		"fps": 4.0,
		"draw_size": Vector2(24.0, 24.0),
		"offset": Vector2(0.0, 0.0),
	},	
	"seer": {
		"texture": "res://art/seer.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 7,
		# Row 0, cells 0-3: four-frame float. Cells 4-6 are cast/effect frames.
		"frames": [0, 1, 2, 3],
		"fps": 6.0,
		"draw_size": Vector2(64.0, 64.0),
		"offset": Vector2(0.0, 0.0),
	},
	"golem": {
		"texture": "res://art/golem-walk.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 7,
		# Row 0: seven-frame walk loop used as the golem's idle stance.
		"frames": [0, 1, 2, 3, 4, 5, 6],
		"fps": 7.0,
		"draw_size": Vector2(48.0, 48.0),
		"offset": Vector2(0.0, 0.0),
	},
	"imp": {
		"texture": "res://art/red-imp/walk - vanilla.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 4,
		# Row 0: four-frame walk loop used as the imp's idle stance.
		"frames": [0, 1, 2, 3],
		"fps": 8.0,
		"draw_size": Vector2(48.0, 48.0),
		"offset": Vector2(0.0, -2.0),
	},
}

## Empty by default: heroes keep their geometric tokens until a row is added.
## The row shape is identical to [member SPRITES], keyed by HeroState.def_id
## (`h1` peasant, `h2` fighter, `h3` wizard, `h4` cleric, `h5` dwarf,
## `h6` Turtle Knight).
const HERO_SPRITES: Dictionary = {}

static var _textures: Dictionary = {}


## Hard per-axis allowance. 64px wins for today's small tokens; a future token
## baseline larger than 32px still gets double its geometry instead of shrinking.
static func max_draw_size_for_baseline(baseline_px: float) -> float:
	return maxf(MAX_DRAW_SIZE_PX, maxf(0.0, baseline_px) * 2.0)


## Clamps a registered draw size into the allowance without changing its aspect
## or anchor. Negative/zero axes collapse to zero so views can fall back.
static func capped_draw_size(size: Vector2, baseline_px: float) -> Vector2:
	var cap: float = max_draw_size_for_baseline(baseline_px)
	return Vector2(clampf(size.x, 0.0, cap), clampf(size.y, 0.0, cap))


## Pure row helper so both registries share the same cap (and tests can check
## hero-sized rows even while HERO_SPRITES is empty).
static func draw_size_from_row(row: Dictionary, baseline_px: float) -> Vector2:
	return capped_draw_size(_vector(row.get("draw_size", null)), baseline_px)


static func has_art(def_id: String) -> bool:
	return not _row("monster", def_id).is_empty()


static func art_ids() -> Array[String]:
	return _art_ids("monster")


static func texture_path_for(def_id: String) -> String:
	return _texture_path_for("monster", def_id)


## Loaded once and shared by every token of the same monster. A missing asset
## returns null so UnitView keeps its geometric fallback instead of crashing.
static func texture_for(def_id: String) -> Texture2D:
	return _texture_for("monster", def_id)


static func clear_cache() -> void:
	_textures.clear()


static func frame_count_for(def_id: String) -> int:
	return _frame_count(_row("monster", def_id))


static func fps_for(def_id: String) -> float:
	return _fps(_row("monster", def_id))


## `phase_offset` desyncs multiple tokens of the same monster without giving any
## one of them gameplay state; UnitView passes the monster's instance id.
static func frame_index(def_id: String, time: float, phase_offset: int = 0) -> int:
	return _frame_index(_row("monster", def_id), time, phase_offset)


static func region_for(def_id: String, frame: int) -> Rect2:
	return _region_for(_row("monster", def_id), frame)


static func draw_size_for(def_id: String) -> Vector2:
	return draw_size_from_row(_row("monster", def_id), MONSTER_BASELINE_PX)


static func draw_offset_for(def_id: String) -> Vector2:
	return _vector(_row("monster", def_id).get("offset", null))


static func hero_has_art(def_id: String) -> bool:
	return not _row("hero", def_id).is_empty()


static func hero_art_ids() -> Array[String]:
	return _art_ids("hero")


static func hero_texture_path_for(def_id: String) -> String:
	return _texture_path_for("hero", def_id)


static func hero_texture_for(def_id: String) -> Texture2D:
	return _texture_for("hero", def_id)


static func hero_frame_count_for(def_id: String) -> int:
	return _frame_count(_row("hero", def_id))


static func hero_fps_for(def_id: String) -> float:
	return _fps(_row("hero", def_id))


## Hero ids desync same-archetype party members in RaidView, just like instance
## ids do for monsters.
static func hero_frame_index(def_id: String, time: float, phase_offset: int = 0) -> int:
	return _frame_index(_row("hero", def_id), time, phase_offset)


static func hero_region_for(def_id: String, frame: int) -> Rect2:
	return _region_for(_row("hero", def_id), frame)


static func hero_draw_size_for(def_id: String) -> Vector2:
	return draw_size_from_row(_row("hero", def_id), HERO_BASELINE_PX)


static func hero_draw_offset_for(def_id: String) -> Vector2:
	return _vector(_row("hero", def_id).get("offset", null))


static func _table(kind: String) -> Dictionary:
	if kind == "hero":
		return HERO_SPRITES
	return SPRITES


static func _row(kind: String, def_id: String) -> Dictionary:
	var value: Variant = _table(kind).get(def_id, null)
	if value is Dictionary:
		return value as Dictionary
	return {}


static func _art_ids(kind: String) -> Array[String]:
	var ids: Array[String] = []
	for def_id in _table(kind):
		ids.append(str(def_id))
	return ids


static func _texture_path_for(kind: String, def_id: String) -> String:
	return str(_row(kind, def_id).get("texture", ""))


static func _texture_for(kind: String, def_id: String) -> Texture2D:
	var path: String = _texture_path_for(kind, def_id)
	if path.is_empty():
		return null
	if _textures.has(path):
		return _textures[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var texture := load(path) as Texture2D
	_textures[path] = texture
	return texture


static func _frame_count(row: Dictionary) -> int:
	var frames: Variant = row.get("frames", [])
	if not (frames is Array):
		return 1
	return maxi(1, (frames as Array).size())


static func _fps(row: Dictionary) -> float:
	return maxf(0.001, float(row.get("fps", 8.0)))


static func _frame_index(row: Dictionary, time: float, phase_offset: int) -> int:
	var count: int = _frame_count(row)
	var step: int = int(floor(maxf(0.0, time) * _fps(row)))
	return wrapi(step + maxi(0, phase_offset), 0, count)


static func _region_for(row: Dictionary, frame: int) -> Rect2:
	if row.is_empty():
		return Rect2()
	var frames: Variant = row.get("frames", [])
	if not (frames is Array) or (frames as Array).is_empty():
		return Rect2()
	var cells: Array = frames as Array
	var cell: int = int(cells[wrapi(frame, 0, cells.size())])
	var columns: int = maxi(1, int(row.get("columns", 1)))
	var frame_size: Vector2 = _vector(row.get("frame_size", null))
	if frame_size.x <= 0.0 or frame_size.y <= 0.0:
		return Rect2()
	var column: int = cell % columns
	var row_index: int = int(floor(float(cell) / float(columns)))
	return Rect2(
		Vector2(float(column) * frame_size.x, float(row_index) * frame_size.y), frame_size
	)


static func _vector(value: Variant) -> Vector2:
	if value is Vector2:
		return value as Vector2
	return Vector2.ZERO
