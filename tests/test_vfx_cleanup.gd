extends TestBase

## Phase 0 characterization: VfxLayer's public façade is stable and every
## transient it spawns cleans itself up. The Phase 2 extraction keeps this test
## green without tests reaching into effect classes or child names.

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(17)
	var dungeon: Node = ctx.get("dungeon", null)
	_check(dungeon != null, "cleanup check boots the dungeon")
	if dungeon == null:
		_finish("VFX cleanup checks failed (no dungeon).")
		return
	dungeon.set_process(false)
	var vfx: Node = dungeon.get_node_or_null("VfxLayer")
	_check(vfx != null, "the runtime VfxLayer exists")
	if vfx == null:
		_finish("VFX cleanup checks failed (no VfxLayer).")
		return

	_check(vfx.has_method("effect_count"), "VfxLayer keeps effect_count()")
	_check(vfx.has_method("spawn_damage"), "VfxLayer keeps spawn_damage()")
	_check(vfx.has_method("spawn_regen"), "VfxLayer keeps spawn_regen()")
	_check(vfx.has_method("spawn_trap_effect"), "VfxLayer keeps spawn_trap_effect()")
	_check(vfx.has_method("spawn_placement_stamp"), "VfxLayer keeps spawn_placement_stamp()")

	vfx.call("spawn_damage", Vector2(100.0, 100.0), 5, "monster")
	vfx.call("spawn_regen", Vector2(120.0, 100.0), 2)
	vfx.call("spawn_trap_effect", Vector2(140.0, 100.0), "spike_pit")
	vfx.call("spawn_placement_stamp", Vector2(160.0, 100.0))
	_check(int(vfx.call("effect_count", "all", "")) >= 4, "spawns register on the façade")

	await create_timer(1.3).timeout
	_check(int(vfx.call("effect_count", "all", "")) == 0, "all spawned transients free themselves")
	_finish("VFX cleanup checks passed (façade and lifetime cleanup).")
