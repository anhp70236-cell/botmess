extends Node
## Hệ thống quản lý Âm thanh độc lập (AudioManager):
## - Chuyển nhạc nền (Crossfade) mượt giữa 7 chủ đề: Main Menu, Forest, Cave, Combat, Boss, Victory, Game Over.
## - Hồ 12 kênh SFX đa âm chống phát chồng quá ngưỡng + kênh UI riêng biệt.

const MUSIC_TRACKS := {
	"main_menu": {"path": "res://assets/audio/music/main_menu.ogg", "loop": true},
	"forest": {"path": "res://assets/audio/music/forest.ogg", "loop": true},
	"forest_sanctuary": {"path": "res://assets/audio/music/forest_sanctuary.ogg", "loop": true},
	"cave": {"path": "res://assets/audio/music/cave.ogg", "loop": true},
	"cave_depths": {"path": "res://assets/audio/music/cave_depths.ogg", "loop": true},
	"combat": {"path": "res://assets/audio/music/combat.ogg", "loop": true},
	"boss": {"path": "res://assets/audio/music/boss.ogg", "loop": true},
	"victory": {"path": "res://assets/audio/music/victory.ogg", "loop": false},
	"game_over": {"path": "res://assets/audio/music/game_over.ogg", "loop": false},
}

const SFX_TRACKS := {
	"footstep": "res://assets/audio/sfx/footstep.ogg",
	"jump": "res://assets/audio/sfx/jump.ogg",
	"land": "res://assets/audio/sfx/land.ogg",
	"sword_swing_1": "res://assets/audio/sfx/sword_swing_1.ogg",
	"sword_swing_2": "res://assets/audio/sfx/sword_swing_2.ogg",
	"sword_swing_3": "res://assets/audio/sfx/sword_swing_3.ogg",
	"hit_impact": "res://assets/audio/sfx/hit_impact.ogg",
	"dodge": "res://assets/audio/sfx/dodge.ogg",
	"skill_1": "res://assets/audio/sfx/skill_1.wav",
	"skill_2": "res://assets/audio/sfx/skill_2.wav",
	"skill_3": "res://assets/audio/sfx/skill_3.wav",
	"player_hurt": "res://assets/audio/sfx/player_hurt.ogg",
	"monster_growl": "res://assets/audio/sfx/monster_growl.wav",
	"monster_attack": "res://assets/audio/sfx/monster_attack.ogg",
	"boss_intro": "res://assets/audio/sfx/boss_intro.wav",
	"boss_attack": "res://assets/audio/sfx/boss_attack.wav",
	"item_pickup": "res://assets/audio/sfx/item_pickup.ogg",
	"level_up": "res://assets/audio/sfx/level_up.wav",
	"portal_warp": "res://assets/audio/sfx/portal_warp.wav",
	"ui_click": "res://assets/audio/sfx/ui_click.ogg",
}

var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _using_a: bool = true
var _current_music_key: String = ""
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _ui_player: AudioStreamPlayer
var _sfx_cache: Dictionary = {}
var _last_play_msec: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_a = AudioStreamPlayer.new()
	_music_a.bus = &"Music"
	add_child(_music_a)

	_music_b = AudioStreamPlayer.new()
	_music_b.bus = &"Music"
	add_child(_music_b)

	for i in range(12):
		var sp := AudioStreamPlayer.new()
		sp.bus = &"SFX"
		add_child(sp)
		_sfx_pool.append(sp)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = &"UI"
	add_child(_ui_player)

	for k in SFX_TRACKS.keys():
		var p: String = SFX_TRACKS[k]
		if ResourceLoader.exists(p):
			_sfx_cache[k] = load(p) as AudioStream

func get_current_music_key() -> String:
	return _current_music_key

func play_music(track_key: String, fade_sec: float = 0.85) -> void:
	if track_key == _current_music_key:
		return
	if not MUSIC_TRACKS.has(track_key):
		return
	var spec: Dictionary = MUSIC_TRACKS[track_key]
	var path: String = spec["path"]
	if not ResourceLoader.exists(path):
		return

	var stream := load(path) as AudioStream
	if not stream:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = bool(spec["loop"])

	_current_music_key = track_key
	var incoming := _music_b if _using_a else _music_a
	var outgoing := _music_a if _using_a else _music_b
	_using_a = not _using_a

	incoming.stream = stream
	incoming.volume_db = -28.0
	incoming.play()

	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(incoming, "volume_db", 0.0, fade_sec)
	if outgoing.playing:
		tw.parallel().tween_property(outgoing, "volume_db", -36.0, fade_sec)
		tw.chain().tween_callback(outgoing.stop)

func play_sfx(sfx_key: String, target_bus: String = "SFX") -> void:
	var now := Time.get_ticks_msec()
	var prev := int(_last_play_msec.get(sfx_key, 0))
	if now - prev < 55: # Ngăn chồng âm chát tai khi nhiều va chạm cùng frame
		return
	_last_play_msec[sfx_key] = now

	var stream: AudioStream = _sfx_cache.get(sfx_key, null)
	if not stream:
		var p: String = SFX_TRACKS.get(sfx_key, "")
		if p != "" and ResourceLoader.exists(p):
			stream = load(p) as AudioStream
			_sfx_cache[sfx_key] = stream
	if not stream:
		return

	var player := _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	player.bus = StringName(target_bus) if AudioServer.get_bus_index(target_bus) >= 0 else &"SFX"
	player.stream = stream
	player.pitch_scale = randf_range(0.94, 1.06)
	player.play()

func play_ui(sfx_key: String = "ui_click") -> void:
	var stream: AudioStream = _sfx_cache.get(sfx_key, null)
	if stream and _ui_player:
		_ui_player.stream = stream
		_ui_player.play()

func set_bus_linear_volume(bus_name: String, linear_val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear_val, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, clamped <= 0.01)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.001)))
