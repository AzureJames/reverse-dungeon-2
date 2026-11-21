class_name CorridorSpriteLayer
extends Node2D

## Spawns one reusable [CorridorSprite] per bought corridor so purchased links
## read as clearly as the starting L's tilemap-baked connectors. Starting links
## are skipped — their square tiles already live in `TileMapLayerTop`.
##
## Reconciles from `GameState.graph` each frame rather than wiring buy/sell/new-run
## signals: buys spawn, sales remove, and a fresh board clears the old sprites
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
		if not DungeonGraph.STARTING_CORRIDORS.has(edge):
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
		sprite.play_spawn()
		_sprites[edge] = sprite


func _clear() -> void:
	for sprite in _sprites.values():
		sprite.queue_free()
	_sprites.clear()
