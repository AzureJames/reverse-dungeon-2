class_name TrapArt
extends RefCounted

## Presentation-only sprite registry for UnitView traps.
##
## Copy of the hero/monster art pattern: one row per trap id, optional clips.
## Idle loops; `activate` plays once on trap trigger then returns to idle.
## Fallback to the geometric glyph when no art exists.

const MAX_DRAW_SIZE_PX: float = 64.0
const TRAP_BASELINE_PX: float = 14.0
const CLIP_IDS: Array[String] = ["idle", "activate"]

const SPRITES: Dictionary = {
	"spike_pit": {
		"texture": "res://art/spike-animationcc0.png",
		# 5 frames in a 125x21 strip (21x21 frames with 1px gaps / left padding).
		"frame_rects": [
			Rect2(6.0, 0.0, 21.0, 21.0),
			Rect2(28.0, 0.0, 21.0, 21.0),
			Rect2(50.0, 0.0, 21.0, 21.0),
			Rect2(72.0, 0.0, 21.0, 21.0),
			Rect2(94.0, 0.0, 21.0, 21.0),
		],
		"frames": [0],
		"fps": 1.0,
		"draw_size": Vector2(24.0, 24.0),
		"offset": Vector2(0.0, 0.0),
		"clips": {
			"activate": {
				"frames": [0, 1, 2, 3, 4, 3, 2, 1, 0],
				"fps": 18.0,
				"loop": false,
			},
		},
	},
	"mine": {
		"texture": "res://art/mine.png",
		# 5 frames in a 125x21 strip (21x21 frames with 1px gaps / left padding).
		"frame_rects": [
			Rect2(0.0, 0.0, 134.0, 96.0),
		],
		"frames": [0],
		"fps": 1.0,
		"draw_size": Vector2(67.0, 48.0),
		"offset": Vector2(0.0, -10.0),
		#"clips": {
			#"activate": {
				#"frames": [0, 1, 2, 3, 4, 3, 2, 1, 0],
				#"fps": 18.0,
				#"loop": false,
			#},
		#},
	},
	"silent_maw": {
		"texture": "res://art/silent.png",
		# 5 frames in a 125x21 strip (21x21 frames with 1px gaps / left padding).
		"frame_rects": [
			Rect2(0.0, 0.0, 128.0, 128.0),
			Rect2(128.0, 0.0, 128.0, 128.0),
			Rect2(256.0, 0.0, 128.0, 128.0),
			Rect2(0.0, 128.0, 128.0, 128.0),
			Rect2(128.0, 128.0, 128.0, 128.0),
			Rect2(256.0, 128.0, 128.0, 128.0),
			Rect2(0.0, 256.0, 128.0, 128.0),
			Rect2(128.0, 256.0, 128.0, 128.0),
			Rect2(256.0, 256.0, 128.0, 128.0),
	
		],
		"frames": [8],
		"fps": 1.0,
		"draw_size": Vector2(128.0, 128.0),
		"offset": Vector2(0.0, -17.0),
		"clips": {
			"activate": {
				"frames": [8,7,6,5, 4, 3, 2, 1, 0,3,5,7,4,2,0,1,2,3,4,5,6,7,8],
				"fps": 15.0,
				"loop": false,
			},
		},
	},
	"poisoned_spike_maze": {
		"texture": "res://art/poison-spike.png",
		# 12 frames in a 768x64 strip (64x64 frames).
		"frame_rects": [
			Rect2(0.0, 0.0, 64.0, 64.0),
			Rect2(64.0, 0.0, 64.0, 64.0),
			Rect2(128.0, 0.0, 64.0, 64.0),
			Rect2(192.0, 0.0, 64.0, 64.0),
			Rect2(256.0, 0.0, 64.0, 64.0),
			Rect2(320.0, 0.0, 64.0, 64.0),
			Rect2(384.0, 0.0, 64.0, 64.0),
			Rect2(448.0, 0.0, 64.0, 64.0),
			Rect2(512.0, 0.0, 64.0, 64.0),
			Rect2(576.0, 0.0, 64.0, 64.0),
			Rect2(640.0, 0.0, 64.0, 64.0),
			Rect2(704.0, 0.0, 64.0, 64.0),
		],
		"frames": [0],
		"fps": 6.0,
		"draw_size": Vector2(64.0, 64.0),
		"offset": Vector2(0.0, -16.0),
		"clips": {
			"activate": {
				"frames": [0, 1, 3, 5, 7, 9, 10, 11, 12, 11, 9, 7, 5, 3, 5 , 8, 10, 7, 4, 1, 0],
				"fps": 18.0,
				"loop": false,
			},
		},
	},
	"skullsplitter": {
		"texture": "res://art/swinging_scythe-correct-size-wood.png",
		# 4x4 sheet (716x500). Columns use detected transparent gaps; rows use 125px grid.
		"frame_rects": [
			Rect2(2.0, 0.0, 174.0, 125.0),
			Rect2(181.0, 0.0, 174.0, 125.0),
			Rect2(360.0, 0.0, 174.0, 125.0),
			Rect2(539.0, 0.0, 174.0, 125.0),
			Rect2(2.0, 125.0, 174.0, 125.0),
			Rect2(181.0, 125.0, 174.0, 125.0),
			Rect2(360.0, 125.0, 174.0, 125.0),
			Rect2(539.0, 125.0, 174.0, 125.0),
			Rect2(2.0, 250.0, 174.0, 125.0),
			Rect2(181.0, 250.0, 174.0, 125.0),
			Rect2(360.0, 250.0, 174.0, 125.0),
			Rect2(539.0, 250.0, 174.0, 125.0),
			Rect2(2.0, 375.0, 174.0, 125.0),
			Rect2(181.0, 375.0, 174.0, 125.0),
			Rect2(360.0, 375.0, 174.0, 125.0),
			Rect2(539.0, 375.0, 174.0, 125.0),
		],
		"frames": [0],
		"fps": 1.0,
		# Large display; TrapArt caps to 64px max axis.
		"draw_size": Vector2(64.0, 64.0),
		"offset": Vector2(0.0, -18.0),
		"clips": {
			"activate": {
				"frames": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0],
				"fps": 16.0,
				"loop": false,
			},
		},
	},
	
}

static var _textures: Dictionary = {}


static func max_draw_size_for_baseline(baseline_px: float) -> float:
	return maxf(MAX_DRAW_SIZE_PX, maxf(0.0, baseline_px) * 2.0)


static func capped_draw_size(size: Vector2, baseline_px: float) -> Vector2:
	var cap: float = max_draw_size_for_baseline(baseline_px)
	return Vector2(clampf(size.x, 0.0, cap), clampf(size.y, 0.0, cap))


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


static func texture_for(def_id: String) -> Texture2D:
	return _texture_at(texture_path_for(def_id))


static func clear_cache() -> void:
	_textures.clear()


static func frame_count_for(def_id: String) -> int:
	return _frame_count(_row(def_id))


static func fps_for(def_id: String) -> float:
	return _fps(_row(def_id))


static func has_clip(def_id: String, clip: String) -> bool:
	if clip.is_empty() or clip == "idle":
		return has_art(def_id)
	if not has_art(def_id):
		return false
	return not _clip_def(def_id, clip).is_empty()


static func clip_texture_path_for(def_id: String, clip: String) -> String:
	return str(_clip_row_or_idle(def_id, clip).get("texture", ""))


static func clip_texture_for(def_id: String, clip: String) -> Texture2D:
	if not has_clip(def_id, clip):
		return texture_for(def_id)
	return _texture_at(clip_texture_path_for(def_id, clip))


static func clip_frame_count_for(def_id: String, clip: String) -> int:
	return _frame_count(_clip_row_or_idle(def_id, clip))


static func clip_fps_for(def_id: String, clip: String) -> float:
	return _fps(_clip_row_or_idle(def_id, clip))


static func clip_loops(def_id: String, clip: String) -> bool:
	var row: Dictionary = _clip_row(def_id, clip)
	var default_loop: bool = clip.is_empty() or clip == "idle" or clip == "walk"
	return bool(row.get("loop", default_loop))


static func clip_duration_s(def_id: String, clip: String) -> float:
	return float(clip_frame_count_for(def_id, clip)) / clip_fps_for(def_id, clip)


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


static func frame_index(def_id: String, time: float, phase_offset: int = 0) -> int:
	return _frame_index(_row(def_id), time, phase_offset)


static func region_for(def_id: String, frame: int) -> Rect2:
	return _region_for(_row(def_id), frame)


static func draw_size_for(def_id: String) -> Vector2:
	return draw_size_from_row(_row(def_id), TRAP_BASELINE_PX)


static func draw_offset_for(def_id: String) -> Vector2:
	return _vector(_row(def_id).get("offset", null))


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
	var index: int = wrapi(frame, 0, cells.size())
	# Explicit per-frame rects (for irregular strips).
	var rects: Variant = row.get("frame_rects", null)
	if rects is Array:
		var rect_array: Array = rects as Array
		var rect_index: int = int(cells[index])
		if rect_index >= 0 and rect_index < rect_array.size():
			var rect_value: Variant = rect_array[rect_index]
			if rect_value is Rect2:
				return rect_value as Rect2
			if rect_value is Array and (rect_value as Array).size() >= 4:
				var r: Array = rect_value as Array
				return Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	# Uniform grid fallback.
	var cell: int = int(cells[index])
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
