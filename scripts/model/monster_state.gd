class_name MonsterState
extends RefCounted

## One monster placed in a room during BUILD (§5, §13 PLAN.md).
##
## Monsters are stationary guards by default. Bat-style roamers leave their lair
## during a raid and fly a random path through corridor-linked unlocked rooms;
## they fight in whichever room they currently occupy. A beaten monster is
## downed, not deleted; the next build phase restores every monster to full HP.
## Attack
## cooldowns are tick counters owned by [RaidSim], so model code stays
## independent of the sim clock.

enum State { ALIVE, DOWNED }

const SPEED_TILES: Dictionary = {"slow": 2.0, "med": 3.0, "fast": 4.5}

var instance_id: int = 0
var def_id: String = ""
var display_name: String = ""
var role: String = ""
var max_hp: int = 0
var hp: int = 0
var attack: int = 0
var attack_interval_s: float = 1.0
var cost: int = 0
var trait_text: String = ""
var splits_when_alone: bool = false
var roams_between_rooms: bool = false
var home_room_id: int = -1
var speed: String = "med"
var speed_tiles: float = 3.0
var room_id: int = -1
## Passive self-heal in HP/second (§5). The raid sim applies one second's worth
## on each 30-tick boundary; thousandths carry across seconds so 0.5 HP/s heals
## 1 HP every two seconds.
var regen: float = 1.0
var regen_milli_per_second: int = 0
var regen_milli_accumulator: int = 0
## Weak ult (Slime/Bat/Goblin/Skeleton/Spider): bar only, no circle phase (§10 PLAN.md).
var single_ult: bool = false
## Innate lure from the roster row (Mimic). Uses the same routing weight as the
## hero-bait item and needs no equipment; lives only as long as this monster does.
var draws_heroes: bool = false
## Raid-transient: whether this innate lure is active for the current raid.
## Rolled at raid start (1 mimic = chance, 4 = guaranteed). Defaults true so
## direct pathfinder/tests keep working when no raid roll was made.
var lure_active: bool = true
## Ranged attackers strike anywhere in their room; melee attackers must be close.
var ranged: bool = false
## Optional visual nudge: lowers the in-room HP bar by this many pixels.
var hp_bar_offset_y: float = 0.0
## Base combat fields (§16.2): armor is a 0-100 percent reduction and `pierce`
## ignores it. Both copy from [MonsterDef] and always apply; the `base_*` copies
## let an optional module override restore them between raids.
var armor: int = 0
var pierce: bool = false
var base_armor: int = 0
var base_pierce: bool = false
var item_id: String = ""
## Effect id copied from [ItemDef] so routing can read the bait flag without a
## data lookup. Empty when no item is equipped.
var item_effect: String = ""
var item_effects: Array[Dictionary] = []
var state: int = State.ALIVE
var attack_cooldown_ticks: int = 0

## Roaming state owned by [RaidSim]. [member position_px] is the visual point;
## [member roam_target_room] is -1 while settled in [member room_id].
var position_px: Vector2 = Vector2.ZERO
var roam_target_room: int = -1
var roam_last_room: int = -1
var roam_pause_ticks: int = 0


func _init(def: MonsterDef, p_room_id: int, p_instance_id: int) -> void:
	instance_id = p_instance_id
	room_id = p_room_id
	home_room_id = p_room_id
	if def == null:
		push_error("MonsterState: missing MonsterDef.")
		state = State.DOWNED
		return
	def_id = def.id
	display_name = def.display_name
	role = def.role
	max_hp = def.max_hp
	hp = def.max_hp
	attack = def.attack
	attack_interval_s = def.attack_interval_s
	cost = def.cost
	trait_text = def.trait_text
	armor = clampi(def.armor, 0, 100)
	pierce = def.pierce
	base_armor = armor
	base_pierce = pierce
	splits_when_alone = def.splits_when_alone
	roams_between_rooms = def.roams_between_rooms
	speed = def.speed
	speed_tiles = float(SPEED_TILES.get(speed, 3.0))
	regen = maxf(0.0, def.regen)
	regen_milli_per_second = roundi(regen * 1000.0)
	single_ult = def.single_ult
	draws_heroes = def.draws_heroes
	ranged = def.ranged
	hp_bar_offset_y = maxf(0.0, def.hp_bar_offset_y)


func is_alive() -> bool:
	return state == State.ALIVE and hp > 0


## Shaman swap a regular attack for a flat room heal when a non-shaman monster
## ally shares their room (§5). Mirrors the cleric's hero-side rule.
func is_shaman() -> bool:
	return def_id == "shaman"


## Applies healing and returns the HP actually restored, capped at max HP.
## Downed monsters never heal; this mirrors [method take_damage]'s guard.
func apply_heal(amount: int) -> int:
	if not is_alive() or amount <= 0:
		return 0
	var before: int = hp
	hp = mini(max_hp, hp + amount)
	return hp - before


## BUILD sell value (§5): 50% of the roster price, rounded down, 1g floor.
## Equipped items are not refunded; the monster carries only its own roster cost.
func sell_refund() -> int:
	return EconomyRules.sell_refund(cost)


func is_roaming() -> bool:
	return roams_between_rooms and roam_target_room >= 0


func has_item_effect(effect: String) -> bool:
	for entry in item_effects:
		if str(entry.get("effect", "")) == effect:
			return true
	return item_effect == effect


func get_item_effect_value(effect: String, default_value: float = 0.0) -> float:
	for entry in item_effects:
		if str(entry.get("effect", "")) == effect:
			return float(entry.get("value", default_value))
	return default_value


## True when the room should read as a lure for routing (§8, §10): an innate
## Mimic draw or the hero-bait item. Both use the same A* weight; a lure only
## matters while the holder is alive (and settled, for roaming monsters).
func is_baited() -> bool:
	return (draws_heroes and lure_active) or has_item_effect(ItemDef.EFFECT_HERO_BAIT)


## Equips one item. One item per monster; effects are applied to the current
## statline. Multi-effect (cursed) items apply in order.
func equip_item(def: ItemDef) -> bool:
	if def == null or not item_id.is_empty():
		return false
	item_id = def.id
	item_effect = def.effect
	item_effects = def.effects.duplicate(true)
	for entry in item_effects:
		_apply_item_effect(str(entry.get("effect", "")), float(entry.get("value", 0.0)))
	return true


func _apply_item_effect(effect: String, value: float) -> void:
	match effect:
		ItemDef.EFFECT_ATTACK_MULT:
			attack = maxi(1, roundi(float(attack) * value))
		ItemDef.EFFECT_INTERVAL_MULT:
			attack_interval_s = maxf(0.1, attack_interval_s * value)
		ItemDef.EFFECT_MAX_HP_MULT:
			var old_max: int = max_hp
			max_hp = maxi(1, roundi(float(old_max) * value))
			hp = clampi(hp + max_hp - old_max, 1, max_hp)
		ItemDef.EFFECT_REGEN_FLAT:
			regen = maxf(0.0, regen + value)
			regen_milli_per_second = roundi(regen * 1000.0)
		ItemDef.EFFECT_REGEN_MULT:
			regen = maxf(0.0, regen * value)
			regen_milli_per_second = roundi(regen * 1000.0)
		_:
			# Flag effects (combat_lure, hero_bait, lifesteal, aoe_basic, double_ult)
			# are read by has_item_effect()/get_item_effect_value() at runtime.
			pass


## Removes the equipped item and restores base stats. One item max means the
## monster def's base statline is the correct unequipped state.
func unequip_item(item_def: ItemDef, monster_def: MonsterDef) -> bool:
	if item_def == null or monster_def == null or item_id.is_empty():
		return false
	if item_id != item_def.id:
		return false
	var old_max_hp: int = max_hp
	attack = monster_def.attack
	attack_interval_s = monster_def.attack_interval_s
	regen = maxf(0.0, monster_def.regen)
	regen_milli_per_second = roundi(regen * 1000.0)
	max_hp = monster_def.max_hp
	if is_alive():
		# Preserve the wound ratio so cursed -HP items do not turn into a full
		# heal when unequipped, and grown pools shrink back proportionally.
		hp = clampi(
			roundi(float(hp) / float(maxi(1, old_max_hp)) * float(max_hp)), 1, max_hp
		)
	else:
		hp = 0
	item_id = ""
	item_effect = ""
	item_effects.clear()
	return true


## Applies damage and returns true when this hit downs the monster.
func take_damage(amount: int) -> bool:
	if not is_alive() or amount <= 0:
		return false
	hp = maxi(0, hp - amount)
	if hp > 0:
		return false
	state = State.DOWNED
	return true


## Applies one second of passive regeneration and returns the HP restored.
## Fractional regen is banked in thousandths; a full-health or downed monster
## never heals. Called by [RaidSim] once per second.
func apply_regen_second() -> int:
	if not is_alive() or max_hp <= 0 or regen_milli_per_second <= 0:
		return 0
	if hp >= max_hp:
		regen_milli_accumulator = 0
		return 0
	regen_milli_accumulator += regen_milli_per_second
	var whole_hp: int = floori(float(regen_milli_accumulator) / 1000.0)
	if whole_hp <= 0:
		return 0
	regen_milli_accumulator -= whole_hp * 1000
	var before: int = hp
	hp = mini(max_hp, hp + whole_hp)
	if hp >= max_hp:
		regen_milli_accumulator = 0
	return hp - before


## Clears the fractional bank when a raid starts.
func begin_raid() -> void:
	attack_cooldown_ticks = 0
	regen_milli_accumulator = 0


## Restores a monster to full HP at the start of the next build phase (§5).
func restore() -> void:
	state = State.ALIVE
	hp = max_hp
	attack_cooldown_ticks = 0
	regen_milli_accumulator = 0
	roam_target_room = -1
	roam_last_room = -1
	roam_pause_ticks = 0
	# BUILD draws the normal token row; the sim stamps combat points at the next
	# raid start. Clearing here keeps a stepped defender from lingering off-slot.
	position_px = Vector2.ZERO
