class_name HeroArt
extends RefCounted

## Presentation-only sprite registry for RaidView heroes.
##
## Every hero starts as geometry. To switch one to an animated atlas sprite, add
## ONE row to [member SPRITES] — no model, data, sim, hit-test, or controller
## changes. `frames` holds absolute atlas cell indices in play order, so a
## 13-column sheet's front-facing row is `[312, 313]` for a two-frame row 24.
## `draw_size` / `offset` are view-space pixels around the unchanged token
## anchor. Each axis is capped at the larger of **64px** and **2× the geometric
## token baseline**, so a larger baseline is never shrunk. RaidView advances only
## its own clock; the sim reads none of this.

## Per-axis sprite allowance. Hero geometry is 10px across (RaidView's
## HERO_RADIUS × 2), so the 64px ceiling wins for today's tokens. The `2×
## baseline` half keeps the rule honest if that geometric token ever grows past
## 32px.
const MAX_DRAW_SIZE_PX: float = 64.0
const HERO_BASELINE_PX: float = 10.0

## Optional per-state clips. A row's top-level `frames`/`fps`/`texture` stay the
## idle clip; a `clips` entry only overrides the cells it needs, so LPC rows share
## the universal 13-column sheet. `walk` loops, `attack`/`death` hold their last
## frame, and RaidView swaps between them from read-only raid state.
const CLIP_IDS: Array[String] = ["idle", "walk", "attack", "death"]

## Keyed by HeroState.def_id (`h1` peasant, `h2` fighter, `h3` wizard,
## `h4` cleric, `h5` dwarf, `h6` Turtle Knight). Rows only need the front-facing
## idle strip; the raid view keeps its old geometric fallback for any hero that
## is not listed here.
const SPRITES: Dictionary = {
	# Universal LPC sheet: 13 columns × 54 rows of 64px frames. The idle block
	# is rows 22–25 (up, left, down, right) with two frames per direction; row 24
	# is the front-facing (down) pair, cells 312–313.
	"h1": {
		"texture": "res://art/character-spritesheet-peasant.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 13,
		"frames": [312, 313],
		"fps": 3.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, -3.0),
		"clips": {
			# Walk block rows 8–11; row 10 is front/down, cells 130–138.
			"walk": {
				"frames": [130, 131, 132, 133, 134, 135, 136, 137, 138],
				"fps": 8.0,
			},
			# Slash block rows 12–15; row 14 front, cells 182–187.
			"attack": {
				"frames": [182, 183, 184, 185, 186, 187],
				"fps": 12.0,
				"loop": false,
			},
			# Hurt row 20 (single direction), cells 260–265, held as the death pose.
			"death": {
				"frames": [260, 261, 262, 263, 264, 265],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"h2": {
		# 18-column LPC expanded sheet (1152×4480, 64px cells). Same row order as
		# the 13-column universal LPC sheet, but wider to fit shoot rows.
		"texture": "res://art/character-spritesheet-f.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 18,
		# Idle block rows 22–25; row 24 is front/down, cells 432–433.
		"frames": [432, 433],
		"fps": 3.0,
		"draw_size": Vector2(36.0, 36.0),
		"offset": Vector2(0.0, -3.0),
		"clips": {
			# Walk block rows 8–11; row 10 is front/down, cells 180–188.
			"walk": {
				"frames": [180, 181, 182, 183, 184, 185, 186, 187, 188],
				"fps": 8.0,
			},
			# Kung-fu style block ~2/3 down (rows 46-49), front/down row 48, cells 864-876.
			"attack": {
				"frames": [864, 865, 866, 867, 868, 869, 870, 871, 872, 873, 874, 875, 876, 919,920,921,922,923],
				"fps": 19.0,
				"loop": false,
			},
			# Hurt row 20 (single direction), cells 360–365, held as the death pose.
			"death": {
				"frames": [360, 361, 362, 363, 364, 365],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"h3": {
		"texture": "res://art/character-spritesheet-wizard.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 13,
		"frames": [130, 131, 132, 133, 134, 135],
		"fps": 3.0,
		"draw_size": Vector2(36.0, 36.0),
		"offset": Vector2(0.0, -3.0),
		"clips": {
			# Same front/down walk row as the hand-picked idle strip, full 9 cells.
			"walk": {
				"frames": [130, 131, 132, 133, 134, 135, 136, 137, 138],
				"fps": 8.0,
			},
			# Spellcast block rows 0–3; row 2 is front/down, cells 26–32.
			"attack": {
				"frames": [26, 27, 28, 29, 30, 31, 32],
				"fps": 10.0,
				"loop": false,
			},
			"death": {
				"frames": [260, 261, 262, 263, 264, 265],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"h4": {
		"texture": "res://art/baldricfrontwalksheet copy.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 9,
		"frames": [18, 19, 20, 21],
		"fps": 3.0,
		"draw_size": Vector2(36.0, 36.0),
		"offset": Vector2(0.0, -3.0),
		"clips": {
			# Front walk row (9 columns); cells 18–26.
			"walk": {
				"frames": [18, 19, 20, 21, 22, 23, 24, 25, 26],
				"fps": 8.0,
			},
			# 6x4 slash sheet, front row 2, cells 12–17.
			"attack": {
				"texture": "res://art/baldricSlashSheet.png",
				"columns": 6,
				"frames": [12, 13, 14, 15, 16, 17],
				"fps": 10.0,
				"loop": false,
			},
			# Single-row fall sheet, cells 0–5, held as the death pose.
			"death": {
				"texture": "res://art/baldricfallsheet copy.png",
				"columns": 6,
				"frames": [0, 1, 2, 3, 4, 5],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"h6": {
		# 18-column LPC expanded sheet (1152×4224, 64px cells), same layout as
		# the fighter sheet above: front/down walk row 10, slash row 14, hurt row
		# 20, idle row 24. The baldric sheet clips were copied from the cleric
		# row and drew the wrong character; use this sheet's own combat frames.
		"texture": "res://art/character-spritesheet-tk (1).png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 18,
		"frames": [432, 433],
		"fps": 3.0,
		"draw_size": Vector2(36.0, 36.0),
		"offset": Vector2(0.0, -3.0),
		"clips": {
			# Walk block rows 8–11; row 10 is front/down, cells 180–188.
			"walk": {
				"frames": [180, 181, 182, 183, 184, 185, 186, 187, 188],
				"fps": 8.0,
			},
			# New tk2 attack sheet: 497x104, 5 columns x 1 row.
			"attack": {
				"texture": "res://art/tk2.png",
				"frame_size": Vector2(99.0, 104.0),
				"columns": 5,
				"frames": [0, 1, 2, 3, 4],
				"fps": 10.0,
				"loop": false,
				"draw_size": Vector2(52.0, 54.0),
				"offset": Vector2(0.0, -6.0),
			},
			# Hurt row 20 (single direction), cells 360–365, held as the death pose.
			"death": {
				"frames": [360, 361, 362, 363, 364, 365],
				"fps": 8.0,
				"loop": false,
			},
		},
	},

	"h5": {
		"texture": "res://art/dwarf-m-002.png",
		"frame_size": Vector2(48.0, 64.0),
		"columns": 3,
		"frames": [7,8,9],
		"fps": 3.0,
		"draw_size": Vector2(24.0, 32.0),
		"offset": Vector2(0.0, -3.0),
		"clips": {
			# 3-column dwarf sheet (3×4 cells), row-major walk cells 3–5.
			"walk": {
				"frames": [3,4,5],
				"fps": 8.0,
			},
			# 6x4 slash sheet, front row 2, cells 12–17.
			"attack": {
				"texture": "res://art/dwarf-m-002.png",
				"columns": 3,
				"frames": [2, 6, 5],
				"fps": 6.0,
				"loop": false,
			},
			# Single-row fall sheet, cells 0–5, held as the death pose.
			"death": {
				"texture": "res://art/dwarf-m-002.png",
				"columns": 3,
				"frames": [0, 1, 2],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
} #closes the whole array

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


## Pure row helper so tests can check hero-sized rows even while [member SPRITES]
## is empty.
static func draw_size_from_row(row: Dictionary, baseline_px: float) -> Vector2:
	return capped_draw_size(_vector(row.get("draw_size", null)), baseline_px)


static func has_art(def_id: String) -> bool:
	return not _row(def_id).is_empty()


static func art_ids() -> Array[String]:
	var ids: Array[String] = []
	for def_id in SPRITES:
		ids.append(str(def_id))
	return ids


static func texture_path_for(def_id: String) -> String:
	return str(_row(def_id).get("texture", ""))


## Loaded once and shared by every token of the same hero. A missing asset
## returns null so RaidView keeps its geometric fallback instead of crashing.
static func texture_for(def_id: String) -> Texture2D:
	return _texture_at(texture_path_for(def_id))


static func clear_cache() -> void:
	_textures.clear()


static func frame_count_for(def_id: String) -> int:
	return _frame_count(_row(def_id))


static func fps_for(def_id: String) -> float:
	return _fps(_row(def_id))


## True when the row declares that state clip. `idle` always exists for a wired
## row; the other clips are opt-in, so views fall back to idle when absent.
static func has_clip(def_id: String, clip: String) -> bool:
	if clip.is_empty() or clip == "idle":
		return has_art(def_id)
	if not has_art(def_id):
		return false
	return not _clip_def(def_id, clip).is_empty()


static func clip_texture_path_for(def_id: String, clip: String) -> String:
	return str(_clip_row_or_idle(def_id, clip).get("texture", ""))


## Loads the clip's sheet (falling back to the idle texture when the clip is not
## registered) so a shared LPC atlas is only cached once.
static func clip_texture_for(def_id: String, clip: String) -> Texture2D:
	if not has_clip(def_id, clip):
		return texture_for(def_id)
	return _texture_at(clip_texture_path_for(def_id, clip))


static func clip_frame_count_for(def_id: String, clip: String) -> int:
	return _frame_count(_clip_row_or_idle(def_id, clip))


static func clip_fps_for(def_id: String, clip: String) -> float:
	return _fps(_clip_row_or_idle(def_id, clip))


## `walk` and `idle` loop; one-shot clips hold their final frame unless a row
## explicitly sets `loop`. RaidView uses this to clamp attack/death playback.
static func clip_loops(def_id: String, clip: String) -> bool:
	var row: Dictionary = _clip_row(def_id, clip)
	var default_loop: bool = clip.is_empty() or clip == "idle" or clip == "walk"
	return bool(row.get("loop", default_loop))


static func clip_duration_s(def_id: String, clip: String) -> float:
	return float(clip_frame_count_for(def_id, clip)) / clip_fps_for(def_id, clip)


## `time` is the clip's own age. Looping clips wrap (with an optional per-token
## phase offset); one-shots clamp to their last frame.
static func clip_frame_index(
	def_id: String, clip: String, time: float, phase_offset: int = 0
) -> int:
	var row: Dictionary = _clip_row_or_idle(def_id, clip)
	var count: int = _frame_count(row)
	var step: int = int(floor(maxf(0.0, time) * _fps(row)))
	if clip_loops(def_id, clip):
		return wrapi(step + maxi(0, phase_offset), 0, count)
	return clampi(step, 0, count - 1)


static func clip_region_for(def_id: String, clip: String, frame: int) -> Rect2:
	return _region_for(_clip_row_or_idle(def_id, clip), frame)


## `phase_offset` desyncs multiple tokens of the same hero without giving any one
## of them gameplay state; RaidView passes the hero's id.
static func frame_index(def_id: String, time: float, phase_offset: int = 0) -> int:
	return _frame_index(_row(def_id), time, phase_offset)


static func region_for(def_id: String, frame: int) -> Rect2:
	return _region_for(_row(def_id), frame)


static func draw_size_for(def_id: String) -> Vector2:
	return draw_size_from_row(_row(def_id), HERO_BASELINE_PX)


static func draw_offset_for(def_id: String) -> Vector2:
	return _vector(_row(def_id).get("offset", null))


## Clip-aware draw size/offset (falls back to base row when clip has no override).
static func clip_draw_size_for(def_id: String, clip: String) -> Vector2:
	return draw_size_from_row(_clip_row_or_idle(def_id, clip), HERO_BASELINE_PX)


static func clip_draw_offset_for(def_id: String, clip: String) -> Vector2:
	return _vector(_clip_row_or_idle(def_id, clip).get("offset", null))


static func _row(def_id: String) -> Dictionary:
	var value: Variant = SPRITES.get(def_id, null)
	if value is Dictionary:
		return value as Dictionary
	return {}


static func _texture_at(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _textures.has(path):
		return _textures[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var texture := load(path) as Texture2D
	_textures[path] = texture
	return texture


## Raw `clips[clip]` entry, or `{}` when the row does not register that state.
static func _clip_def(def_id: String, clip: String) -> Dictionary:
	if clip.is_empty() or clip == "idle":
		return {}
	var clips: Variant = _row(def_id).get("clips", null)
	if not (clips is Dictionary):
		return {}
	var entry: Variant = (clips as Dictionary).get(clip, null)
	if entry is Dictionary:
		return entry as Dictionary
	return {}


## Parent row merged with the clip's overrides. Keeping the parent fields means
## a clip only declares the cells/fps/texture it changes; `clips` itself is
## dropped so the merged row is a plain single-clip row.
static func _clip_row(def_id: String, clip: String) -> Dictionary:
	var base: Dictionary = _row(def_id)
	if base.is_empty() or clip.is_empty() or clip == "idle":
		return base
	var entry: Dictionary = _clip_def(def_id, clip)
	if entry.is_empty():
		return {}
	var merged: Dictionary = base.duplicate()
	merged.erase("clips")
	for key in entry:
		merged[key] = entry[key]
	return merged


static func _clip_row_or_idle(def_id: String, clip: String) -> Dictionary:
	var row: Dictionary = _clip_row(def_id, clip)
	if not row.is_empty():
		return row
	return _row(def_id)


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
