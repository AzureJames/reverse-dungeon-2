extends Node

## Small presentation-only sound helper. Other scripts call this autoload to play
## one-shot sounds without managing AudioStreamPlayer nodes themselves.
##
## Usage:
##   Sound.play("res://rpg_sound_pack/RPG Sound Pack/interface/interface1.wav")
##   Sound.play(preloaded_stream, -6.0, 1.1)

const DEFAULT_POOL_SIZE: int = 8

var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _stream_cache: Dictionary = {}


func _ready() -> void:
	_ensure_pool(DEFAULT_POOL_SIZE)


## Plays a sound by resource path or AudioStream. Returns the player used, or
## null when the sound cannot be resolved.
func play(sound: Variant, volume_db: float = 0.0, pitch_scale: float = 1.0, bus: StringName = &"Master") -> AudioStreamPlayer:
	var stream: AudioStream = _resolve_stream(sound)
	if stream == null:
		return null
	var player: AudioStreamPlayer = _next_available_player()
	player.stop()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.bus = bus
	player.play()
	return player


## Stops every pooled player. Useful for scene-wide resets; normal one-shots do
## not need to call this.
func stop_all() -> void:
	for player in _players:
		if is_instance_valid(player):
			player.stop()


func _ensure_pool(size: int) -> void:
	while _players.size() < size:
		var player := AudioStreamPlayer.new()
		player.name = "SoundPlayer%d" % _players.size()
		add_child(player)
		_players.append(player)


func _next_available_player() -> AudioStreamPlayer:
	_ensure_pool(DEFAULT_POOL_SIZE)
	for i in _players.size():
		var index: int = (_next_player + i) % _players.size()
		var player: AudioStreamPlayer = _players[index]
		if not player.playing:
			_next_player = (index + 1) % _players.size()
			return player
	var player: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	return player


func _resolve_stream(sound: Variant) -> AudioStream:
	if sound is AudioStream:
		return sound
	if sound is String or sound is StringName:
		var path: String = String(sound)
		if path.is_empty():
			return null
		if _stream_cache.has(path):
			var cached: Variant = _stream_cache[path]
			return cached as AudioStream
		if not ResourceLoader.exists(path):
			push_warning("Sound: missing audio resource '%s'" % path)
			_stream_cache[path] = null
			return null
		var loaded: Resource = load(path)
		if loaded is AudioStream:
			_stream_cache[path] = loaded
			return loaded
		push_warning("Sound: resource is not an AudioStream '%s'" % path)
		_stream_cache[path] = null
		return null
	return null
