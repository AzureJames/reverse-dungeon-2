class_name UnitView
extends Node2D


class _ForgedPopupNode extends Node2D:
	var view: Node2D = null

	func _draw() -> void:
		if view != null and view.has_method("_draw_forged_popups"):
			view.call("_draw_forged_popups", self)

## Draws placed monsters above the build overlay in every phase. The view reads
## GameState directly; the controller owns redraws. Downed monsters stay visible
## (grey) until the next build phase restores them.

const TOKEN_RADIUS: float = 6.0
## Settled defender row geometry is owned by CombatLayout so the raid sim's melee
## points and this draw pass never diverge. 18px per side leaves 36px between
## bodies, so two 16px HP bars keep clear air between them.
const TOKEN_GAP: float = CombatLayout.TOKEN_GAP
## Settled monsters, eggs, and traps sit below the hero formation; roaming bats
## stay near the corridor centre because they interpolate between room centres.
const TOKEN_OFFSET_Y: float = CombatLayout.TOKEN_OFFSET_Y
const ROAM_OFFSET_Y: float = 8.0
const _TrapArt = preload("res://scripts/ui/trap_art.gd")
const OUTLINE: Color = Color(0.02, 0.03, 0.05, 0.95)
const DOWNED_COLOR: Color = Color(0.42, 0.44, 0.48, 0.9)
const HP_BACK: Color = Color(0.02, 0.03, 0.05, 0.9)
const HP_GOOD: Color = Color(0.35, 0.9, 0.45, 1.0)
const HP_HURT: Color = Color(0.95, 0.72, 0.2, 1.0)
const HP_LOW: Color = Color(0.95, 0.28, 0.22, 1.0)
const HP_WIDTH: float = 16.0
const HP_HEIGHT: float = 3.0
const HP_OFFSET_Y: float = 8.0
const TRAP_RADIUS: float = 7.0
const TRAP_ARMED: Color = Color(0.92, 0.34, 0.22, 1.0)
const TRAP_REVEALED: Color = Color(0.35, 0.92, 0.95, 1.0)
## Detected-trap eye badge and ring: cyan so it stays legible over both the
## geometric glyph and art-backed trap sprites. Driven by a view clock only.
const TRAP_EYE_COLOR: Color = Color(0.48, 0.92, 1.0, 1.0)
const TRAP_EYE_BACK: Color = Color(0.02, 0.05, 0.09, 0.92)
const TRAP_EYE_OFFSET: Vector2 = Vector2(13.0, -13.0)
const TRAP_EYE_RADIUS: float = 6.0
const TRAP_REVEALED_RING_MIN: float = 9.0
const TRAP_REVEALED_RING_MAX: float = 12.0
const TRAP_REVEALED_PULSE_PERIOD: float = 1.2
const ITEM_GOLD: Color = Color(1.0, 0.84, 0.32, 1.0)
const EGG_SHELL: Color = Color(0.94, 0.89, 0.74, 1.0)
const EGG_PIP: Color = Color(0.2, 0.16, 0.12, 0.95)
const EGG_READY: Color = Color(1.0, 0.84, 0.32, 1.0)
const EGG_RADIUS_X: float = 5.0
const EGG_RADIUS_Y: float = 7.0
## Roaming bat cue: faint chevrons in flight, a stronger wing flutter on landing.
const BAT_TRAIL_COLOR: Color = Color(0.76, 0.62, 0.98, 1.0)
const BAT_FLUTTER_COLOR: Color = Color(0.92, 0.82, 1.0, 1.0)
const BAT_CUE_WIDTH: float = 1.6
## A gold ring marks the placed monster picked for the two-click item flow.
const SELECT_RING: Color = Color(1.0, 0.86, 0.36, 0.95)
const SELECT_RING_SOFT: Color = Color(1.0, 0.86, 0.36, 0.35)

## BUILD sell affordance: the same forged-button language as the RAID ULT
## button, but gold and anchored to the hovered/pinned monster token.
const SELL_FONT = preload("res://MedievalSharp-Regular.ttf")
const SELL_FONT_SIZE: int = 12
const SELL_BUTTON_HEIGHT: float = 20.0
const SELL_BUTTON_MIN_WIDTH: float = 58.0
const SELL_BUTTON_PAD_X: float = 14.0
const SELL_BUTTON_GAP: float = 10.0
const SELL_GLOW: Color = Color(1.0, 0.81, 0.32, 1.0)
const SELL_EDGE: Color = Color(0.04, 0.03, 0.02, 0.98)
const SELL_FACE: Color = Color(0.18, 0.13, 0.05, 0.97)
const SELL_FACE_DARK: Color = Color(0.07, 0.05, 0.02, 0.97)
const SELL_RING: Color = Color(1.0, 0.84, 0.34, 0.95)
const SELL_DISABLED_GLOW: Color = Color(0.62, 0.64, 0.68, 0.9)
const SELL_DISABLED_FACE: Color = Color(0.14, 0.14, 0.15, 0.97)
const SELL_DISABLED_EDGE: Color = Color(0.28, 0.29, 0.31, 0.95)
const FORGED_BUTTON_GAP: float = 4.0
const FORGED_ROW_STEP: float = SELL_BUTTON_HEIGHT + FORGED_BUTTON_GAP
const MOVE_LABEL: String = "MOVE"
const CANCEL_MOVE_LABEL: String = "CANCEL"
## Armed-move monster visual: dim and desaturate the token so it reads as
## disabled while the player picks a destination room.
const MONSTER_DISABLED_COLOR: Color = Color(0.42, 0.44, 0.48, 0.55)
const MONSTER_DISABLED_TINT: Color = Color(0.45, 0.47, 0.52, 0.55)
## Popup anchor matches BuildOverlay's monster ghost slot; kept local so this
## view does not depend on another view class at compile time.
const PLACE_GHOST_OFFSET: Vector2 = Vector2(0.0, 8.0)
const PLACE_GHOST_OCCUPIED_OFFSET_X: float = 8.0
const PLACE_GHOST_RADIUS: float = 6.0
const PLACE_EGG_RADIUS: float = 8.0
## EQUIP hint sits to the right of the monster token, clear of the SELL button
## above it and still inside the room so the forged button is clickable.
const EQUIP_OFFSET_X: float = 38.0

## Hit feedback is shared with RaidView in HitFx: a short white flash and a brief
## squash/stretch punch. Each view keeps its own per-id store; only the envelope
## is shared, and none of it touches build or combat rules.

## Placement stamp: a freshly placed token lands flat, overshoots tall, then
## settles. The matching dust ring lives in VfxLayer; neither reads build rules.
const PLACEMENT_STAMP_SECONDS: float = 0.38
const PLACEMENT_SQUASH_FLAT: float = 0.55
const PLACEMENT_SQUASH_TALL: float = 1.10

## Sell button forge gleam: a thin bright slash sweeps the live BUILD-only
## button. Driven by _sell_time, which only advances while a target is hovered.
const SELL_GLEAM_PERIOD_SECONDS: float = 1.4
const SELL_GLEAM_ALPHA: float = 0.9
const SELL_GLEAM_WIDTH: float = 14.0

var hovered_monster_id: int = -1
var pinned_monster_id: int = -1
## BUILD-only armed move: the token is drawn disabled and its MOVE button flips
## to CANCEL until a valid room places it. Presentation only; BuildSystem owns
## the actual move.
var moving_monster_id: int = -1
## BUILD-only pick for the item flow: monster -> item or item -> monster.
var selected_monster_id: int = -1
## One trap per room, so the room id is its sell identity.
var hovered_trap_room: int = -1
var pinned_trap_room: int = -1
## Built corridor gaps are sold as an edge (low id, high id). A disabled sale
## still draws a grey button so the hover explains why it cannot be sold.
var hovered_corridor: Vector2i = DungeonGraph.INVALID_EDGE
var pinned_corridor: Vector2i = DungeonGraph.INVALID_EDGE
## BUILD-only PLACE HERE popup for a picked Buy Monster card. It reuses the
## forged SELL button style and mirrors placement legality; clicking it still
## goes through the normal room-click placement path.
var place_here_room: int = -1
var place_here_valid: bool = false
var place_here_is_egg: bool = false
## BUILD-only EQUIP hint for an armed item card and a hovered placed monster.
## It reuses the same forged button style and routes clicks to that exact token.
var equip_hint_monster_id: int = -1
var equip_hint_valid: bool = false
## BUILD-only armed item card: SELL/MOVE popups step aside so the hovered
## monster shows only the forged EQUIP button.
var item_armed: bool = false
var _monster_hits: Dictionary = {}
var _egg_hits: Dictionary = {}
var _placement_stamps: Dictionary = {}
var _sell_time: float = 0.0
var _place_time: float = 0.0
var _equip_time: float = 0.0
## Incubation shimmer / ready-pulse clock. Only advances while eggs exist.
var _egg_time: float = 0.0
## Bat trail/flutter clock. Only advances while a roaming bat is visible.
var _bat_time: float = 0.0
## View-only animated-sprite clock. Only advances while a registered sprite is
## on the board; the sim never reads it.
var _monster_art_time: float = 0.0
## Per-monster clip tracking. Attack/death only store a view-clock start; the
## movement flags compare consecutive read-only `position_px` samples so a
## stepping guard can show its walk clip without any sim state.
var _monster_attack_start: Dictionary = {}
var _monster_death_start: Dictionary = {}
var _monster_last_pos: Dictionary = {}
var _monster_moving: Dictionary = {}
## View-only trap animation clock + activation starts (keyed by room id, since a
## room holds at most one trap). Activate plays once, then the trap returns idle.
var _trap_art_time: float = 0.0
var _trap_activate_start: Dictionary = {}
## Revealed-trap eye/ring pulse clock. Only advances while a revealed trap exists.
var _trap_reveal_time: float = 0.0
## Forged BUILD buttons draw in their own absolute-z child so they sit above
## the BuildOverlay room labels (absolute z 4) and RaidView. Tokens stay at the
## scene's UnitView z so room labels keep priority over bodies.
var _forged_popup_node: _ForgedPopupNode = null


func _ready() -> void:
	set_process(true)
	# Forged buttons (SELL/MOVE/PLACE HERE/EQUIP) get their own high-z layer.
	_forged_popup_node = _ForgedPopupNode.new()
	_forged_popup_node.view = self
	_forged_popup_node.name = "ForgedPopups"
	_forged_popup_node.z_as_relative = false
	_forged_popup_node.z_index = 5
	add_child(_forged_popup_node)
	# Registered monster sheets are atlas art drawn down onto the token row.
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var bus = get_node_or_null("/root/EventBus")
	if bus != null:
		bus.unit_damaged.connect(_on_unit_damaged)
		bus.unit_attacked.connect(_on_unit_attacked)
		bus.unit_downed.connect(_on_unit_downed)
		bus.wave_spawned.connect(_on_wave_spawned)
		bus.trap_activated.connect(_on_trap_activated)


func _process(delta: float) -> void:
	_update_monster_motion()
	var active: bool = HitFx.decay_hits(_monster_hits, delta)
	active = HitFx.decay_hits(_egg_hits, delta) or active
	active = _decay_stamps(delta) or active
	# Egg shimmer/cracks/ready ring only animate while an incubating egg exists.
	if _egg_count() > 0:
		_egg_time += maxf(delta, 0.0)
		active = true
	# Bat chevrons/flutter only animate during a raid that has a visible roamer.
	if GameState.phase == GameState.Phase.RAID and _has_visible_bat():
		_bat_time += maxf(delta, 0.0)
		active = true
	# Registered sprites flap only while one is actually on the board.
	if _has_animated_monster():
		_monster_art_time += maxf(delta, 0.0)
		active = true
	# Trap sprite sheets animate only while an art-backed trap is on the board.
	if _has_animated_trap():
		_trap_art_time += maxf(delta, 0.0)
		active = true
	# Revealed-trap eye/ring pulses only while the party knows a trap.
	if has_revealed_trap():
		_trap_reveal_time += maxf(delta, 0.0)
		active = true
	# The forge gleam only animates while a sell button is actually live (BUILD
	# only, via _active_sell_target), so no clock runs during raids or idle build.
	if has_sell_button():
		_sell_time += maxf(delta, 0.0)
		active = true
	# The PLACE HERE popup shares the forged-button gleam, so its clock only
	# runs while the popup is actually live in BUILD.
	if place_here_room >= 0 and GameState.phase == GameState.Phase.BUILD:
		_place_time += maxf(delta, 0.0)
		active = true
	if equip_hint_monster_id > 0 and GameState.phase == GameState.Phase.BUILD:
		_equip_time += maxf(delta, 0.0)
		active = true
	if active or not _monster_hits.is_empty() or not _egg_hits.is_empty():
		_redraw_view()


func _egg_count() -> int:
	var total: int = 0
	if GameState.graph == null:
		return total
	for room_id in GameState.graph.room_ids():
		var room: RoomState = GameState.graph.get_room(room_id)
		if room != null:
			total += room.eggs.size()
	return total


## True while any bat is flying or has just landed (the sim's pause timer is
## still ticking). Used only to decide whether the view clock should advance.
func _has_visible_bat() -> bool:
	if GameState.graph == null:
		return false
	for room_id in GameState.graph.room_ids():
		var room: RoomState = GameState.graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if (
				monster != null and monster.is_alive() and monster.roams_between_rooms
				and (monster.is_roaming() or monster.roam_pause_ticks > 0)
			):
				return true
	return false


## True while a monster with a registered animated sheet is on the board. The
## registry is presentation-only, so this only decides whether the view clock
## advances; placement, targeting, and room content never consult it.
func _has_animated_monster() -> bool:
	if GameState.graph == null:
		return false
	for room_id in GameState.graph.room_ids():
		var room: RoomState = GameState.graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if (
				monster != null and MonsterArt.has_art(monster.def_id)
				and MonsterArt.texture_for(monster.def_id) != null
			):
				return true
	return false


## True while a trap with a registered animated sheet is on the board.
func _has_animated_trap() -> bool:
	if GameState.graph == null:
		return false
	for room_id in GameState.graph.room_ids():
		var room: RoomState = GameState.graph.get_room(room_id)
		if room != null and room.trap != null and _TrapArt.has_art(room.trap.def_id):
			if _TrapArt.texture_for(room.trap.def_id) != null:
				return true
	return false


## True while any room holds a trap the party has detected this raid. Drives only
## the eye/ring animation clock; detection itself lives in TrapSystem.
func has_revealed_trap() -> bool:
	return BuildOverlay.has_revealed_trap(GameState.graph)


## Pure cyan ring expansion for a revealed trap, shared with the draw pass so a
## headless check can verify the pulse without inspecting Canvas calls.
static func trap_revealed_pulse(time: float) -> float:
	return 0.5 + 0.5 * sin(time * TAU / TRAP_REVEALED_PULSE_PERIOD)


static func trap_revealed_ring_radius(time: float) -> float:
	return lerpf(TRAP_REVEALED_RING_MIN, TRAP_REVEALED_RING_MAX, trap_revealed_pulse(time))


## World anchor for a room's trap glyph; shared with VFX so the SPOTTED cue sits
## right over the detected trap.
func trap_world_position(room_id: int) -> Vector2:
	if GameState.graph == null:
		return Vector2.ZERO
	var room: RoomState = GameState.graph.get_room(room_id)
	if room == null:
		return Vector2.ZERO
	return _trap_position(GameState.graph, room)


## Pure time -> sweep phase for the forge gleam, looping over its period.
func sell_gleam_progress(time: float) -> float:
	return FxMath.loop_progress(time, SELL_GLEAM_PERIOD_SECONDS)


## The gleam fades at both ends so its wrap back to the start is invisible.
func sell_gleam_alpha(time: float) -> float:
	return FxMath.pulse_alpha(sell_gleam_progress(time)) * SELL_GLEAM_ALPHA


func _decay_stamps(delta: float) -> bool:
	if _placement_stamps.is_empty():
		return false
	for id in _placement_stamps.keys():
		var remaining: float = maxf(0.0, float(_placement_stamps[id]) - delta)
		if remaining <= 0.0:
			_placement_stamps.erase(id)
		else:
			_placement_stamps[id] = remaining
	return true


## Lands a token with a short down-squash. Called from the controller only after
## a successful placement; the build/gold path has already run by then.
func stamp_placement(monster_id: int) -> void:
	_placement_stamps[monster_id] = PLACEMENT_STAMP_SECONDS
	_redraw_view()


## Pure remaining-time -> vertical squash, flat on landing, tall overshoot, then
## settle to 1. No stamp entry (remaining <= 0) leaves the token at rest.
func placement_squash(remaining: float) -> float:
	if remaining <= 0.0:
		return 1.0
	var progress: float = 1.0 - clampf(remaining / PLACEMENT_STAMP_SECONDS, 0.0, 1.0)
	if progress < 0.45:
		return lerpf(PLACEMENT_SQUASH_FLAT, PLACEMENT_SQUASH_TALL, progress / 0.45)
	return lerpf(PLACEMENT_SQUASH_TALL, 1.0, (progress - 0.45) / 0.55)


func _on_unit_damaged(unit_id: int, _room_id: int, _damage: int, _source: String) -> void:
	if _find_egg(unit_id) != null:
		_egg_hits[unit_id] = HitFx.new_hit()
	else:
		_monster_hits[unit_id] = HitFx.new_hit()
	_redraw_view()


## A monster's landed attack starts its one-shot attack clip at the view clock.
func _on_unit_attacked(unit_id: int, _room_id: int, _def_id: String) -> void:
	_monster_attack_start[unit_id] = _monster_art_time
	_redraw_view()


## Downed monsters keep their body on the board until BUILD restores them, so
## the view marks when the death clip should start.
func _on_unit_downed(unit_id: int, _room_id: int) -> void:
	_monster_death_start[unit_id] = _monster_art_time
	_redraw_view()


## Trap activation starts a one-shot activate clip at the view clock.
func _on_trap_activated(room_id: int, trap_id: String) -> void:
	if not _TrapArt.has_clip(trap_id, "activate"):
		return
	_trap_activate_start[room_id] = _trap_art_time
	_redraw_view()


## A fresh raid reuses ids, so every clip/motion sample starts clean.
func _on_wave_spawned(_count: int) -> void:
	_monster_attack_start.clear()
	_monster_death_start.clear()
	_monster_last_pos.clear()
	_monster_moving.clear()
	_trap_activate_start.clear()
	_redraw_view()


## Samples settled monsters' sim positions once per frame so a guard that steps
## toward a hero (or a roamer in flight) selects its walk clip. Read-only: the
## sim never sees these dictionaries.
func _update_monster_motion() -> void:
	if GameState.phase != GameState.Phase.RAID or GameState.graph == null:
		return
	for room_id in GameState.graph.room_ids():
		var room: RoomState = GameState.graph.get_room(room_id)
		if room == null:
			continue
		for monster in room.monsters:
			if monster == null or not MonsterArt.has_clip(monster.def_id, "walk"):
				continue
			var last: Variant = _monster_last_pos.get(monster.instance_id, null)
			var moving: bool = (
				monster.is_alive() and last is Vector2
				and monster.position_px.distance_to(last as Vector2) > 0.25
			)
			_monster_moving[monster.instance_id] = moving
			_monster_last_pos[monster.instance_id] = monster.position_px


func _find_egg(egg_id: int) -> EggState:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return null
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for egg in room.eggs:
			if egg != null and egg.instance_id == egg_id:
				return egg
	return null


func _draw() -> void:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return
	var dead: Array[Dictionary] = []
	var alive: Array[Dictionary] = []
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		if not room.monsters.is_empty() or not room.eggs.is_empty():
			for slot_info in _room_slot_infos(graph, room):
				slot_info["y"] = (slot_info["position"] as Vector2).y
				if slot_info["kind"] == "monster":
					var monster: MonsterState = slot_info["slot"]
					slot_info["id"] = monster.instance_id
					if monster.is_alive():
						alive.append(slot_info)
					else:
						dead.append(slot_info)
				else:
					var egg: EggState = slot_info["slot"]
					slot_info["id"] = egg.instance_id
					alive.append(slot_info)
		if room.trap != null:
			_draw_trap(graph, room)
	# Y-sort so lower bodies draw over higher ones; dead first, then living.
	dead.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.get("y", 0.0)), float(b.get("y", 0.0))):
			return float(a.get("y", 0.0)) < float(b.get("y", 0.0))
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)
	alive.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.get("y", 0.0)), float(b.get("y", 0.0))):
			return float(a.get("y", 0.0)) < float(b.get("y", 0.0))
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)
	for item in dead:
		var monster: MonsterState = item["slot"]
		_draw_monster(item["position"], monster, _monster_hits.get(monster.instance_id, {}), false)
	for item in alive:
		if item["kind"] == "monster":
			var monster: MonsterState = item["slot"]
			_draw_monster(item["position"], monster, _monster_hits.get(monster.instance_id, {}), false)
		else:
			var egg: EggState = item["slot"]
			_draw_egg(item["position"], egg, _egg_hits.get(egg.instance_id, {}), false)
	# HP bars in a second pass so a lower body never hides an upper body's bar.
	for item in alive:
		if item["kind"] == "monster":
			var monster: MonsterState = item["slot"]
			_draw_monster_hp_bar(item["position"], monster, _monster_hits.get(monster.instance_id, {}))
		else:
			var egg: EggState = item["slot"]
			_draw_egg_hp_bar(item["position"], egg, _egg_hits.get(egg.instance_id, {}))
	if _forged_popup_node != null:
		_forged_popup_node.queue_redraw()


## The forged BUILD popup pass draws on its own absolute-z child canvas so
## PLACE HERE / SELL / MOVE / EQUIP stay above the room name/open labels.
func _draw_forged_popups(canvas: CanvasItem) -> void:
	_draw_sell_affordance(canvas)
	_draw_place_here_affordance(canvas)
	_draw_equip_hint_affordance(canvas)


func _redraw_view() -> void:
	queue_redraw()
	if _forged_popup_node != null:
		_forged_popup_node.queue_redraw()


## Centre-to-centre spacing for settled monsters and eggs. One helper keeps the
## draw pass and the spacing checks from drifting apart.
static func defender_center_spacing() -> float:
	return CombatLayout.defender_center_spacing()


## One shared layout pass for drawing and hit-testing. A bat in flight uses its
## interpolated point; settled monsters and eggs use the shared token row. During
## a raid a settled guard is drawn at its live sim point, so a melee step toward
## a hero is visible and every VFX anchor stays on the body.
func _room_slot_infos(graph: DungeonGraph, room: RoomState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for monster in room.monsters:
		if monster == null:
			continue
		if monster.is_roaming():
			var flight_position: Vector2 = monster.position_px
			if flight_position == Vector2.ZERO:
				flight_position = graph.room_center_px(room.id)
			result.append({
				"kind": "monster",
				"slot": monster,
				"position": flight_position + Vector2(0.0, ROAM_OFFSET_Y),
			})
	var slots: Array[Dictionary] = CombatLayout.settled_slots(room)
	var count: int = slots.size()
	var use_sim_position: bool = GameState.phase == GameState.Phase.RAID
	for index in count:
		var entry: Dictionary = slots[index]
		var position: Vector2 = CombatLayout.slot_position(graph, room.id, index, count)
		var slot: Variant = entry["slot"]
		if (
			use_sim_position and slot is MonsterState
			and not (slot as MonsterState).roams_between_rooms
			and (slot as MonsterState).position_px != Vector2.ZERO
		):
			position = (slot as MonsterState).position_px
		result.append({
			"kind": str(entry["kind"]),
			"slot": slot,
			"position": position,
		})
	return result


## World-space anchor for a living defender, used by RaidView's target reticle.
## Shares the exact slot layout the tokens draw, so brackets sit on the body.
func defender_position(unit_id: int, kind: String) -> Vector2:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return Vector2.ZERO
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for info in _room_slot_infos(graph, room):
			var slot: Variant = info["slot"]
			var id: int = -1
			if slot is MonsterState:
				id = (slot as MonsterState).instance_id
			elif slot is EggState:
				id = (slot as EggState).instance_id
			if id == unit_id and str(info["kind"]) == kind:
				return Vector2(info["position"])
	return Vector2.ZERO


## One mapping from the sim's target kind to UnitView's slot kind. The sim owns
## the decision; every view/anchor consumer reads this instead of repeating it.
static func target_kind_string(kind: HeroState.TargetKind) -> String:
	return "monster" if kind == HeroState.TargetKind.MONSTER else "egg"


func _target_fallback(fallback_room: int) -> Vector2:
	if fallback_room >= 0 and GameState.graph != null:
		return GameState.graph.room_center_px(fallback_room)
	return Vector2.ZERO


## Defender anchor with the shared room-centre fallback used by every VFX caller.
func defender_world_position(
	unit_id: int, kind: String, fallback_room: int = -1
) -> Vector2:
	var point: Vector2 = defender_position(unit_id, kind)
	if point != Vector2.ZERO:
		return point
	return _target_fallback(fallback_room)


## Full hero-target anchor: no target (or a missing body) falls back to the room.
func hero_target_position(hero: HeroState, fallback_room: int = -1) -> Vector2:
	if hero == null or hero.target_kind == HeroState.TargetKind.NONE:
		return _target_fallback(fallback_room)
	if hero.target_unit_id <= 0:
		return _target_fallback(fallback_room)
	return defender_world_position(
		hero.target_unit_id, target_kind_string(hero.target_kind), fallback_room
	)


# --- BUILD sell affordance --------------------------------------------------


func clear_sell_target() -> void:
	hovered_monster_id = -1
	pinned_monster_id = -1
	moving_monster_id = -1
	hovered_trap_room = -1
	pinned_trap_room = -1
	hovered_corridor = DungeonGraph.INVALID_EDGE
	pinned_corridor = DungeonGraph.INVALID_EDGE
	_redraw_view()


func set_moving_monster_id(monster_id: int) -> void:
	if monster_id == moving_monster_id:
		return
	moving_monster_id = monster_id
	_redraw_view()


## True while this monster is drawn disabled for the armed BUILD move.
func is_monster_disabled_for_move(monster_id: int) -> bool:
	return (
		GameState.phase == GameState.Phase.BUILD
		and monster_id > 0
		and monster_id == moving_monster_id
	)


func set_hovered_monster(monster_id: int) -> void:
	if monster_id == hovered_monster_id:
		return
	hovered_monster_id = monster_id
	_redraw_view()


func set_pinned_monster(monster_id: int) -> void:
	if monster_id == pinned_monster_id:
		return
	pinned_monster_id = monster_id
	_redraw_view()


## Mirrors the controller's selected Buy Monster/Buy Egg + hovered room. A new
## room (or a switch between monster and egg) restarts the gleam so the popup
## reads as a fresh affordance.
func set_place_here(room_id: int, valid: bool, is_egg: bool = false) -> void:
	if room_id != place_here_room or is_egg != place_here_is_egg:
		_place_time = 0.0
	place_here_room = room_id
	place_here_valid = valid
	place_here_is_egg = is_egg
	_redraw_view()


## Mirrors the controller's armed item card. While armed, only the EQUIP hint
## draws on a hovered monster; SELL/MOVE stay hidden and inert until cleared.
func set_item_armed(armed: bool) -> void:
	if armed == item_armed:
		return
	item_armed = armed
	_redraw_view()


## Mirrors the controller's armed item card + hovered placed monster. A new
## target restarts the gleam; validity comes from BuildSystem.can_buy_item().
func set_equip_hint(monster_id: int, valid: bool) -> void:
	if monster_id != equip_hint_monster_id:
		equip_hint_monster_id = monster_id
		_equip_time = 0.0
	equip_hint_valid = valid
	_redraw_view()


## Marks one placed monster as picked. Only presentation: the controller owns
## what a second click does.
func set_selected_monster_id(monster_id: int) -> void:
	if monster_id == selected_monster_id:
		return
	selected_monster_id = monster_id
	_redraw_view()


func set_hovered_trap(room_id: int) -> void:
	if room_id == hovered_trap_room:
		return
	hovered_trap_room = room_id
	_redraw_view()


func set_pinned_trap(room_id: int) -> void:
	if room_id == pinned_trap_room:
		return
	pinned_trap_room = room_id
	_redraw_view()


func set_hovered_corridor(edge: Vector2i) -> void:
	if edge == hovered_corridor:
		return
	hovered_corridor = edge
	_redraw_view()


func set_pinned_corridor(edge: Vector2i) -> void:
	if edge == pinned_corridor:
		return
	pinned_corridor = edge
	_redraw_view()


## A clicked monster's pin holds its forged popups until one is clicked or a
## new selection clears it; hovering another body never steals the popups.
## An armed item card suppresses SELL/MOVE entirely so only EQUIP draws.
func _active_sell_target() -> Dictionary:
	if GameState.phase != GameState.Phase.BUILD or item_armed:
		return {}
	# An armed move keeps its disabled monster's CANCEL button live regardless
	# of what the pointer drifts over until the move resolves or cancels.
	if moving_monster_id > 0 and not _find_monster_info(moving_monster_id).is_empty():
		return {"kind": "monster", "id": moving_monster_id}
	if pinned_monster_id > 0 and not _find_monster_info(pinned_monster_id).is_empty():
		return {"kind": "monster", "id": pinned_monster_id}
	if selected_monster_id > 0 and not _find_monster_info(selected_monster_id).is_empty():
		return {"kind": "monster", "id": selected_monster_id}
	if hovered_monster_id > 0 and not _find_monster_info(hovered_monster_id).is_empty():
		return {"kind": "monster", "id": hovered_monster_id}
	if hovered_trap_room >= 0 and not _find_trap_info(hovered_trap_room).is_empty():
		return {"kind": "trap", "id": hovered_trap_room}
	if (
		hovered_corridor != DungeonGraph.INVALID_EDGE
		and not _find_corridor_info(hovered_corridor).is_empty()
	):
		return {"kind": "corridor", "edge": hovered_corridor}
	if pinned_trap_room >= 0 and not _find_trap_info(pinned_trap_room).is_empty():
		return {"kind": "trap", "id": pinned_trap_room}
	if (
		pinned_corridor != DungeonGraph.INVALID_EDGE
		and not _find_corridor_info(pinned_corridor).is_empty()
	):
		return {"kind": "corridor", "edge": pinned_corridor}
	return {}


func active_sell_monster_id() -> int:
	var target: Dictionary = _active_sell_target()
	if str(target.get("kind", "")) != "monster":
		return -1
	return int(target.get("id", -1))


func active_sell_trap_room() -> int:
	var target: Dictionary = _active_sell_target()
	if str(target.get("kind", "")) != "trap":
		return -1
	return int(target.get("id", -1))


func active_sell_corridor_edge() -> Vector2i:
	var target: Dictionary = _active_sell_target()
	if str(target.get("kind", "")) != "corridor":
		return DungeonGraph.INVALID_EDGE
	return target.get("edge", DungeonGraph.INVALID_EDGE)


func has_sell_button() -> bool:
	return not _active_sell_target().is_empty()


func monster_position(monster_id: int) -> Vector2:
	var info: Dictionary = _find_monster_info(monster_id)
	return Vector2.ZERO if info.is_empty() else info["position"]


## Combined refund shown by an equipped monster's SELL button: half its roster
## price plus half its item's base price. BuildSystem owns the authoritative sum.
func sell_refund(monster_id: int) -> int:
	if GameState.build != null:
		return GameState.build.monster_sell_refund(monster_id)
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return 0
	return (info["slot"] as MonsterState).sell_refund() + item_sell_refund(monster_id)


func item_sell_refund(monster_id: int) -> int:
	if GameState.build == null:
		return 0
	return GameState.build.item_refund(monster_id)


## Read-only token hit test. It resolves live RAID bodies too, so the bottom-left
## console can report a guard's current stats while the fight is running; the
## BUILD-only sell/hover affordances gate themselves separately.
func monster_at_position(position: Vector2) -> MonsterState:
	if GameState.graph == null:
		return null
	if (
		GameState.phase != GameState.Phase.BUILD
		and GameState.phase != GameState.Phase.RAID
	):
		return null
	var graph: DungeonGraph = GameState.graph
	var best: MonsterState = null
	var best_distance: float = TOKEN_RADIUS + 4.0
	for info in _all_monster_infos(graph):
		var distance: float = info["position"].distance_to(position)
		if distance <= best_distance:
			best = info["slot"]
			best_distance = distance
	return best


## Presentation lookup for a hovered/pinned id, including when the pointer has
## moved onto the forged SELL button above the token.
func monster_by_id(monster_id: int) -> MonsterState:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return null
	return info["slot"] as MonsterState


## The built corridor whose wall gap contains [param position], or
## [constant DungeonGraph.INVALID_EDGE]. Bare gaps are purchase targets, not
## sale targets, so they are ignored here.
func corridor_at_position(position: Vector2) -> Vector2i:
	if GameState.phase != GameState.Phase.BUILD or GameState.graph == null:
		return DungeonGraph.INVALID_EDGE
	var graph: DungeonGraph = GameState.graph
	var tile := Vector2i(
		floori(position.x / DungeonGraph.TILE_SIZE),
		floori(position.y / DungeonGraph.TILE_SIZE)
	)
	var edge: Vector2i = graph.edge_at_tile(tile)
	if edge == DungeonGraph.INVALID_EDGE:
		return DungeonGraph.INVALID_EDGE
	if not graph.has_corridor(edge.x, edge.y):
		return DungeonGraph.INVALID_EDGE
	return edge


## True when the forged SELL button on [param edge] sells the locked door's
## lock + key pair (100% refund) instead of removing the corridor link.
func corridor_sell_sells_lock(edge: Vector2i) -> bool:
	return (
		GameState.graph != null
		and not _find_corridor_info(edge).is_empty()
		and GameState.graph.is_lock_edge(edge.x, edge.y)
	)


func corridor_sell_refund(edge: Vector2i) -> int:
	if _find_corridor_info(edge).is_empty() or GameState.build == null:
		return 0
	if corridor_sell_sells_lock(edge):
		return GameState.build.lock_sell_refund()
	return GameState.build.corridor_sell_refund()


## The player-facing reason the corridor or its lock cannot be sold, or "".
func corridor_sell_error(edge: Vector2i) -> String:
	if _find_corridor_info(edge).is_empty():
		return "There is no corridor to sell."
	if corridor_sell_sells_lock(edge):
		if GameState.build == null:
			return "The lock is not ready to sell."
		return GameState.build.can_sell_lock()
	return RoomValidator.corridor_sale_error(GameState.graph, edge.x, edge.y)


func corridor_sell_enabled(edge: Vector2i) -> bool:
	return (
		not _find_corridor_info(edge).is_empty()
		and corridor_sell_error(edge).is_empty()
	)


func corridor_sell_label(edge: Vector2i) -> String:
	if corridor_sell_sells_lock(edge):
		return "SELL LOCK %dg" % corridor_sell_refund(edge)
	return _sell_text(corridor_sell_refund(edge))


func corridor_sell_button_rect(edge: Vector2i) -> Rect2:
	var info: Dictionary = _find_corridor_info(edge)
	if info.is_empty():
		return Rect2()
	return _sell_button_rect(
		corridor_sell_label(edge), info["position"], 0.0
	)


## Equipped monsters stack UNEQUIP above SELL + MOVE so all three forged
## buttons stay compact above the token instead of spanning neighbouring rooms.
## Unequipped monsters keep the original single SELL + MOVE row.
func _monster_forged_buttons(monster: MonsterState, anchor: Vector2) -> Dictionary:
	var row_y: float = (
		anchor.y - TOKEN_RADIUS - SELL_BUTTON_GAP - SELL_BUTTON_HEIGHT * 0.5
	)
	var sell_size: Vector2 = _forged_button_size(_monster_sell_label(monster))
	var move_size: Vector2 = _forged_button_size(_monster_move_label(monster.instance_id))
	var sell_center_x: float = anchor.x
	var equipped: bool = not monster.item_id.is_empty()
	if equipped:
		sell_center_x = anchor.x - (
			sell_size.x + FORGED_BUTTON_GAP + move_size.x
		) * 0.5
	var sell_rect: Rect2 = Rect2(
		Vector2(sell_center_x - sell_size.x * 0.5, row_y - sell_size.y * 0.5),
		sell_size
	)
	var move_rect: Rect2 = Rect2(
		Vector2(sell_rect.end.x + FORGED_BUTTON_GAP, row_y - move_size.y * 0.5),
		move_size
	)
	var unequip_rect: Rect2 = Rect2()
	if equipped:
		var label: String = _unequip_button_label(monster.instance_id)
		var size: Vector2 = _forged_button_size(label)
		var center: Vector2 = Vector2(anchor.x, row_y - FORGED_ROW_STEP)
		unequip_rect = Rect2(center - size * 0.5, size)
	return {
		"sell": sell_rect,
		"move": move_rect,
		"unequip": unequip_rect,
	}


func sell_button_rect(monster_id: int) -> Rect2:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return Rect2()
	return _monster_forged_buttons(info["slot"], info["position"])["sell"]


func unequip_button_rect(monster_id: int) -> Rect2:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return Rect2()
	return _monster_forged_buttons(info["slot"], info["position"])["unequip"]


func move_button_rect(monster_id: int) -> Rect2:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return Rect2()
	return _monster_forged_buttons(info["slot"], info["position"])["move"]


func _monster_move_label(monster_id: int) -> String:
	return CANCEL_MOVE_LABEL if monster_id == moving_monster_id else MOVE_LABEL


## True when the monster's MOVE button is live. The CANCEL state is always
## clickable; otherwise BuildSystem says whether any legal destination exists.
func monster_move_enabled(monster_id: int) -> bool:
	if monster_id <= 0:
		return false
	if monster_id == moving_monster_id:
		return true
	if GameState.build == null:
		return false
	return GameState.build.can_move_monster_to_anywhere(monster_id)


## Returns the monster id when the pointer is on that monster's live MOVE/CANCEL
## forged button, else -1. Mirrors the SELL target lookup and pinned fallback.
func move_button_target_at_position(position: Vector2) -> int:
	if GameState.phase != GameState.Phase.BUILD or item_armed:
		return -1
	if moving_monster_id > 0:
		var moving_rect: Rect2 = move_button_rect(moving_monster_id)
		return (
			moving_monster_id
			if not moving_rect.size.is_zero_approx() and moving_rect.has_point(position)
			else -1
		)
	var target: Dictionary = _active_sell_target()
	if str(target.get("kind", "")) == "monster":
		var active_id: int = int(target.get("id", -1))
		var active_rect: Rect2 = move_button_rect(active_id)
		if (
			monster_move_enabled(active_id)
			and not active_rect.size.is_zero_approx()
			and active_rect.has_point(position)
		):
			return active_id
	# Fallback: a pinned/selected monster's MOVE button stays clickable even
	# when a hovered corridor/trap steals active-target priority.
	var monster_ids: Array[int] = []
	if pinned_monster_id > 0:
		monster_ids.append(pinned_monster_id)
	if selected_monster_id > 0 and selected_monster_id != pinned_monster_id:
		monster_ids.append(selected_monster_id)
	for monster_id in monster_ids:
		if _find_monster_info(monster_id).is_empty():
			continue
		var button: Rect2 = move_button_rect(monster_id)
		if (
			monster_move_enabled(monster_id)
			and not button.size.is_zero_approx()
			and button.has_point(position)
		):
			return monster_id
	return -1


## Returns the live forged button's action ("unequip" or "sell") for a monster,
## or "" when the pointer is on neither button.
func _monster_button_action_at_position(monster_id: int, position: Vector2) -> String:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return ""
	if not (info["slot"] as MonsterState).item_id.is_empty():
		var unequip_rect: Rect2 = unequip_button_rect(monster_id)
		if (
			not unequip_rect.size.is_zero_approx()
			and unequip_rect.has_point(position)
		):
			return "unequip"
	var sell_rect: Rect2 = sell_button_rect(monster_id)
	if not sell_rect.size.is_zero_approx() and sell_rect.has_point(position):
		return "sell"
	return ""


## Returns {"kind": "monster"/"trap"/"corridor", ...} when the pointer is on the
## live forged button, else {}. Monster targets carry "action": "sell" or
## "unequip". A corridor whose sale would break the Hoard path still draws a grey
## button but never returns a target; a locked corridor's button is live and
## sells the lock (100% refund) while keeping the link.
func sell_button_target_at_position(position: Vector2) -> Dictionary:
	# While a monster is armed to move its SELL/UNEQUIP buttons are greyed out;
	# only the CANCEL side of the pair stays active.
	if moving_monster_id > 0 and not _find_monster_info(moving_monster_id).is_empty():
		return {}
	var target: Dictionary = _active_sell_target()
	if not target.is_empty():
		var kind: String = str(target["kind"])
		if kind == "monster":
			var action: String = _monster_button_action_at_position(
				int(target["id"]), position
			)
			if not action.is_empty():
				target["action"] = action
				return target
		else:
			var button: Rect2 = Rect2()
			if kind == "trap":
				button = trap_sell_button_rect(int(target["id"]))
			else:
				var edge: Vector2i = target["edge"]
				if corridor_sell_enabled(edge):
					button = corridor_sell_button_rect(edge)
			if not button.size.is_zero_approx() and button.has_point(position):
				return target
	# Fallback: pinned/selected monster button must stay clickable even when a
	# hovered corridor/trap steals active-target priority.
	var pinned: Dictionary = _pinned_sell_target_at_position(position)
	return pinned


func sell_button_at_position(position: Vector2) -> int:
	var target: Dictionary = sell_button_target_at_position(position)
	if str(target.get("kind", "")) != "monster":
		return -1
	return int(target.get("id", -1))


## Hit-test pinned/selected affordances even when they are not the active hover
## target (e.g. a nearby corridor hover steals priority). Keeps unequip/sell
## buttons clickable.
func _pinned_sell_target_at_position(position: Vector2) -> Dictionary:
	if GameState.phase != GameState.Phase.BUILD or item_armed:
		return {}
	var monster_ids: Array[int] = []
	if pinned_monster_id > 0:
		monster_ids.append(pinned_monster_id)
	if selected_monster_id > 0 and selected_monster_id != pinned_monster_id:
		monster_ids.append(selected_monster_id)
	for monster_id in monster_ids:
		var action: String = _monster_button_action_at_position(monster_id, position)
		if not action.is_empty():
			return {"kind": "monster", "id": monster_id, "action": action}
	if pinned_trap_room >= 0 and not _find_trap_info(pinned_trap_room).is_empty():
		var trap_button: Rect2 = trap_sell_button_rect(pinned_trap_room)
		if trap_button.has_point(position):
			return {"kind": "trap", "id": pinned_trap_room}
	if (
		pinned_corridor != DungeonGraph.INVALID_EDGE
		and not _find_corridor_info(pinned_corridor).is_empty()
		and corridor_sell_enabled(pinned_corridor)
	):
		var corridor_button: Rect2 = corridor_sell_button_rect(pinned_corridor)
		if corridor_button.has_point(position):
			return {"kind": "corridor", "edge": pinned_corridor}
	return {}


func _sell_button_rect(label: String, anchor: Vector2, radius: float) -> Rect2:
	return _forged_button_rect(
		label,
		anchor + Vector2(0.0, -radius - SELL_BUTTON_GAP - SELL_BUTTON_HEIGHT * 0.5)
	)


## Shared geometry so every forged hint has the same height, padding, and font
## measurement; callers only decide where its centre sits.
func _forged_button_size(label: String) -> Vector2:
	var text_size: Vector2 = SELL_FONT.get_string_size(
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, SELL_FONT_SIZE
	)
	var width: float = maxf(SELL_BUTTON_MIN_WIDTH, text_size.x + SELL_BUTTON_PAD_X)
	return Vector2(width, SELL_BUTTON_HEIGHT)


func _forged_button_rect(label: String, center: Vector2) -> Rect2:
	var size: Vector2 = _forged_button_size(label)
	return Rect2(center - size * 0.5, size)


func trap_at_position(position: Vector2) -> TrapState:
	if GameState.phase != GameState.Phase.BUILD or GameState.graph == null:
		return null
	var graph: DungeonGraph = GameState.graph
	var best: TrapState = null
	var best_distance: float = TRAP_RADIUS + 4.0
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null or room.trap == null:
			continue
		var distance: float = _trap_position(graph, room).distance_to(position)
		if distance <= best_distance:
			best = room.trap
			best_distance = distance
	return best


func trap_position(room_id: int) -> Vector2:
	var info: Dictionary = _find_trap_info(room_id)
	return Vector2.ZERO if info.is_empty() else info["position"]


func trap_sell_refund(room_id: int) -> int:
	var info: Dictionary = _find_trap_info(room_id)
	return 0 if info.is_empty() else (info["slot"] as TrapState).sell_refund()


func trap_sell_button_rect(room_id: int) -> Rect2:
	var info: Dictionary = _find_trap_info(room_id)
	if info.is_empty():
		return Rect2()
	var trap: TrapState = info["slot"]
	return _sell_button_rect(_sell_text(trap.sell_refund()), info["position"], TRAP_RADIUS)


func _all_monster_infos(graph: DungeonGraph) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for info in _room_slot_infos(graph, room):
			if info["kind"] == "monster":
				result.append(info)
	return result


func _find_monster_info(monster_id: int) -> Dictionary:
	if GameState.graph == null or monster_id <= 0:
		return {}
	for info in _all_monster_infos(GameState.graph):
		var monster: MonsterState = info["slot"]
		if monster.instance_id == monster_id:
			return info
	return {}


func _find_trap_info(room_id: int) -> Dictionary:
	if GameState.graph == null or room_id < 0:
		return {}
	var room: RoomState = GameState.graph.get_room(room_id)
	if room == null or room.trap == null:
		return {}
	return {
		"kind": "trap",
		"slot": room.trap,
		"position": _trap_position(GameState.graph, room),
	}


func _find_corridor_info(edge: Vector2i) -> Dictionary:
	if GameState.graph == null or edge == DungeonGraph.INVALID_EDGE:
		return {}
	if not GameState.graph.has_corridor(edge.x, edge.y):
		return {}
	var gap: Rect2 = GameState.graph.edge_rect_px(edge.x, edge.y)
	if gap.size == Vector2.ZERO:
		return {}
	return {
		"kind": "corridor",
		"edge": edge,
		"position": gap.get_center(),
	}


func _trap_position(graph: DungeonGraph, room: RoomState) -> Vector2:
	return graph.room_center_px(room.id) + Vector2(0.0, TOKEN_OFFSET_Y)


func _sell_text(refund: int) -> String:
	return "SELL %dg" % refund


func _monster_sell_label(monster: MonsterState) -> String:
	if monster == null:
		return "SELL"
	return _sell_text(sell_refund(monster.instance_id))


func _unequip_button_label(monster_id: int) -> String:
	return "UNEQUIP +%dg" % item_sell_refund(monster_id)


func _draw_sell_affordance(canvas: CanvasItem) -> void:
	var target: Dictionary = _active_sell_target()
	if target.is_empty():
		return
	var kind: String = str(target["kind"])
	if kind == "monster":
		var info: Dictionary = _find_monster_info(int(target["id"]))
		if info.is_empty():
			return
		var monster_id: int = int(target["id"])
		var position: Vector2 = info["position"]
		var moving: bool = monster_id == moving_monster_id
		canvas.draw_arc(
			position, TOKEN_RADIUS + 3.0, 0.0, TAU, 18,
			SELL_DISABLED_GLOW if moving else SELL_RING, 1.5, true
		)
		var monster: MonsterState = info["slot"]
		var rects: Dictionary = _monster_forged_buttons(monster, position)
		if not monster.item_id.is_empty():
			_draw_sell_button(
				canvas, rects["unequip"], _unequip_button_label(monster_id), not moving
			)
		_draw_sell_button(
			canvas, rects["sell"], _monster_sell_label(monster), not moving
		)
		_draw_sell_button(
			canvas, rects["move"], _monster_move_label(monster_id),
			monster_move_enabled(monster_id)
		)
		return
	if kind == "corridor":
		var edge: Vector2i = target["edge"]
		var corridor_info: Dictionary = _find_corridor_info(edge)
		if corridor_info.is_empty():
			return
		var gap: Rect2 = GameState.graph.edge_rect_px(edge.x, edge.y)
		canvas.draw_rect(gap, SELL_RING, false, 1.5)
		var enabled: bool = corridor_sell_enabled(edge)
		_draw_sell_button(
			canvas, corridor_sell_button_rect(edge), corridor_sell_label(edge), enabled
		)
		return
	var trap_info: Dictionary = _find_trap_info(int(target["id"]))
	if trap_info.is_empty():
		return
	var trap_position_px: Vector2 = trap_info["position"]
	canvas.draw_arc(trap_position_px, TRAP_RADIUS + 3.0, 0.0, TAU, 18, SELL_RING, 1.5, true)
	var trap: TrapState = trap_info["slot"]
	_draw_sell_button(
		canvas, trap_sell_button_rect(int(target["id"])), _sell_text(trap.sell_refund())
	)


func _draw_sell_button(
	canvas: CanvasItem,
	button: Rect2,
	label: String,
	enabled: bool = true,
	gleam_time: float = -1.0
) -> void:
	if button.size == Vector2.ZERO:
		return
	var glow: Color = SELL_GLOW if enabled else SELL_DISABLED_GLOW
	var face: Color = SELL_FACE if enabled else SELL_DISABLED_FACE
	var edge_color: Color = SELL_EDGE if enabled else SELL_DISABLED_EDGE
	canvas.draw_rect(button.grow(2.0), Color(glow.r, glow.g, glow.b, 0.22), false, 1.0)
	canvas.draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), button.size),
		Color(0.0, 0.0, 0.0, 0.6),
		true
	)
	canvas.draw_rect(button, SELL_FACE_DARK, true)
	canvas.draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), Vector2(button.size.x - 4.0, button.size.y * 0.5 - 2.0)),
		face,
		true
	)
	canvas.draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), button.size - Vector2(4.0, 4.0)),
		Color(glow.r, glow.g, glow.b, 0.18),
		true
	)
	canvas.draw_rect(button, edge_color, false, 1.0)
	var top_left: Vector2 = button.position + Vector2(1.0, 1.0)
	var top_right: Vector2 = Vector2(button.end.x - 1.0, button.position.y + 1.0)
	var bottom_left: Vector2 = Vector2(button.position.x + 1.0, button.end.y - 1.0)
	var bottom_right: Vector2 = button.end - Vector2(1.0, 1.0)
	canvas.draw_line(top_left, top_right, glow, 1.0)
	canvas.draw_line(top_left, bottom_left, glow, 1.0)
	canvas.draw_line(bottom_left, bottom_right, edge_color, 1.0)
	canvas.draw_line(top_right, bottom_right, edge_color, 1.0)
	# Forge gleam: a thin bright slash sweeps the face while the button is live.
	# Drawing only reads the caller's gleam clock; the sale/buy path is untouched.
	if enabled:
		var sweep_time: float = _sell_time if gleam_time < 0.0 else gleam_time
		var alpha: float = sell_gleam_alpha(sweep_time)
		if alpha > 0.01:
			var progress: float = sell_gleam_progress(sweep_time)
			var gleam_x: float = (
				button.position.x - SELL_GLEAM_WIDTH
				+ progress * (button.size.x + SELL_GLEAM_WIDTH * 2.0)
			)
			var slant: float = button.size.y * 0.45
			canvas.draw_line(
				Vector2(gleam_x, button.end.y - 2.0),
				Vector2(gleam_x + slant, button.position.y + 2.0),
				Color(SELL_GLOW.r, SELL_GLOW.g, SELL_GLOW.b, alpha),
				2.0, true
			)
	var label_size: Vector2 = SELL_FONT.get_string_size(
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, SELL_FONT_SIZE
	)
	var baseline: float = button.get_center().y + (
		SELL_FONT.get_ascent(SELL_FONT_SIZE) - SELL_FONT.get_descent(SELL_FONT_SIZE)
	) * 0.5
	var text_position := Vector2(button.get_center().x - label_size.x * 0.5, baseline)
	canvas.draw_string_outline(
		SELL_FONT, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		SELL_FONT_SIZE, 3, Color(0.02, 0.01, 0.0, 0.95)
	)
	canvas.draw_string(
		SELL_FONT, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		SELL_FONT_SIZE, glow
	)


## BUILD-only PLACE HERE popup for Buy Monster and Buy Egg, drawn with the exact
## forged-button language of SELL. It is presentation-only: the controller still
## owns the room click that performs the real BuildSystem purchase. An illegal
## room draws the grey style.
func place_here_button_rect(room_id: int) -> Rect2:
	if room_id < 0 or GameState.graph == null:
		return Rect2()
	var room: RoomState = GameState.graph.get_room(room_id)
	if room == null:
		return Rect2()
	var radius: float = PLACE_EGG_RADIUS if place_here_is_egg else PLACE_GHOST_RADIUS
	return _sell_button_rect("PLACE HERE", _place_ghost_anchor(room), radius)


func _place_ghost_anchor(room: RoomState) -> Vector2:
	var center: Vector2 = GameState.graph.room_center_px(room.id)
	if place_here_is_egg:
		# Buy Egg draws its shell at the room centre, not the monster token row.
		return center
	var anchor: Vector2 = center + PLACE_GHOST_OFFSET
	if not room.monsters.is_empty() or not room.eggs.is_empty():
		anchor.x += PLACE_GHOST_OCCUPIED_OFFSET_X
	return anchor


func _draw_place_here_affordance(canvas: CanvasItem) -> void:
	if (
		GameState.phase != GameState.Phase.BUILD
		or place_here_room < 0
		or GameState.graph == null
	):
		return
	# A live hovered SELL target owns this spot; its button wins so the two
	# forged buttons never overlap. A pin elsewhere does not hide the popup.
	if (
		hovered_monster_id > 0
		or hovered_trap_room >= 0
		or hovered_corridor != DungeonGraph.INVALID_EDGE
	):
		return
	var room: RoomState = GameState.graph.get_room(place_here_room)
	if room == null:
		return
	var button: Rect2 = place_here_button_rect(place_here_room)
	if button.size == Vector2.ZERO:
		return
	var ghost: Vector2 = _place_ghost_anchor(room)
	var radius: float = PLACE_EGG_RADIUS if place_here_is_egg else PLACE_GHOST_RADIUS
	canvas.draw_arc(ghost, radius + 3.0, 0.0, TAU, 18, SELL_RING, 1.5, true)
	_draw_sell_button(canvas, button, "PLACE HERE", place_here_valid, _place_time)


## BUILD-only EQUIP hint for an armed item card. It uses the same forged-button
## drawing as SELL but sits beside the token, so both affordances stay readable.
func equip_button_rect(monster_id: int) -> Rect2:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return Rect2()
	var center: Vector2 = info["position"] + Vector2(EQUIP_OFFSET_X, 0.0)
	return _forged_button_rect("EQUIP", center)


## Returns the monster id only when the live EQUIP button is clicked. A greyed
## hint (already holds an item, no gold, disconnected room) is inert.
func equip_button_target_at_position(position: Vector2) -> int:
	if (
		GameState.phase != GameState.Phase.BUILD
		or equip_hint_monster_id <= 0
		or not equip_hint_valid
		or not item_armed
	):
		return -1
	var button: Rect2 = equip_button_rect(equip_hint_monster_id)
	return equip_hint_monster_id if button.has_point(position) else -1


## Hover-retention helper: the EQUIP hint itself is part of the hovered monster,
## so moving the pointer onto the forged button must not drop the hint (and with
## it the room's hover status). Valid or greyed, the button keeps that target.
func equip_button_monster_at_position(position: Vector2) -> int:
	if (
		GameState.phase != GameState.Phase.BUILD
		or not item_armed
		or equip_hint_monster_id <= 0
	):
		return -1
	var button: Rect2 = equip_button_rect(equip_hint_monster_id)
	return equip_hint_monster_id if button.has_point(position) else -1


func _draw_equip_hint_affordance(canvas: CanvasItem) -> void:
	if (
		GameState.phase != GameState.Phase.BUILD
		or equip_hint_monster_id <= 0
	):
		return
	var info: Dictionary = _find_monster_info(equip_hint_monster_id)
	if info.is_empty():
		return
	var button: Rect2 = equip_button_rect(equip_hint_monster_id)
	if button.size == Vector2.ZERO:
		return
	# The SELL ring above the token already marks it when a sale is live.
	if _active_sell_target().is_empty():
		canvas.draw_arc(
			info["position"], TOKEN_RADIUS + 3.0, 0.0, TAU, 18, SELL_RING, 1.5, true
		)
	_draw_sell_button(canvas, button, "EQUIP", equip_hint_valid, _equip_time)


## One fragile egg: a cream oval speckled in the hatch monster's colour, with
## one dark pip per completed raid still required. Heroes can damage it during a
## raid, so it also shows an HP bar; a gold ring means it hatches at the next
## RESULTS -> BUILD transition if it survives.
func _draw_egg(position: Vector2, egg: EggState, hit: Dictionary = {}, draw_hp_bar: bool = true) -> void:
	var scale: float = HitFx.scale(hit)
	var flash: float = HitFx.flash_alpha(hit)
	var rx: float = EGG_RADIUS_X * scale
	var ry: float = EGG_RADIUS_Y * scale
	var outline := _ellipse_points(position, rx + 1.4, ry + 1.4, 18)
	draw_colored_polygon(outline, OUTLINE)
	var shell := _ellipse_points(position, rx, ry, 18)
	draw_colored_polygon(shell, EGG_SHELL.lerp(Color.WHITE, flash))
	var speck_color: Color = _monster_color(egg.monster_id()).lerp(Color.WHITE, flash)
	speck_color.a = 0.9
	draw_circle(position + Vector2(-1.3, -2.2) * scale, 1.2 * scale, speck_color)
	draw_circle(position + Vector2(1.6, 0.4) * scale, 1.0 * scale, speck_color)
	draw_circle(position + Vector2(-0.6, 2.4) * scale, 0.9 * scale, speck_color)
	# Incubation tell: a glint sweeps the shell and cracks deepen each raid.
	# All of it comes from EggFx time math; hero damage and hatch rules never read it.
	var shimmer: float = EggFx.shimmer_alpha(_egg_time)
	if shimmer > 0.0:
		var sweep_x: float = EggFx.shimmer_center_x(_egg_time)
		var glint := Color(1.0, 1.0, 1.0, shimmer)
		draw_line(
			position + Vector2(sweep_x - 1.6, -ry * 0.66),
			position + Vector2(sweep_x + 1.2, ry * 0.46),
			glint, 1.6, true
		)
	var total: int = 0 if egg.def == null else egg.def.incubation_raids
	var cracks: int = EggFx.crack_count(egg.raids_left, total)
	if cracks > 0:
		draw_polyline(
			EggFx.crack_points(position, rx, ry, cracks), EggFx.CRACK_COLOR, 1.0, true
		)
	if draw_hp_bar:
		_draw_egg_hp_bar(position, egg)
	var pips: int = egg.raids_left
	# A zero-day frame never exists (advance_eggs hatches at once), so the gold
	# ring reads as "about to hatch" during the final incubation raid instead.
	if pips <= 1:
		var ring := _ellipse_points(position, rx + 2.6, ry + 2.6, 18)
		ring.append(ring[0])
		var glow: Color = EGG_READY
		glow.a = EggFx.ready_glow_alpha(_egg_time) if pips == 1 else 1.0
		draw_polyline(ring, glow, 1.6, true)
	if pips <= 0:
		return
	var start_x: float = -float(pips - 1) * 1.8
	for index in pips:
		draw_circle(position + Vector2(start_x + float(index) * 3.6, ry + 3.0), 1.1, EGG_PIP)


func _draw_egg_hp_bar(position: Vector2, egg: EggState, hit: Dictionary = {}) -> void:
	if (
		egg == null or not egg.is_alive()
		or (GameState.phase != GameState.Phase.RAID and GameState.phase != GameState.Phase.RESULTS)
	):
		return
	var scale: float = HitFx.scale(hit)
	_draw_hp_bar(position, egg.hp, egg.max_hp, EGG_RADIUS_Y * scale)


func _ellipse_points(
	center: Vector2, radius_x: float, radius_y: float, segments: int
) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in segments:
		var angle: float = TAU * float(index) / float(segments)
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	return points


func _draw_monster(position: Vector2, monster: MonsterState, hit: Dictionary = {}, draw_hp_bar: bool = true) -> void:
	var scale: float = HitFx.scale(hit)
	var flash: float = HitFx.flash_alpha(hit)
	var squash: float = placement_squash(float(_placement_stamps.get(monster.instance_id, 0.0)))
	var sprite_texture: Texture2D = MonsterArt.texture_for(monster.def_id)
	var clip: String = _monster_clip(monster)
	if MonsterArt.has_clip(monster.def_id, clip):
		sprite_texture = MonsterArt.clip_texture_for(monster.def_id, clip)
	var disabled: bool = is_monster_disabled_for_move(monster.instance_id)
	var is_selected: bool = (
		GameState.phase == GameState.Phase.BUILD
		and not disabled
		and monster.instance_id == selected_monster_id
	)
	# Geometric tokens keep the old ring-under-token layering; a sprite is wider
	# than the ring, so its halo draws after the frame to stay visible.
	if is_selected and sprite_texture == null:
		_draw_selection_ring(position, scale)
	if monster.roams_between_rooms and monster.is_alive():
		_draw_bat_cues(position, monster)
	_draw_token(position, monster, scale, flash, squash, sprite_texture, clip, disabled)
	if is_selected and sprite_texture != null:
		_draw_selection_ring(position, scale)
	if not monster.item_id.is_empty():
		_draw_item_mark(position, scale)
	if not monster.is_alive() and not MonsterArt.has_clip(monster.def_id, "death"):
		_draw_downed_mark(position, scale)
	if draw_hp_bar:
		_draw_monster_hp_bar(position, monster, hit)


func _draw_monster_hp_bar(position: Vector2, monster: MonsterState, hit: Dictionary = {}) -> void:
	if (
		monster == null or not monster.is_alive()
		or (GameState.phase != GameState.Phase.RAID and GameState.phase != GameState.Phase.RESULTS)
	):
		return
	var scale: float = HitFx.scale(hit)
	# Atlas sprites are taller than the geometric token, so lift the bar above
	# the drawn frame instead of painting it over the monster's head.
	_draw_hp_bar(
		position, monster.hp, monster.max_hp, _monster_hp_radius(monster, scale),
		monster.hp_bar_offset_y
	)


## The state clip UnitView draws for this token. Death beats attack beats walk;
## every absent clip falls back to idle, so a row only needs the states it has.
func _monster_clip(monster: MonsterState) -> String:
	if not monster.is_alive() and MonsterArt.has_clip(monster.def_id, "death"):
		return "death"
	if MonsterArt.has_clip(monster.def_id, "attack"):
		var attack_start: Variant = _monster_attack_start.get(monster.instance_id, null)
		if attack_start is float or attack_start is int:
			if (
				_monster_art_time - float(attack_start)
				< MonsterArt.clip_duration_s(monster.def_id, "attack")
			):
				return "attack"
	if (
		GameState.phase == GameState.Phase.RAID
		and bool(_monster_moving.get(monster.instance_id, false))
		and MonsterArt.has_clip(monster.def_id, "walk")
	):
		return "walk"
	return "idle"


## One-shot clips play from their recorded event; looping clips use the global
## view clock so their phase stays stable across clip switches.
func _monster_clip_time(monster: MonsterState, clip: String) -> float:
	if clip == "attack":
		var start: Variant = _monster_attack_start.get(
			monster.instance_id, _monster_art_time
		)
		return maxf(0.0, _monster_art_time - float(start))
	if clip == "death":
		var start: Variant = _monster_death_start.get(
			monster.instance_id, _monster_art_time
		)
		return maxf(0.0, _monster_art_time - float(start))
	return _monster_art_time


## HP-bar anchor radius for a monster: the geometric token radius, or half the
## registered sprite height plus a 2px gap so the bar clears the tallest art.
func _monster_hp_radius(monster: MonsterState, scale: float) -> float:
	var radius: float = TOKEN_RADIUS * scale
	if not MonsterArt.has_art(monster.def_id):
		return radius
	var art_size: Vector2 = MonsterArt.draw_size_for(monster.def_id) * scale
	var art_offset: Vector2 = MonsterArt.draw_offset_for(monster.def_id)
	return maxf(radius, art_size.y * 0.5 - art_offset.y + 2.0)


## A bat in flight gets faint chevrons behind it; a landed bat flutters while the
## sim's pause timer is still running. Both read only roaming state and RaidFx
## time math, so the trail never changes targeting, flight, or room occupancy.
func _draw_bat_cues(position: Vector2, monster: MonsterState) -> void:
	if GameState.phase != GameState.Phase.RAID:
		return
	if monster.is_roaming():
		var heading: Vector2 = Vector2.LEFT
		var graph: DungeonGraph = GameState.graph
		if graph != null and monster.roam_target_room >= 0:
			var to_target: Vector2 = (
				graph.room_center_px(monster.roam_target_room) - monster.position_px
			)
			if to_target.length_squared() > 0.01:
				heading = to_target
		var trail: Color = BAT_TRAIL_COLOR
		trail.a = 0.45
		for stroke in RaidFx.bat_streak_points(position, heading):
			draw_polyline(stroke, trail, BAT_CUE_WIDTH, true)
		return
	if monster.roam_pause_ticks <= 0:
		return
	var ratio: float = clampf(
		float(monster.roam_pause_ticks) / float(RaidSim.ROAM_PAUSE_TICKS), 0.0, 1.0
	)
	var alpha: float = RaidFx.bat_flutter_alpha(_bat_time, ratio, monster.instance_id)
	if alpha <= 0.01:
		return
	var radius: float = RaidFx.bat_flutter_radius(_bat_time, ratio, monster.instance_id)
	var flutter: Color = BAT_FLUTTER_COLOR
	flutter.a = alpha
	draw_arc(position, radius, -0.95 * PI, -0.08 * PI, 10, flutter, BAT_CUE_WIDTH, true)
	draw_arc(position, radius, 1.08 * PI, 1.95 * PI, 10, flutter, BAT_CUE_WIDTH, true)


## Two thin gold rings read as a selection halo without changing the token art.
func _draw_selection_ring(position: Vector2, scale: float = 1.0) -> void:
	var radius: float = TOKEN_RADIUS * scale + 3.0
	draw_arc(position, radius, 0.0, TAU, 24, SELECT_RING, 1.8, true)
	draw_arc(position, radius + 2.0, 0.0, TAU, 24, SELECT_RING_SOFT, 1.0, true)


## Small gold pip marks an equipped item; the item slot rides the token.
func _draw_item_mark(position: Vector2, scale: float = 1.0) -> void:
	var r: float = TOKEN_RADIUS * scale
	draw_circle(position + Vector2(r - 1.0, -r + 1.0), 2.4 * scale, OUTLINE)
	draw_circle(position + Vector2(r - 1.0, -r + 1.0), 1.6 * scale, ITEM_GOLD)


## A trap room shows one glyph: red while armed, cyan once the party has
## revealed it. Unrevealed traps stay dim during the raid so they read as silent.
## When a trap has registered art, the sprite plays idle/activate; geometry is the
## fallback for every other trap.
func _draw_trap(graph: DungeonGraph, room: RoomState) -> void:
	var trap: TrapState = room.trap
	var center: Vector2 = _trap_position(graph, room)
	var color: Color = TRAP_ARMED
	if trap.revealed:
		color = TRAP_REVEALED
	elif GameState.phase == GameState.Phase.RAID:
		color.a = 0.55
	if _TrapArt.has_art(trap.def_id):
		var clip: String = _trap_clip(trap, room.id)
		var sprite_texture: Texture2D = _TrapArt.clip_texture_for(trap.def_id, clip)
		if sprite_texture != null:
			_draw_trap_sprite(center, trap, room.id, clip, sprite_texture, color)
			return
	var points := PackedVector2Array([
		center + Vector2(0.0, -TRAP_RADIUS),
		center + Vector2(TRAP_RADIUS, 0.0),
		center + Vector2(0.0, TRAP_RADIUS),
		center + Vector2(-TRAP_RADIUS, 0.0),
	])
	draw_colored_polygon(points, color)
	draw_polyline(points, OUTLINE, 1.5, true)
	if trap.revealed:
		_draw_trap_revealed_cue(center, _trap_reveal_time)


## A cyan pulsing ring plus an eye badge over a detected trap. The badge sits
## above the glyph/sprite so art-backed traps are just as legible as geometry.
func _draw_trap_revealed_cue(center: Vector2, time: float) -> void:
	var pulse: float = trap_revealed_pulse(time)
	var ring_color: Color = Color(
		TRAP_EYE_COLOR.r, TRAP_EYE_COLOR.g, TRAP_EYE_COLOR.b, 0.42 + 0.48 * pulse
	)
	draw_arc(
		center, trap_revealed_ring_radius(time), 0.0, TAU, 24, ring_color, 1.6, true
	)
	var eye: Vector2 = center + TRAP_EYE_OFFSET
	var r: float = TRAP_EYE_RADIUS
	draw_circle(eye, r + 1.2, TRAP_EYE_BACK)
	draw_arc(eye, r, PI * 0.15, PI * 0.85, 12, TRAP_EYE_COLOR, 1.4, true)
	draw_arc(eye, r, PI * 1.15, PI * 1.85, 12, TRAP_EYE_COLOR, 1.4, true)
	draw_circle(eye, 2.6, TRAP_EYE_COLOR)
	draw_circle(eye, 1.2, TRAP_EYE_BACK)
	draw_circle(eye + Vector2(-0.8, -0.8), 0.6, Color.WHITE)


func _trap_clip(trap: TrapState, room_id: int) -> String:
	if _TrapArt.has_clip(trap.def_id, "activate"):
		var start: Variant = _trap_activate_start.get(room_id, null)
		if start is float or start is int:
			if _trap_art_time - float(start) < _TrapArt.clip_duration_s(trap.def_id, "activate"):
				return "activate"
	return "idle"


func _trap_clip_time(room_id: int, clip: String) -> float:
	if clip == "activate":
		var start: Variant = _trap_activate_start.get(room_id, _trap_art_time)
		return maxf(0.0, _trap_art_time - float(start))
	return _trap_art_time


func _draw_trap_sprite(
	center: Vector2, trap: TrapState, room_id: int, clip: String,
	sprite_texture: Texture2D, tint: Color
) -> void:
	var time: float = _trap_clip_time(room_id, clip)
	var frame: int = _TrapArt.clip_frame_index(trap.def_id, clip, time, room_id)
	var region: Rect2 = _TrapArt.clip_region_for(trap.def_id, clip, frame)
	if region.size.x <= 0.0 or region.size.y <= 0.0:
		return
	var size: Vector2 = _TrapArt.draw_size_for(trap.def_id)
	var draw_pos: Vector2 = center + _TrapArt.draw_offset_for(trap.def_id) - size * 0.5
	var modulate: Color = Color.WHITE
	# Keep the existing raid-hidden/readability cue as a light tint only.
	if tint != TRAP_ARMED:
		modulate = Color(1.0, 1.0, 1.0, 1.0)
	if GameState.phase == GameState.Phase.RAID and not trap.revealed:
		modulate.a = 0.99
	draw_texture_rect_region(sprite_texture, Rect2(draw_pos, size), region, modulate)


func _draw_token(
	position: Vector2, monster: MonsterState, scale: float = 1.0, flash: float = 0.0,
	squash_y: float = 1.0, sprite_texture: Texture2D = null, clip: String = "idle",
	disabled: bool = false
) -> void:
	if sprite_texture != null:
		_draw_sprite_token(
			position, monster, sprite_texture, scale, flash, squash_y, clip, disabled
		)
		return
	var color: Color = DOWNED_COLOR if not monster.is_alive() else _monster_color(monster.def_id)
	if disabled:
		color = MONSTER_DISABLED_COLOR
	color = color.lerp(Color.WHITE, clampf(flash, 0.0, 1.0))
	var r: float = TOKEN_RADIUS * scale
	if is_equal_approx(squash_y, 1.0):
		draw_circle(position, r + 1.5, OUTLINE)
		draw_circle(position, r, color)
	else:
		draw_colored_polygon(
			_ellipse_points(position, r + 1.5, (r + 1.5) * squash_y, 16), OUTLINE
		)
		draw_colored_polygon(_ellipse_points(position, r, r * squash_y, 16), color)


## Draws one registered atlas frame on the existing defender anchor. The clip
## chooses the sheet, frame, and local age; size and offset stay the idle row's
## token footprint so labels and HP bars never jump between states.
func _draw_sprite_token(
	position: Vector2,
	monster: MonsterState,
	texture: Texture2D,
	scale: float,
	flash: float,
	squash_y: float,
	clip: String = "idle",
	disabled: bool = false
) -> void:
	var time: float = _monster_clip_time(monster, clip)
	var phase: int = 0
	if MonsterArt.clip_loops(monster.def_id, clip):
		phase = monster.instance_id
	var frame: int = MonsterArt.clip_frame_index(monster.def_id, clip, time, phase)
	var region: Rect2 = MonsterArt.clip_region_for(monster.def_id, clip, frame)
	if region.size.x <= 0.0 or region.size.y <= 0.0:
		return
	var size: Vector2 = MonsterArt.draw_size_for(monster.def_id) * scale
	if size.x <= 0.0 or size.y <= 0.0:
		return
	size.y *= squash_y
	var center: Vector2 = position + MonsterArt.draw_offset_for(monster.def_id)
	var rect := Rect2(center - size * 0.5, size)
	var tint: Color = Color.WHITE
	if not monster.is_alive() and clip != "death":
		tint = DOWNED_COLOR
	if disabled:
		tint = MONSTER_DISABLED_TINT
	tint = tint.lerp(Color.WHITE, clampf(flash, 0.0, 1.0))
	draw_texture_rect_region(texture, rect, region, tint)


func _draw_hp_bar(
	position: Vector2, hp: int, max_hp: int, radius: float = TOKEN_RADIUS, y_offset: float = 0.0
) -> void:
	if max_hp <= 0:
		return
	var ratio: float = clampf(float(hp) / float(max_hp), 0.0, 1.0)
	var top_left := position + Vector2(-HP_WIDTH * 0.5, -radius - HP_OFFSET_Y + y_offset)
	draw_rect(Rect2(top_left, Vector2(HP_WIDTH, HP_HEIGHT)), HP_BACK, true)
	if ratio <= 0.0:
		return
	var fill_color: Color = HP_GOOD
	if ratio <= 0.3:
		fill_color = HP_LOW
	elif ratio <= 0.6:
		fill_color = HP_HURT
	draw_rect(Rect2(top_left, Vector2(HP_WIDTH * ratio, HP_HEIGHT)), fill_color, true)


func _draw_downed_mark(position: Vector2, scale: float = 1.0) -> void:
	var d: float = 3.0 * scale
	draw_line(
		position + Vector2(-d, -d),
		position + Vector2(d, d),
		OUTLINE,
		1.5
	)
	draw_line(
		position + Vector2(d, -d),
		position + Vector2(-d, d),
		OUTLINE,
		1.5
	)


func _monster_color(def_id: String) -> Color:
	match def_id:
		"slime":
			return Color(0.42, 0.85, 0.42, 1.0)
		"bat":
			return Color(0.7, 0.48, 0.95, 1.0)
		"skeleton":
			return Color(0.88, 0.86, 0.74, 1.0)
		"goblin":
			return Color(0.62, 0.76, 0.3, 1.0)
		"spider":
			return Color(0.72, 0.3, 0.32, 1.0)
		"zombie":
			return Color(0.42, 0.68, 0.56, 1.0)
		"seer":
			return Color(0.66, 0.52, 0.95, 1.0)
		"golem":
			return Color(0.65, 0.52, 0.36, 1.0)
		"mimic":
			return Color(0.9, 0.72, 0.25, 1.0)
		"dragon_whelp":
			return Color(0.95, 0.5, 0.22, 1.0)
		"blue_dragon":
			return Color(0.36, 0.6, 0.98, 1.0)
		"shaman":
			return Color(0.35, 0.9, 0.68, 1.0)
		"imp":
			return Color(0.95, 0.3, 0.3, 1.0)
		_:
			return Color(0.8, 0.8, 0.86, 1.0)
