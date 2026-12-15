class_name MonsterArt
extends RefCounted

## Presentation-only sprite registry for UnitView monsters.
##
## Every token starts as geometry. To switch one to an animated atlas sprite, add
## ONE row to [member SPRITES] — no model, data, sim, hit-test, or controller
## changes. `frames` holds absolute atlas cell indices in play order, so a
## 3-column sheet's second row is `[3, 4, 5]` and its third is `[6, 7, 8]`.
## `draw_size` / `offset` are view-space pixels around the unchanged token
## anchor. Each axis is capped at the larger of **64px** and **2× the geometric
## token baseline**, so a larger baseline is never shrunk. UnitView advances only
## its own clock; the sim reads none of this. Heroes use the parallel [HeroArt]
## registry.

## Per-axis sprite allowance. Monster geometry is 12px across (UnitView's
## TOKEN_RADIUS × 2), so it currently resolves to the 64px ceiling. The `2×
## baseline` half keeps the rule honest if that geometric token ever grows past
## 32px.
const MAX_DRAW_SIZE_PX: float = 64.0
const MONSTER_BASELINE_PX: float = 12.0

## Optional per-state clips. A row's top-level `frames`/`fps`/`texture` stay the
## idle clip; a `clips` entry only overrides the cells it needs, so sheets that
## share an atlas reuse the row's `frame_size`/`columns`/`draw_size`/`offset`.
## `walk` loops, `attack`/`death` hold their last frame, and UnitView swaps
## between them from read-only raid state.
const CLIP_IDS: Array[String] = ["idle", "walk", "attack", "death"]

const SPRITES: Dictionary = {
	"dragon_whelp": {
		"texture": "res://isometric-parts-02/flying_dragon-1.1/PNG/144x128/flying_dragon-red.png",
		"frame_size": Vector2(144.0, 128.0),
		"columns": 3,
		# Row 2, cells 6-8: the south-facing three-frame wing flap.
		"frames": [6, 7, 8],
		"portrait": 6,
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
		"portrait": 0,
		"fps": 8.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, 0.0),
		"clips": {
			# Last 3 rows (rows 1-3): 8 + 6 + 8 populated cells.
			"attack": {
				"frames": [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 24, 25, 26, 27, 28, 29, 30, 31],
				"fps": 10.0,
				"loop": false,
			},
			# Single death frame.
			"death": {
				"frames": [3],
				"fps": 1.0,
				"loop": false,
			},
		},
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
		"clips": {
			"death": {"frames": [1,7],}
		}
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
		"clips": {
			# First 3 rows (rows 0-2).
			"attack": {
				"frames": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29],
				"fps": 10.0,
				"loop": false,
			},
			# Last 2 rows (rows 3-4); row 4 has 4 populated frames.
			"death": {
				"frames": [30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"zombie": {
		# Universal LPC sheet: 13 columns x 54 rows of 64px frames (832x3456).
		# Front-facing (down) idle, row 24.
		"texture": "res://art/character-spritesheet-frank.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 13,
		"frames": [312, 313],
		"fps": 3.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, -3.0),
		"clips": {
			# Walk block row 10 front/down, cells 130-138.
			"walk": {
				"frames": [130, 131, 132, 133, 134, 135, 136, 137, 138],
				"fps": 8.0,
			},
			# Slash block row 14 front, cells 182-187.
			"attack": {
				"frames": [182, 183, 184, 185, 186, 187],
				"fps": 10.0,
				"loop": false,
			},
			# Hurt row 20, cells 260-265, held as death pose.
			"death": {
				"frames": [260, 261, 262, 263, 264, 265],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"flesh_golem": {
		# Universal LPC sheet: 13 columns x 54 rows of 64px frames (832x3456).
		# Front-facing (down) idle, row 24.
		"texture": "res://art/character-spritesheet-frank2.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 13,
		"frames": [312, 313],
		"fps": 3.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, -3.0),
		"clips": {
			# Walk block row 10 front/down, cells 130-138.
			"walk": {
				"frames": [130, 131, 132, 133, 134, 135, 136, 137, 138],
				"fps": 8.0,
			},
			# Slash block row 14 front, cells 182-187.
			"attack": {
				"frames": [182, 183, 184, 185, 186, 187],
				"fps": 10.0,
				"loop": false,
			},
			# Hurt row 20, cells 260-265, held as death pose.
			"death": {
				"frames": [260, 261, 262, 263, 264, 265],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"goblin_chief": {
		"texture": "res://art/male_wolfbrown_normal_wolf_all (2) (4).png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 8,
		# Left-facing idle (row 1).
		"frames": [9,10],
		"fps": 4.0,
		"draw_size": Vector2(64.0, 64.0),
		"offset": Vector2(0.0, 0.0),
		"clips": {
			# Left-facing attack (row 5).
			"attack": {
				"frames": [42,43,44,43,42],
				"fps": 10.0,
				"loop": false,
			},
			# Death (row 7, 4 frames), held on last frame.
			"death": {
				"frames": [56, 57, 58, 59],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"shaman": {
		"texture": "res://art/mino.png",
		"frame_size": Vector2(128.0, 128.0),
		"columns": 9,
		# Row 0: seven-frame wing flap.
		"frames": [0,1,2,1],
		"fps": 2.0,
		"draw_size": Vector2(40.0, 40.0),
		"offset": Vector2(0.0, 0.0),
		"clips": {
			# Assumption: row 1 as attack (9 frames). Adjust if a different row is intended.
			"attack": {
				"frames": [9, 91,92,93],
				"fps": 9.0,
				"loop": false,
			},
			# Last 4 frames (row 11, last 4 populated cells).
			"death": {
				"frames": [100, 101, 102],
				"fps": 7.0,
				"loop": false,
			},
		},
	},
	"skeleton": {
		"texture": "res://art/Skele_War (1).png",
		"frame_size": Vector2(32.0, 32.0),
		"columns": 3,
		# Row 0, cells 0-2: three-frame idle bob.
		"frames": [0, 1, 2],
		"fps": 6.0,
		"draw_size": Vector2(28.0, 28.0),
		"offset": Vector2(0.0, 0.0),
"clips": {
			# Third row (row 2), cells 22-32.
			"attack": {
				"frames": [1,3,4,3,1],
				"fps": 6.0,
				"loop": false,
			},
			# Last row (row 4), cells 44-48.
			"death": {
				"frames": [4,5],
				"fps": 1.0,
				"loop": false,
			},
		},
	},
	"ghost": {
		"texture": "res://art/green-ghost.png",
		"frame_size": Vector2(32.0, 32.0),
		"columns": 2,
		# A single static frame; its roaming streak/flutter stays view-only.
		"frames": [0,1,2,1],
		"fps": 4.0,
		"draw_size": Vector2(32.0, 32.0),
		"offset": Vector2(0.0, 0.0),
	},
	"mimic": {
		"texture": "res://art/chest_mimic (2).png",
		"frame_size": Vector2(16.0, 24.0),
		"columns": 6,
		# Row 0 idle/chomp loop (new sheet).
		"frames": [0, 1, 2, 3, 4, 5, 4, 3, 2, 1],
		"fps": 6.0,
		"draw_size": Vector2(24.0, 32.0),
		"offset": Vector2(0.0, 0.0),
		"clips": {
			# Row 1 lick/attack.
			"attack": {
				"frames": [6, 7, 8, 9, 10, 11],
				"fps": 8.0,
				"loop": false,
			},
		},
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
		"clips": {
			# Third row (row 2), cells 22-32.
			"attack": {
				"frames": [22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32],
				"fps": 10.0,
				"loop": false,
			},
			# Last row (row 4), cells 44-48.
			"death": {
				"frames": [44, 45, 46, 47, 48],
				"fps": 8.0,
				"loop": false,
			},
		},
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
		"clips": {
			"walk": {
				"texture": "res://art/golem-walk.png",
				"columns": 7,
				# Row 0, cells 0-6: front-facing stride.
				"frames": [0, 1, 2, 3, 4, 5, 6],
				"fps": 7.0,
			},
			"attack": {
				"texture": "res://art/golem-atk.png",
				"columns": 7,
				# Row 0, cells 0-6: front-facing punch, held on the last frame.
				"frames": [0, 1, 2, 3, 4, 5, 6],
				"fps": 9.0,
				"loop": false,
			},
			"death": {
				"texture": "res://art/golem-die.png",
				"columns": 7,
				# Row 0, cells 0-6: front-facing collapse, held on the last frame.
				"frames": [0, 1, 2, 3, 4, 5, 6],
				"fps": 8.0,
				"loop": false,
			},
		},
	},
	"magician": {
		"texture": "res://art/imp-walk - sword.png",
		"frame_size": Vector2(64.0, 64.0),
		"columns": 4,
		# Row 0: four-frame walk loop used as the imp's idle stance.
		"frames": [0, 1, 2, 3],
		"fps": 8.0,
		"draw_size": Vector2(24.0, 24.0),
		"offset": Vector2(0.0, -2.0),
		"clips": {
			"walk": {
				"texture": "res://art/imp-walk - sword.png",
				"columns": 4,
				# Row 0, cells 0-3: front-facing stride.
				"frames": [0, 1, 2, 3],
				"fps": 8.0,
			},
			"attack": {
				"texture": "res://art/imp-attack - sword.png",
				"columns": 4,
				# Row 0, cells 0-3: front-facing swipe, held on the last frame.
				"frames": [0, 1, 2, 5, 10, 5, 3],
				"fps": 10.0,
				"loop": false,
			},
			"death": {
				"texture": "res://art/imp death g.png",
				"columns": 7,
				# Single row, cells 0-6: front-facing collapse, held at the end.
				"frames": [0, 1, 2, 3, 4, 5, 6],
				"fps": 10.0,
				"loop": false,
			},
		},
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
		"clips": {
			"walk": {
				"texture": "res://art/red-imp/walk - vanilla.png",
				"columns": 4,
				# Row 0, cells 0-3: front-facing stride.
				"frames": [0, 1, 2, 3],
				"fps": 8.0,
			},
			"attack": {
				"texture": "res://art/red-imp/attack - vanilla.png",
				"columns": 4,
				# Row 0, cells 0-3: front-facing swipe, held on the last frame.
				"frames": [0, 1, 2, 3],
				"fps": 10.0,
				"loop": false,
			},
			"death": {
				"texture": "res://art/red-imp/imp death.png",
				"columns": 7,
				# Single row, cells 0-6: front-facing collapse, held at the end.
				"frames": [0, 1, 2, 3, 4, 5, 6],
				"fps": 10.0,
				"loop": false,
			},
		},
	},
}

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


## Pure row helper so the draw-size cap can be checked without a live registry
## row.
static func draw_size_from_row(row: Dictionary, baseline_px: float) -> Vector2:
	return capped_draw_size(_vector(row.get("draw_size", null)), baseline_px)


static func has_art(def_id: String) -> bool:
	return not _row(def_id).is_empty()


static func art_ids() -> Array[String]:
	return _art_ids()


static func texture_path_for(def_id: String) -> String:
	return _texture_path_for(def_id)


## Loaded once and shared by every token of the same monster. A missing asset
## returns null so UnitView keeps its geometric fallback instead of crashing.
static func texture_for(def_id: String) -> Texture2D:
	return _texture_for(def_id)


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
## explicitly sets `loop`. UnitView uses this to clamp attack/death playback.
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


## `phase_offset` desyncs multiple tokens of the same monster without giving any
## one of them gameplay state; UnitView passes the monster's instance id.
static func frame_index(def_id: String, time: float, phase_offset: int = 0) -> int:
	return _frame_index(_row(def_id), time, phase_offset)


static func region_for(def_id: String, frame: int) -> Rect2:
	return _region_for(_row(def_id), frame)


static func draw_size_for(def_id: String) -> Vector2:
	return draw_size_from_row(_row(def_id), MONSTER_BASELINE_PX)


static func draw_offset_for(def_id: String) -> Vector2:
	return _vector(_row(def_id).get("offset", null))


## One-frame portrait for UI cards. Uses the row's explicit `portrait` atlas cell
## when present, otherwise falls back to the first idle frame. Returns an empty
## rect when the monster has no art.
static func portrait_region_for(def_id: String) -> Rect2:
	var row: Dictionary = _row(def_id)
	if row.is_empty():
		return Rect2()
	var frame: int = -1
	if row.has("portrait"):
		frame = int(row["portrait"])
	else:
		var frames: Variant = row.get("frames", [])
		if frames is Array and not (frames as Array).is_empty():
			frame = int((frames as Array)[0])
	if frame < 0:
		return Rect2()
	var columns: int = maxi(1, int(row.get("columns", 1)))
	var frame_size: Vector2 = _vector(row.get("frame_size", null))
	if frame_size.x <= 0.0 or frame_size.y <= 0.0:
		return Rect2()
	var column: int = frame % columns
	var row_index: int = int(floor(float(frame) / float(columns)))
	return Rect2(Vector2(float(column) * frame_size.x, float(row_index) * frame_size.y), frame_size)


static func portrait_texture_for(def_id: String) -> Texture2D:
	if not has_art(def_id):
		return null
	return texture_for(def_id)


static func _row(def_id: String) -> Dictionary:
	var value: Variant = SPRITES.get(def_id, null)
	if value is Dictionary:
		return value as Dictionary
	return {}


static func _art_ids() -> Array[String]:
	var ids: Array[String] = []
	for def_id in SPRITES:
		ids.append(str(def_id))
	return ids


static func _texture_path_for(def_id: String) -> String:
	return str(_row(def_id).get("texture", ""))


static func _texture_for(def_id: String) -> Texture2D:
	return _texture_at(_texture_path_for(def_id))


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
## a clip only declares the cells/fps it changes; `clips` itself is dropped so
## the merged row is a plain single-clip row.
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
