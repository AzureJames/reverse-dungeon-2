extends TestBase

## Headless ULT particle check: impact particles use the monster style tint plus
## the band palette, spawn only on a real hit, and scale with both the timing
## verdict and the charging monster's ATK. Presentation-only; no sim state read.
## Run: godot --headless --path . --script res://tests/test_ultimate_fx.gd


func _run() -> void:
	_test_pure_recipes()
	await _test_scene_particles()
	_finish(
		"ULT particle checks passed (band palette, verdict/ATK counts, scene spawn)."
	)


func _test_pure_recipes() -> void:
	var perfect: Dictionary = UltimateFx.particle_recipe("bone", RhythmUltimate.BAND_PERFECT, 4)
	var good: Dictionary = UltimateFx.particle_recipe("bone", RhythmUltimate.BAND_GOOD, 4)
	var baseline: Dictionary = UltimateFx.particle_recipe("bone", RhythmUltimate.BAND_BASELINE, 4)
	var miss: Dictionary = UltimateFx.particle_recipe("bone", RhythmUltimate.BAND_MISS, 201)
	_check(
		int(perfect["count"]) > int(good["count"])
			and int(good["count"]) > int(baseline["count"]),
		"particle count ranks perfect > good > baseline"
	)
	_check(int(miss["count"]) == 0, "a miss spawns no particles even for a dragon")

	var low_atk: int = UltimateFx.particle_count("bone", RhythmUltimate.BAND_GOOD, 4)
	var high_atk: int = UltimateFx.particle_count("bone", RhythmUltimate.BAND_GOOD, 16)
	var dragon_atk: int = UltimateFx.particle_count("bone", RhythmUltimate.BAND_GOOD, 47)
	_check(high_atk > low_atk, "high-ATK carriers add particles")
	_check(dragon_atk > high_atk, "dragon-tier ATK adds another particle step")
	_check(
		UltimateFx.particle_count("bone", RhythmUltimate.BAND_PERFECT, 201)
			<= UltimateFx.MAX_PARTICLE_COUNT,
		"particle counts stay under the layer's transient cap"
	)

	var colors: Array[Color] = perfect["colors"]
	_check(
		not colors.is_empty() and colors[0] == Color(UltimateFx.BANDS["perfect"]["particle"]),
		"perfect particles lead with the bright-green band colour"
	)
	_check(
		colors.has(Color(UltimateFx.STYLES["bone"]["tint"])),
		"particles carry the monster style tint"
	)
	_check(
		colors.has(Color(UltimateFx.BANDS["perfect"]["vignette"])),
		"perfect particles add the gold highlight"
	)
	var glyphs: Array[String] = perfect["glyphs"]
	_check(
		not glyphs.is_empty() and glyphs[0] == str(UltimateFx.STYLES["bone"]["spark"]),
		"the style's spark glyph leads the burst"
	)


func _test_scene_particles() -> void:
	var ctx: Dictionary = await boot_dungeon(17)
	var dungeon: Node = ctx.get("dungeon", null) as Node
	if dungeon == null:
		return
	var layer: Node = dungeon.get_node_or_null("VfxLayer")
	_check(layer != null, "the dungeon owns a VfxLayer")
	if layer == null:
		return

	# A lapsed ULT paints only the muted vignette: no impact particles at all.
	layer.spawn_ultimate(
		Vector2(240.0, 180.0), "flame", RhythmUltimate.BAND_MISS, 47
	)
	await process_frame
	_check(
		_ultimate_particles(layer).is_empty(),
		"a lapsed ULT spawns no impact particles"
	)

	layer.spawn_ultimate(
		Vector2(240.0, 180.0), "flame", RhythmUltimate.BAND_PERFECT, 47
	)
	await process_frame
	var particles: Array = _ultimate_particles(layer)
	var expected: int = UltimateFx.particle_count("flame", RhythmUltimate.BAND_PERFECT, 47)
	_check(
		particles.size() == expected,
		"scene spawns the pure particle count for a perfect dragon ULT"
	)
	var palette: Array[Color] = UltimateFx.particle_colors("flame", RhythmUltimate.BAND_PERFECT)
	var band_tinted: int = 0
	for child in particles:
		if (
			child.has_meta("ultimate_particle_color")
			and child.get_meta("ultimate_particle_color") == palette[0]
		):
			band_tinted += 1
	_check(band_tinted > 0, "spawned labels use the band palette")


func _ultimate_particles(layer: Node) -> Array:
	var found: Array = []
	for child in layer.get_children():
		if child.has_meta("ultimate_particle"):
			found.append(child)
	return found
