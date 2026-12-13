extends Node2D

## View-only coin pile in the Hoard room. Three stacks of `I_GoldCoin` sprites
## grow and shrink with the live gold total so the loot room visibly mirrors the
## Hoard, the same pool the top-left plate and the health bar read.
##
## Counting rule: one coin per 10g up to 100g, then one extra coin per 100g past
## that, capped at 30 sprites across the three stacks. No build, economy, raid,
## or loss rule reads this node (VFX_TODOS.md).

## CC0 icon set already bundled for the sidebar; reused here as the coin token.
const COIN_TEXTURE: Texture2D = preload("res://496_RPG_icons_cc0/I_GoldCoin.png")
const STACK_COUNT: int = 3
## Round-robin across the three stacks, so a full pile is ten coins high each.
const MAX_COINS: int = 30
const COIN_SCALE: float = 0.5
## Vertical overlap between coins so a stack reads as loose loot, not a bar.
const COIN_STEP_PX: float = 5.0
const STACK_SPACING_PX: float = 34.0
## Base points sit in the front half of the Hoard room, on top of the chest art.
const STACK_BASE_OFFSET: Vector2 = Vector2(-6.0, 36.0)
const COIN_SWAY_PX: float = 1.5
const COIN_POP_SECONDS: float = 0.18

var _stack_origins: Array[Vector2] = []
var _coins: Array[Sprite2D] = []
## Cached count so the pile only touches sprites when the gold tier changes.
var _shown: int = -1


## Pure readout rule: 10g per coin through 100g, then each 100g past that adds a
## coin, capped at [constant MAX_COINS].
static func coins_for_gold(gold: int) -> int:
	var value: int = maxi(gold, 0)
	var coins: int = mini(value / 10, 10)
	if value > 100:
		coins += (value - 100) / 100
	return mini(coins, MAX_COINS)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layout_stacks()
	for index in MAX_COINS:
		var coin := Sprite2D.new()
		coin.texture = COIN_TEXTURE
		coin.scale = Vector2(COIN_SCALE, COIN_SCALE)
		coin.visible = false
		coin.set_meta("loot_coin", true)
		var stack: int = index % STACK_COUNT
		var row: int = index / STACK_COUNT
		var sway: float = FxMath.particle_seed(index) * 2.0 - 1.0
		coin.position = _stack_origins[stack] + Vector2(
			sway * COIN_SWAY_PX, -float(row) * COIN_STEP_PX
		)
		add_child(coin)
		_coins.append(coin)
	_apply_gold(_current_gold(), false)


func _process(_delta: float) -> void:
	_apply_gold(_current_gold(), true)


## Coins currently visible; headless checks read this instead of sprite nodes.
func shown_coins() -> int:
	return maxi(_shown, 0)


func _current_gold() -> int:
	return GameState.run.gold if GameState != null and GameState.run != null else 0


func _layout_stacks() -> void:
	var graph: DungeonGraph = GameState.graph if GameState != null else null
	var center: Vector2 = Vector2.ZERO
	if graph != null:
		center = graph.room_center_px(DungeonGraph.HOARD_ID)
	var middle: float = float(STACK_COUNT - 1) * 0.5
	for stack in STACK_COUNT:
		var offset_x: float = (float(stack) - middle) * STACK_SPACING_PX
		_stack_origins.append(center + STACK_BASE_OFFSET + Vector2(offset_x, 0.0))


## Shows the first N coins and hides the rest. Adds pop in with a short overshoot
## so a theft visibly empties a row and a bounty visibly refills it.
func _apply_gold(gold: int, animate: bool) -> void:
	var count: int = coins_for_gold(gold)
	if count == _shown:
		return
	var grew: bool = _shown >= 0 and count > _shown
	for index in _coins.size():
		var coin: Sprite2D = _coins[index]
		var show: bool = index < count
		if coin.visible == show:
			continue
		coin.visible = show
		if show and animate and grew:
			coin.scale = Vector2.ZERO
			create_tween().tween_property(
				coin, "scale", Vector2(COIN_SCALE, COIN_SCALE), COIN_POP_SECONDS
			).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shown = count
