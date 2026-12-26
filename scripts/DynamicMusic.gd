extends Node

## Owns the looping soundtrack and its combo-synchronized arrangement layers.
const BGM_DIR := "res://assets/bgm/"
const BGM_TRACKS := ["menu", "main", "boss", "sentence", "victory", "retry", "drums", "lead"]
const BGM_VOLUME_DB := -15.0
const BGM_MUTE_DB := -60.0

var players: Dictionary = {}
var current_track := ""
var enabled := true
var combo_tier := 0


func initialize() -> void:
	for value in BGM_TRACKS:
		var track := String(value)
		var path := BGM_DIR + "bgm_" + track + ".wav"
		if not ResourceLoader.exists(path):
			push_warning("DynamicMusic: 缺少背景音乐 " + path)
			continue
		var stream = load(path)
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			var bytes_per_frame := 4 if stream.stereo else 2
			stream.loop_end = int(stream.data.size() / bytes_per_frame) - 1
		var player := AudioStreamPlayer.new()
		player.name = "Bgm_" + track
		player.stream = stream
		player.bus = "Music"
		player.volume_db = BGM_MUTE_DB
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		players[track] = player


func play_track(track: String, fade: float = 0.6) -> void:
	if not enabled:
		current_track = track
		return
	if track == current_track:
		return
	current_track = track
	for value in players.keys():
		var key := String(value)
		var player: AudioStreamPlayer = players[key]
		var wanted := key == track
		if key in ["drums", "lead"]:
			wanted = track == "main" and combo_tier >= (2 if key == "drums" else 3)
		if wanted:
			if not player.playing:
				player.volume_db = BGM_MUTE_DB
				player.play()
			_fade(player, BGM_VOLUME_DB, fade)
		elif player.playing:
			_fade(player, BGM_MUTE_DB, fade, true)


func set_combo_intensity(combo: int) -> void:
	combo_tier = 4 if combo >= 20 else (3 if combo >= 10 else (2 if combo >= 5 else (1 if combo >= 3 else 0)))
	_sync_layers()


func is_playing(track: String) -> bool:
	var player: AudioStreamPlayer = players.get(track)
	return player != null and player.playing and current_track == track


func reset() -> void:
	combo_tier = 0
	for value in players.values():
		var player: AudioStreamPlayer = value
		player.stop()
		player.volume_db = BGM_MUTE_DB
	current_track = ""


func _sync_layers() -> void:
	var base: AudioStreamPlayer = players.get("main")
	var position := base.get_playback_position() if base != null and base.playing else 0.0
	for track in ["drums", "lead"]:
		var player: AudioStreamPlayer = players.get(track)
		if player == null:
			continue
		var active := current_track == "main" and combo_tier >= (2 if track == "drums" else 3)
		if active and not player.playing:
			player.volume_db = BGM_MUTE_DB
			player.play(position)
		_fade(player, BGM_VOLUME_DB - 5.0 if active else BGM_MUTE_DB, 0.7, not active)


func _fade(player: AudioStreamPlayer, target_db: float, duration: float, stop_after: bool = false) -> void:
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(player, "volume_db", target_db, maxf(duration, 0.01))
	if stop_after:
		tween.tween_callback(player.stop)
