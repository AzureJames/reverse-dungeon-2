extends TestBase

## Headless checks for the modular ultimate VFX: a data-driven style registry
## keyed by monster, band profiles (perfect freeze / gold vignette, muted gray
## miss), transient burst + vignette spawns, and the controller's presentation-
## only hitstop. Nothing here touches sim state, gold, or build legality.
## Run: godot --headless --path . --script res://tests/test_ultimate_fx.gd


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(17)
	var state = boot.get("state")
	var data = boot.get("data")
	var dungeon = boot.get("dungeon")
	if state == null or data == null or dungeon == null:
		_finish()
		return
	dungeon.set_process(false)
	var bus = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload exists")
	var controller: Node = dungeon
	var scene_vfx = controller.get("vfx_layer")
	_check(scene_vfx != null, "the controller owns a VfxLayer")

	# 1. Every roster monster maps to a real style with a shared shape primitive.
	var roster: Dictionary = data.get_monster_defs()
	var shapes: Array[String] = ["crescent", "wave", "fangs", "bolt", "spiral", "ring"]
	_check(roster.size() == 14, "the roster has 14 monsters")
	_check(
		UltimateFx.MONSTER_STYLES.size() == roster.size(),
		"every monster has its own style map row"
	)
	for def_id in roster.keys():
		var style_id: String = str(UltimateFx.MONSTER_STYLES.get(def_id, ""))
		_check(UltimateFx.STYLES.has(style_id), "%s maps to a real style" % def_id)
		if UltimateFx.STYLES.has(style_id):
			var shape: String = str(UltimateFx.STYLES[style_id]["shape"])
			_check(shapes.has(shape), "%s uses a shared shape primitive" % def_id)

	# 2. Unknown or missing monsters fall back to the default crescent.
	_check(
		UltimateFx.style_id_for_monster(null) == UltimateFx.DEFAULT_STYLE_ID,
		"a null monster uses the default crescent"
	)
	var unknown := MonsterState.new(data.get_monster_def("slime"), 1, 1)
	unknown.def_id = "brand_new_monster"
	_check(
		UltimateFx.style_id_for_monster(unknown) == UltimateFx.DEFAULT_STYLE_ID,
		"an unmapped monster falls back to the default crescent"
	)

	# 3. Room selection skips downed monsters and picks a living carrier.
	var room = state.graph.get_room(1)
	room.monsters.clear()
	var downed := MonsterState.new(data.get_monster_def("slime"), 1, 99)
	downed.state = MonsterState.State.DOWNED
	var live := MonsterState.new(data.get_monster_def("bat"), 1, 100)
	room.monsters.append(downed)
	room.monsters.append(live)
	_check(
		UltimateFx.style_id_for_room(room) == "flutter",
		"a downed monster cannot be the style carrier"
	)
	_check(
		UltimateFx.style_id_for_room(null) == UltimateFx.DEFAULT_STYLE_ID,
		"a null room uses the default crescent"
	)

	# 4. Band profiles: perfect is strong/gold/two-frame, miss is flat/gray/no arc.
	var perfect: Dictionary = UltimateFx.resolve(room, "perfect", "flame")
	_check(perfect["arc"] == true, "perfect draws an arc")
	_check(float(perfect["strength"]) == 1.0, "perfect has full strength")
	_check(int(perfect["freeze_frames"]) == 2, "perfect holds two frames")
	_check(str(perfect["shape"]) == "wave", "the flame style keeps its wave shape")
	var miss: Dictionary = UltimateFx.resolve(room, "miss", "flame")
	_check(miss["arc"] == false, "miss draws no arc")
	_check(float(miss["strength"]) == 0.0, "miss has no flourish strength")
	_check(int(miss["sparks"]) == 0, "miss draws no sparks")
	var gold: Color = perfect["vignette"]
	var gray: Color = miss["vignette"]
	_check(gold.r > gray.r and gold.g > gray.g, "perfect vignette is gold, miss is muted")
	_check(gray.r < 0.7 and gray.g < 0.7, "the miss vignette reads as gray")
	_check(UltimateFx.freeze_frames("perfect") == 2, "perfect freezes two frames")
	_check(UltimateFx.freeze_frames("good") == 0, "good does not freeze")
	_check(
		UltimateFx.freeze_frames("unknown_band") == 0,
		"an unknown band falls back to no freeze"
	)

	# 4b. Verdict copy shows the whole ULT multiplier, not just the circle roll.
	_check(
		UltimateFx.verdict_text("perfect", 1.0) == "PERFECT! 5.25x",
		"a bar-only perfect reads 5.25x a normal attack"
	)
	_check(
		UltimateFx.verdict_text("perfect", 2.5) == "PERFECT! 13.13x",
		"peak circle x perfect bar reads 13.13x a normal attack"
	)
	_check(
		UltimateFx.verdict_text("good", 1.0) == "GOOD! 3.45x",
		"good bar reads 3.45x a normal attack"
	)
	_check(UltimateFx.verdict_text("miss", 2.5) == "MISS", "a miss has no multiplier")
	_check(
		VfxLayer.circle_result_text("peak") == "PERFECT! x2.5"
			and VfxLayer.circle_result_text("late") == "TOO LATE",
		"the circle stamp names its own band instead of the final verdict"
	)
	_check(
		VfxLayer.circle_result_color("peak").g > 0.9
			and VfxLayer.circle_result_color("late").g < 0.2,
		"the circle stamp keeps the ring's band colour"
	)

	# 5. Vignette coverage is pure and thickness is clamped.
	var screen := Rect2(Vector2.ZERO, Vector2(1152.0, 648.0))
	var bands: Array = UltimateFx.vignette_band_rects(screen, 64.0)
	_check(bands.size() == 4, "the vignette is four screen-edge bands")
	_check(bands[0].position == Vector2.ZERO, "the top band starts at the corner")
	_check(is_equal_approx(bands[0].size.y, 64.0), "the top band has the requested thickness")
	_check(is_equal_approx(bands[1].end.y, screen.end.y), "the bottom band reaches the screen edge")
	_check(is_equal_approx(bands[2].size.x, 64.0), "the left band has the requested thickness")
	_check(is_equal_approx(bands[3].end.x, screen.end.x), "the right band reaches the screen edge")
	var clamped: Array = UltimateFx.vignette_band_rects(screen, 99999.0)
	_check(
		clamped[0].size.y <= screen.size.y * 0.5,
		"an oversized thickness is clamped to half the screen"
	)
	_check(is_equal_approx(VfxLayer.ultimate_alpha(0.0), 0.0), "arc alpha starts at zero")
	_check(is_equal_approx(VfxLayer.ultimate_alpha(1.0), 0.0), "arc alpha ends at zero")
	_check(VfxLayer.ultimate_alpha(0.5) > 0.0, "arc alpha is visible mid-sweep")
	_check(is_equal_approx(VfxLayer.vignette_alpha(0.5), 1.0), "vignette peaks mid-flash")

	# 6. Spawn effects on a fresh layer: perfect gets an arc plus a gold vignette.
	var layer := VfxLayer.new()
	root.add_child(layer)
	layer.spawn_ultimate(Vector2(100.0, 120.0), "flame", "perfect")
	var burst = _find_burst(layer)
	_check(burst != null, "perfect spawns a sweeping arc burst")
	if burst != null:
		var recipe: Dictionary = burst.get("recipe")
		_check(str(recipe["shape"]) == "wave", "the burst uses the captured monster style")
		_check(burst.position == Vector2(100.0, 120.0), "the burst anchors at the room")
	var vignette = _find_vignette(layer)
	_check(vignette != null, "perfect spawns a screen vignette")
	if vignette != null:
		var tint: Color = vignette.get("tint")
		_check(tint.r > 0.9 and tint.g > 0.8, "the perfect vignette is gold")

	# 7. Miss spawns no arc, but still flashes the muted gray vignette.
	var layer_miss := VfxLayer.new()
	root.add_child(layer_miss)
	layer_miss.spawn_ultimate(Vector2(100.0, 120.0), "flame", "miss")
	_check(_find_burst(layer_miss) == null, "miss draws no arc burst")
	var vignette_miss = _find_vignette(layer_miss)
	_check(vignette_miss != null, "miss still flashes the vignette")
	if vignette_miss != null:
		var miss_tint: Color = vignette_miss.get("tint")
		_check(miss_tint.r < 0.7, "the miss vignette is muted gray")

	# 8. The controller maps the bus event to VFX + a presentation-only hold.
	var gold_before: int = state.run.gold
	var phase_before: int = state.phase
	# Freeze the camera so a scripted pan can verify that result stamps re-anchor
	# to the viewport centre instead of drifting with a world-space room point.
	var camera: Camera2D = dungeon.get_node_or_null("Camera2D")
	if camera != null:
		camera.set_process(false)
	# Result timing: the verdict stamp is resolution-only. Ready/circle events
	# never paint a result over the live ring.
	bus.emit_signal("ultimate_ready", 1)
	bus.emit_signal("ultimate_circle_resolved", 1, "peak", 2.5)
	_check(
		_find_label(scene_vfx, "PERFECT! 5.25x") == null,
		"no verdict while the ring is live"
	)
	var circle_result = _find_label(scene_vfx, "PERFECT! x2.5")
	_check(circle_result != null, "the circle resolution spawns its own result stamp")
	if circle_result != null:
		var expected_circle: Vector2 = (
			VfxLayer.center_local(scene_vfx) + VfxLayer.CIRCLE_RESULT_OFFSET
		)
		_check(
			is_equal_approx(circle_result.position.x, expected_circle.x)
				and is_equal_approx(circle_result.position.y, expected_circle.y),
			"the circle result sits at the viewport centre"
		)
		_check(
			int(circle_result.get_theme_constant("outline_size")) == 3,
			"the circle result keeps the shared hard outline"
		)
		if camera != null:
			camera.position += Vector2(48.0, 0.0)
			await process_frame
			var panned_center: Vector2 = VfxLayer.center_local(scene_vfx)
			_check(
				is_equal_approx(
					circle_result.position.x,
					panned_center.x + VfxLayer.CIRCLE_RESULT_OFFSET.x
				),
				"the circle result stays centred while the RAID camera pans"
			)
	bus.emit_signal("ultimate_resolved", 1, "perfect", 41)
	var verdict = _find_label(scene_vfx, "PERFECT! 5.25x")
	_check(verdict != null, "the verdict stamp appears on resolution")
	_check(
		_find_label(scene_vfx, "PERFECT!") == null,
		"no bare medieval verdict copy remains beside the multiplier"
	)
	_check(
		_find_label(scene_vfx, "PERFECT! x2.5") != null,
		"the circle result stays up independently while the bar verdict lands"
	)
	if verdict != null:
		var expected_verdict: Vector2 = (
			VfxLayer.center_local(scene_vfx)
				+ VfxLayer.verdict_offset("PERFECT! 5.25x", 22)
		)
		_check(
			is_equal_approx(verdict.position.x, expected_verdict.x)
				and is_equal_approx(verdict.position.y, expected_verdict.y),
			"the bar verdict stamps at the viewport centre"
		)
		_check(
			int(verdict.get_theme_constant("outline_size")) == 3,
			"the verdict stamp keeps its hard outline"
		)
		_check(
			is_equal_approx(
				verdict.get_theme_color("font_outline_color").a, 1.0
			),
			"the verdict outline is opaque"
		)
	# One large medieval stamp owns the whole double-ULT multiplier; no separate
	# small fallback-font caption is drawn over it.
	var merged_vfx := VfxLayer.new()
	root.add_child(merged_vfx)
	merged_vfx.spawn_verdict("perfect", 2.5)
	var merged = _find_label(merged_vfx, "PERFECT! 13.13x")
	_check(merged != null, "the large verdict absorbs the double-ULT multiplier")
	if merged != null:
		_check(
			merged.get_theme_font("font") == VfxLayer.FONT,
			"the merged verdict keeps the medieval face"
		)
		_check(
			int(merged.get_theme_font_size("font_size")) == 22,
			"the merged verdict keeps the large size"
		)
	if camera != null:
		camera.set_process(true)
	_check(_find_burst(scene_vfx) != null, "ultimate_resolved spawns a burst")
	_check(_find_vignette(scene_vfx) != null, "ultimate_resolved spawns a vignette")
	_check(controller.get("_ult_freeze_frames") == 2, "perfect arms a two-frame hold")
	_check(controller.call("_consume_ult_freeze"), "the first held frame is consumed")
	_check(controller.call("_consume_ult_freeze"), "the second held frame is consumed")
	_check(not controller.call("_consume_ult_freeze"), "no third frame is held")
	_check(state.run.gold == gold_before, "ULT VFX never change the Hoard")
	_check(state.phase == phase_before, "ULT VFX never change the phase")
	bus.emit_signal("ultimate_resolved", 1, "miss", 0)
	_check(controller.get("_ult_freeze_frames") == 0, "a miss arms no hold")

	# 9. The style is captured at charge time and cleared on a run boundary.
	room.monsters.clear()
	room.monsters.append(live)  # bat -> flutter
	bus.emit_signal("ultimate_ready", 1)
	var cached: Dictionary = controller.get("_ult_style_by_room")
	_check(str(cached.get(1, "")) == "flutter", "the style is captured when ULT charges")
	live.state = MonsterState.State.DOWNED  # a later down must not swap the effect
	_check(str(cached.get(1, "")) == "flutter", "a later down cannot change the captured style")
	controller.call("_clear_ult_presentation")
	_check(str(cached.get(1, "")) == "", "a run boundary clears cached styles")
	_check(controller.get("_ult_freeze_frames") == 0, "a run boundary clears pending hitstop")
	room.monsters.clear()

	# 10. Transient effects free themselves after their short lifetimes.
	await create_timer(1.0).timeout
	_check(_find_label(scene_vfx, "PERFECT! x2.5") == null, "the circle result frees itself")
	_check(_find_burst(layer) == null, "the burst frees itself")
	_check(_find_vignette(layer) == null, "the vignette effect frees itself")
	_check(_find_burst(layer_miss) == null, "the miss burst path stays empty")

	_finish("Ultimate VFX checks passed (styles, bands, spawns, hitstop, pure rules).")


func _find_burst(layer: Node) -> Node:
	for child in layer.get_children():
		if child.get("recipe") != null and child.has_method("setup"):
			return child
	return null


func _find_vignette(layer: Node) -> Node:
	for child in layer.get_children():
		if child.get("tint") != null:
			return child
	return null


func _find_label(layer: Node, text: String) -> Node:
	for child in layer.get_children():
		if child is Label and child.text == text:
			return child
	return null
