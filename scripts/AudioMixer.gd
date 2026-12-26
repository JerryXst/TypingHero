extends Node

## SFX asset loading, variant rotation, category routing, and bounded playback pool.
const SFX_DIR := "res://assets/sfx/"
const PLAYER_POOL := 12
const SOUND_NAMES := [
	"key", "backspace", "hit", "miss", "boom", "combo_up", "leak",
	"wpn_pistol", "wpn_rifle", "wpn_smg", "wpn_shotgun", "wpn_sniper", "wpn_laser", "wpn_rocket", "wpn_grenade",
	"skill_shield", "skill_heal", "skill_speed", "skill_power", "skill_ice", "skill_flame",
	"enemy_scout", "enemy_standard", "enemy_tank", "enemy_boss",
]

var players: Array[AudioStreamPlayer] = []
var streams: Dictionary = {}
var stream_variants: Dictionary = {}
var variant_cursor: Dictionary = {}
var last_played_ms: Dictionary = {}
var next_player := 0


func initialize() -> void:
	for i in range(PLAYER_POOL):
		var player := AudioStreamPlayer.new()
		player.bus = "UI"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		players.append(player)
	for name_value in SOUND_NAMES:
		var key := String(name_value)
		var path := SFX_DIR + key + ".wav"
		if not ResourceLoader.exists(path):
			push_warning("AudioMixer: 缺少音效 " + path)
			continue
		streams[key] = load(path)
		var variants: Array[AudioStream] = [streams[key]]
		for variant in range(1, 5):
			var variant_path := SFX_DIR + key + "_v%d.wav" % variant
			if ResourceLoader.exists(variant_path):
				var stream: AudioStream = load(variant_path)
				streams[key + "_v%d" % variant] = stream
				variants.append(stream)
		if variants.size() > 1:
			stream_variants[key] = variants


func play(sfx: String, pitch: float, volume_db: float, master_db: float) -> void:
	if not streams.has(sfx) or players.is_empty():
		return
	var now := Time.get_ticks_msec()
	var cooldown := 24 if sfx.begins_with("wpn_") else (18 if sfx == "key" else (42 if sfx.begins_with("enemy_") else 0))
	if cooldown > 0 and now - int(last_played_ms.get(sfx, -1000)) < cooldown:
		return
	last_played_ms[sfx] = now
	var player := players[next_player]
	next_player = (next_player + 1) % players.size()
	if stream_variants.has(sfx):
		var variants: Array = stream_variants[sfx]
		var cursor := int(variant_cursor.get(sfx, 0))
		player.stream = variants[cursor]
		variant_cursor[sfx] = (cursor + 1) % variants.size()
	else:
		player.stream = streams[sfx]
	player.bus = _bus_for(sfx)
	player.pitch_scale = clampf(pitch, 0.5, 2.0)
	player.volume_db = volume_db + master_db
	player.play()


func _bus_for(sfx: String) -> String:
	if sfx in ["key", "backspace", "miss", "hit", "combo_up"]:
		return "Typing"
	if sfx.begins_with("wpn_"):
		return "Weapons"
	if sfx in ["boom", "leak"] or sfx.begins_with("enemy_"):
		return "Impacts"
	return "UI"
