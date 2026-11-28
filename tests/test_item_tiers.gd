extends TestBase

## Master item tier acceptance check: the ATK / attack-interval / max-HP items
## each ship a stronger copy at exactly twice the price and twice the stat
## swing, with the same equip rules, store cards, and CC0 icons.
## Run: godot --headless --path . --script res://tests/test_item_tiers.gd

const TIERS: Array[Dictionary] = [
	{"base": "whetstone", "master": "master_whetstone", "price": 60,
		"effect": "attack_mult", "base_value": 1.25, "value": 1.5},
	{"base": "quickening_charm", "master": "master_quickening_charm", "price": 90,
		"effect": "attack_interval_mult", "base_value": 0.8, "value": 0.6},
	{"base": "vitality_totem", "master": "master_vitality_totem", "price": 70,
		"effect": "max_hp_mult", "base_value": 1.25, "value": 1.5},
]


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(31)
	var state = boot.get("state")
	var data = boot.get("data")
	var dungeon: Node = boot.get("dungeon")
	var hud = boot.get("hud")
	if state == null or data == null or dungeon == null or hud == null:
		_finish()
		return
	dungeon.set_process(false)

	var defs: Dictionary = data.get_item_defs()
	for row in TIERS:
		var base_id: String = str(row["base"])
		var master_id: String = str(row["master"])
		var base: ItemDef = defs.get(base_id, null) as ItemDef
		var master: ItemDef = defs.get(master_id, null) as ItemDef
		_check(base != null and master != null, "%s and %s load from items.json" % [base_id, master_id])
		if base == null or master == null:
			continue
		_check(master.price == int(row["price"]), "%s costs %dg" % [master_id, int(row["price"])])
		_check(master.price == base.price * 2, "%s is exactly twice the base price" % master_id)
		_check(master.effect == base.effect and master.effect == str(row["effect"]), "%s reuses the base effect" % master_id)
		_check(TestHelpers.approx(master.value, float(row["value"]), 0.001), "%s carries the stronger value" % master_id)
		var base_bonus: float = absf(base.value - 1.0)
		var master_bonus: float = absf(master.value - 1.0)
		_check(TestHelpers.approx(master_bonus, base_bonus * 2.0, 0.001), "%s doubles the stat swing" % master_id)
		var card: Button = hud.item_buttons.get(master_id, null)
		_check(card != null, "the Items tab carries a %s card" % master_id)
		if card != null:
			var price: Label = card.get_node_or_null("Price")
			_check(price != null and price.text == "%dg" % int(row["price"]), "%s card shows its price" % master_id)
			var name_label: Label = card.get_node_or_null("Name")
			if name_label != null:
				# Long master names ellipsize inside the icon-free column; the
				# full name stays in the Label text and the card tooltip.
				_check(
					name_label.text_overrun_behavior == hud.TEXT_TRIM_ELLIPSIS
					and name_label.get_rect().size.x <= hud.STOCK_ICON_NAME_WIDTH + 0.5,
					"%s name stays inside the card column" % master_id
				)
				_check(
					card.tooltip_text.begins_with(name_label.text),
					"%s keeps its full name in the card tooltip" % master_id
				)
			var icon: TextureRect = card.get_node_or_null("Icon")
			_check(icon != null and icon.texture != null, "%s card carries a CC0 icon" % master_id)

	# Equip each master copy on a different placed monster and check the real
	# stat change through the normal BuildSystem purchase path.
	state.run.earn(500)
	_check(state.build.place_monster(1, "skeleton"), "a skeleton is placed for the ATK copy")
	_check(state.build.place_monster(2, "slime"), "a slime is placed for the interval copy")
	_check(state.build.place_monster(5, "bat"), "a bat is placed for the HP copy")
	var skeleton: MonsterState = state.graph.get_room(1).monsters[0]
	var slime: MonsterState = state.graph.get_room(2).monsters[0]
	var bat: MonsterState = state.graph.get_room(5).monsters[0]

	var atk_before: int = skeleton.attack
	var gold_before: int = state.run.gold
	_check(state.build.buy_item(skeleton.instance_id, "master_whetstone"), "the master whetstone buys and equips")
	_check(state.run.gold == gold_before - 60, "the master whetstone charges 60g")
	_check(skeleton.attack == maxi(1, roundi(float(atk_before) * 1.5)), "the holder gains +50% ATK")
	_check(skeleton.item_id == "master_whetstone", "the item id rides on the holder")

	var interval_before: float = slime.attack_interval_s
	gold_before = state.run.gold
	_check(state.build.buy_item(slime.instance_id, "master_quickening_charm"), "the master charm buys and equips")
	_check(state.run.gold == gold_before - 90, "the master charm charges 90g")
	_check(TestHelpers.approx(slime.attack_interval_s, maxf(0.1, interval_before * 0.6), 0.001), "attack interval drops 40%")

	var hp_before: int = bat.max_hp
	var hp_bonus: int = maxi(1, roundi(float(hp_before) * 0.5))
	gold_before = state.run.gold
	_check(state.build.buy_item(bat.instance_id, "master_vitality_totem"), "the master totem buys and equips")
	_check(state.run.gold == gold_before - 70, "the master totem charges 70g")
	_check(bat.max_hp == hp_before + hp_bonus and bat.hp == bat.max_hp, "max HP rises 50% and current HP follows")

	gold_before = state.run.gold
	_check(not state.build.buy_item(skeleton.instance_id, "master_vitality_totem"), "a second master item is still refused")
	_check(state.run.gold == gold_before, "the refused second item spends nothing")

	_finish("Master item tier checks passed (2x price, 2x swing, cards/icons, normal equip flow).")
