extends TestBase

## Presentation-only regression cover for the egg-only Dragon Whelp's combat
## cue: the sound assets resolve, the controller's attack-cue table plays one,
## and a live raid's `unit_attacked` fact carries `dragon_whelp` all the way
## through the FactRelay/EventBus/controller wiring. Headless tests never assert
## audible output, only that a valid stream reached a Sound pool player.

const DRAGON_CUE_PATHS: Array[String] = [
	"res://rpg_sound_pack/RPG Sound Pack/NPC/beetle/bite-small3.wav",
	"res://rpg_sound_pack/RPG Sound Pack/NPC/gutteral beast/mnstr3.wav",
	"res://rpg_sound_pack/RPG Sound Pack/misc/burp.wav",
]
const RAID_GUARD_TICKS: int = 600


func _run() -> void:
	var booted: Dictionary = await boot_dungeon(17)
	var state: Node = booted.get("state", null)
	var data: Node = booted.get("data", null)
	var dungeon: Node = booted.get("dungeon", null)
	var sound: Node = root.get_node_or_null("Sound")
	_check(state != null and data != null and dungeon != null, "dungeon booted")
	_check(sound != null, "Sound autoload exists")
	if state == null or data == null or dungeon == null or sound == null:
		_finish("Dragon Whelp combat sound checks could not start.")
		return

	for path in DRAGON_CUE_PATHS:
		_check(ResourceLoader.exists(path), "Dragon Whelp cue asset exists: %s" % path)
		var stream: Resource = load(path)
		_check(stream is AudioStream, "Dragon Whelp cue asset is an AudioStream: %s" % path)

	# Direct cue call: whichever variant the random pick chooses must resolve to
	# a real stream and actually start on a Sound pool player.
	sound.stop_all()
	dungeon._play_attack_sfx_for("dragon_whelp")
	var heard_path: String = ""
	for player in sound._players:
		if player.playing and player.stream != null:
			heard_path = player.stream.resource_path
			break
	_check(
		DRAGON_CUE_PATHS.has(heard_path),
		"Dragon Whelp attack cue starts a valid Dragon Whelp sound (heard '%s')" % heard_path
	)

	# Live raid: egg-only monsters only reach play via hatching/deploy, which
	# keeps the MonsterDef id, so stage the hatched body directly and verify the
	# raid fact + controller cue end to end.
	sound.stop_all()
	var def = data.get_monster_def("dragon_whelp")
	var room = state.graph.get_room(1)
	var monster := MonsterState.new(def, 1, 9001)
	monster.position_px = state.graph.room_center_px(1)
	monster.home_room_id = 1
	room.monsters.append(monster)

	var observed: Dictionary = {"events": 0, "cue_heard": false}
	var bus: Node = root.get_node("EventBus")
	bus.unit_attacked.connect(func(_unit_id: int, _room_id: int, def_id: String) -> void:
		if def_id != "dragon_whelp":
			return
		observed["events"] = int(observed["events"]) + 1
		for player in sound._players:
			if (
				player.playing
				and player.stream != null
				and DRAGON_CUE_PATHS.has(player.stream.resource_path)
			):
				observed["cue_heard"] = true
				break
	)
	_check(state.start_raid(), "a raid with a Dragon Whelp starts")
	if state.phase != state.Phase.RAID or state.raid == null:
		_finish("Dragon Whelp raid did not start.")
		return
	var guard: int = 0
	while state.phase == state.Phase.RAID and int(observed["events"]) == 0 and guard < RAID_GUARD_TICKS:
		state.raid.step()
		guard += 1
	_check(
		int(observed["events"]) > 0,
		"a live Dragon Whelp attack emits unit_attacked with its def_id"
	)
	_check(
		bool(observed["cue_heard"]),
		"a live Dragon Whelp attack plays its combat sound through the controller"
	)
	_finish("Dragon Whelp combat sounds OK")
