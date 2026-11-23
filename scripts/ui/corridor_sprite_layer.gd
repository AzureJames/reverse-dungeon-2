class_name CorridorSpriteLayer
extends Node2D

## Spawns one reusable [CorridorSprite] per corridor in `GameState.graph`,
## including the five free starting links. The starting L's tilemap-baked art is
## gone, so its sprites are drawn without the gold purchase streak; bought links
## keep the streak.
##
## Reconciles from `GameState.graph` each frame rather than wiring buy/sell/new-run
## signals: buys spawn, sales remove, and a fresh board replaces the old sprites
## with no extra state to keep in sync. Presentation-only (§13 PLAN.md).

const SPRITE_SCENE: PackedScene = preload("res://scenes/corridor_sprite.tscn")

var _sprites: Dictionary = {}


func _process(_delta: float) -> void:
	var graph: DungeonGraph = GameState.graph if GameState != null else null
	if graph == null:
		_clear()
		return
	var live: Dictionary = {}
	for edge in graph.corridors:
		live[edge] = true
	for edge_key in _sprites.keys():
		if not live.has(edge_key):
			var stale = _sprites[edge_key]
			_sprites.erase(edge_key)
			stale.queue_free()
	for edge in live:
		if _sprites.has(edge):
			continue
		var sprite = SPRITE_SCENE.instantiate()
		if sprite == null:
			continue
		add_child(sprite)
		sprite.configure(edge, graph)
		var is_purchase: bool = not DungeonGraph.STARTING_CORRIDORS.has(edge)
		sprite.play_spawn(is_purchase)
		_sprites[edge] = sprite


func _clear() -> void:
	for sprite in _sprites.values():
		sprite.queue_free()
	_sprites.clear()
