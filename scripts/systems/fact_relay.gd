class_name FactRelay
extends RefCounted

## Pure state-change bridge from the live run/build/raid objects to [EventBus].
## It never reads or mutates game state; [GameState] keeps the handlers that do
## (placement counters, run end) and the direct emits it owns.

func connect_run(run: DungeonRun) -> void:
	if run == null:
		return
	run.gold_changed.connect(_on_gold_changed)


func connect_build(build: BuildSystem) -> void:
	if build == null:
		return
	build.room_unlocked.connect(_on_room_unlocked)
	build.corridor_bought.connect(_on_corridor_bought)
	build.corridor_sold.connect(_on_corridor_sold)
	build.lock_placed.connect(_on_lock_placed)
	build.purchase_made.connect(_on_purchase_made)
	build.purchase_refunded.connect(_on_purchase_refunded)
	build.monster_sold.connect(_on_monster_sold)
	build.trap_sold.connect(_on_trap_sold)


func connect_raid(raid: RaidSim) -> void:
	if raid == null:
		return
	raid.hero_downed.connect(_on_hero_downed)
	raid.unit_downed.connect(_on_unit_downed)
	raid.egg_destroyed.connect(_on_egg_destroyed)
	raid.ultimate_ready.connect(_on_ultimate_ready)
	raid.ultimate_circle_resolved.connect(_on_ultimate_circle_resolved)
	raid.ultimate_resolved.connect(_on_ultimate_resolved)
	raid.trap_activated.connect(_on_trap_activated)
	raid.trap_triggered.connect(_on_trap_triggered)
	raid.trap_revealed.connect(_on_trap_revealed)
	raid.unit_damaged.connect(_on_unit_damaged)
	raid.hero_damaged.connect(_on_hero_damaged)
	raid.hero_healed.connect(_on_hero_healed)
	raid.hero_attacked.connect(_on_hero_attacked)
	raid.unit_attacked.connect(_on_unit_attacked)
	raid.ranged_attacked.connect(_on_ranged_attacked)
	raid.monster_regenerated.connect(_on_monster_regenerated)
	raid.monster_healed.connect(_on_monster_healed)
	raid.bounty_paid.connect(_on_bounty_paid)
	raid.theft_taken.connect(_on_theft_taken)
	raid.lock_blocked.connect(_on_lock_blocked)
	raid.lock_picked.connect(_on_lock_picked)
	raid.key_retrieved.connect(_on_key_retrieved)


func _on_gold_changed(gold: int) -> void:
	EventBus.hoard_changed.emit(gold)


func _on_room_unlocked(room_id: int) -> void:
	EventBus.room_unlocked.emit(room_id)


func _on_corridor_bought(room_a: int, room_b: int, unlocked_room: int, cost: int) -> void:
	EventBus.corridor_bought.emit(room_a, room_b, unlocked_room, cost)


func _on_corridor_sold(room_a: int, room_b: int, refund: int) -> void:
	EventBus.corridor_sold.emit(room_a, room_b, refund)


func _on_lock_placed(room_a: int, room_b: int, key_room_id: int, cost: int) -> void:
	EventBus.lock_placed.emit(room_a, room_b, key_room_id, cost)


func _on_purchase_made(kind: String, room_id: int, cost: int) -> void:
	EventBus.purchase_made.emit(kind, room_id, cost)


func _on_purchase_refunded(kind: String, room_id: int, amount: int) -> void:
	EventBus.purchase_refunded.emit(kind, room_id, amount)


func _on_monster_sold(monster_id: int, room_id: int, refund: int) -> void:
	EventBus.monster_sold.emit(monster_id, room_id, refund)


func _on_trap_sold(room_id: int, refund: int) -> void:
	EventBus.trap_sold.emit(room_id, refund)


func _on_hero_downed(hero_id: int, room_id: int) -> void:
	EventBus.hero_downed.emit(hero_id, room_id)


func _on_unit_downed(unit_id: int, room_id: int) -> void:
	EventBus.unit_downed.emit(unit_id, room_id)


func _on_egg_destroyed(egg_id: int, room_id: int) -> void:
	EventBus.egg_destroyed.emit(egg_id, room_id)


func _on_ultimate_ready(room_id: int) -> void:
	EventBus.ultimate_ready.emit(room_id)


func _on_ultimate_circle_resolved(
	room_id: int, circle_band: String, circle_multiplier: float
) -> void:
	EventBus.ultimate_circle_resolved.emit(room_id, circle_band, circle_multiplier)


func _on_ultimate_resolved(room_id: int, band: String, damage: int) -> void:
	EventBus.ultimate_resolved.emit(room_id, band, damage)


func _on_trap_activated(room_id: int, trap_id: String) -> void:
	EventBus.trap_activated.emit(room_id, trap_id)


func _on_trap_triggered(
	room_id: int, trap_id: String, hero_id: int, damage: int
) -> void:
	EventBus.trap_triggered.emit(room_id, trap_id, hero_id, damage)


func _on_trap_revealed(room_id: int, trap_id: String, hero_id: int) -> void:
	EventBus.trap_revealed.emit(room_id, trap_id, hero_id)


func _on_hero_attacked(hero_id: int, room_id: int, def_id: String, is_boss: bool) -> void:
	EventBus.hero_attacked.emit(hero_id, room_id, def_id, is_boss)


func _on_unit_attacked(unit_id: int, room_id: int, def_id: String) -> void:
	EventBus.unit_attacked.emit(unit_id, room_id, def_id)


func _on_ranged_attacked(
	attacker_kind: String,
	attacker_id: int,
	room_id: int,
	target_kind: String,
	target_id: int,
	style_id: String
) -> void:
	EventBus.ranged_attacked.emit(
		attacker_kind, attacker_id, room_id, target_kind, target_id, style_id
	)


func _on_monster_regenerated(unit_id: int, room_id: int, amount: int) -> void:
	EventBus.monster_regenerated.emit(unit_id, room_id, amount)


func _on_monster_healed(unit_id: int, room_id: int, amount: int) -> void:
	EventBus.monster_healed.emit(unit_id, room_id, amount)


func _on_unit_damaged(unit_id: int, room_id: int, damage: int, source: String) -> void:
	EventBus.unit_damaged.emit(unit_id, room_id, damage, source)


func _on_hero_damaged(hero_id: int, room_id: int, damage: int, source: String) -> void:
	EventBus.hero_damaged.emit(hero_id, room_id, damage, source)


func _on_hero_healed(hero_id: int, room_id: int, amount: int) -> void:
	EventBus.hero_healed.emit(hero_id, room_id, amount)


func _on_bounty_paid(amount: int, room_id: int, hero_id: int) -> void:
	EventBus.bounty_paid.emit(amount, room_id, hero_id)


func _on_theft_taken(amount: int, room_id: int, hero_id: int) -> void:
	EventBus.theft_taken.emit(amount, room_id, hero_id)


func _on_lock_blocked(hero_id: int, room_id: int) -> void:
	EventBus.lock_blocked.emit(hero_id, room_id)


func _on_lock_picked(hero_id: int, room_id: int) -> void:
	EventBus.lock_picked.emit(hero_id, room_id)


func _on_key_retrieved(hero_id: int, room_id: int) -> void:
	EventBus.key_retrieved.emit(hero_id, room_id)
