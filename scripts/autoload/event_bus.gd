extends Node

## Cross-system facts only (§4.2 CODE_PLAN.md). Per-tick combat details stay
## local to the systems that produce them; this bus is for state changes the
## UI and later systems need to observe.

signal phase_changed(from_phase: int, to_phase: int)
signal hoard_changed(gold: int)
signal room_unlocked(room_id: int)
signal corridor_bought(room_a: int, room_b: int, unlocked_room: int, cost: int)
signal corridor_sold(room_a: int, room_b: int, refund: int)
signal lock_placed(room_a: int, room_b: int, key_room_id: int, cost: int)
signal purchase_made(kind: String, room_id: int, cost: int)
signal purchase_refunded(kind: String, room_id: int, amount: int)
signal monster_sold(monster_id: int, room_id: int, refund: int)
signal trap_sold(room_id: int, refund: int)
signal wave_spawned(count: int)
signal hero_downed(hero_id: int, room_id: int)
signal unit_downed(unit_id: int, room_id: int)
signal egg_destroyed(egg_id: int, room_id: int)
signal ultimate_ready(room_id: int)
signal ultimate_circle_resolved(room_id: int, circle_band: String, circle_multiplier: float)
signal ultimate_resolved(room_id: int, band: String, damage: int)
signal trap_activated(room_id: int, trap_id: String)
signal trap_triggered(room_id: int, trap_id: String, hero_id: int, damage: int)
signal trap_revealed(room_id: int, trap_id: String, hero_id: int)
signal unit_damaged(unit_id: int, room_id: int, damage: int, source: String)
signal hero_damaged(hero_id: int, room_id: int, damage: int, source: String)
signal hero_healed(hero_id: int, room_id: int, amount: int)
## VFX-only facts: the hero's archetype drives the RaidFx arc style, each
## monster's passive regen tick gets a green +N, and restored rooms get a sweep.
## None of them changes sim state.
signal hero_attacked(hero_id: int, room_id: int, def_id: String, is_boss: bool)
## VFX-only: a monster's landed attack drives its attack clip.
signal unit_attacked(unit_id: int, room_id: int, def_id: String)
## VFX-only: an in-room ranged shot. The controller resolves both token anchors
## and draws a projectile; the sim never reads the effect.
signal ranged_attacked(
	attacker_kind: String,
	attacker_id: int,
	room_id: int,
	target_kind: String,
	target_id: int,
	style_id: String
)
signal monster_regenerated(unit_id: int, room_id: int, amount: int)
signal monster_healed(unit_id: int, room_id: int, amount: int)
signal monsters_restored(room_ids: Array)
signal bounty_paid(amount: int, room_id: int, hero_id: int)
signal theft_taken(amount: int, room_id: int, hero_id: int)
signal lock_blocked(hero_id: int, room_id: int)
signal lock_picked(hero_id: int, room_id: int)
signal key_retrieved(hero_id: int, room_id: int)
signal raid_ended(summary: Dictionary)
signal run_ended(reason: String, summary: Dictionary)
