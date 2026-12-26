extends Node

const DynamicMusicScript = preload("res://scripts/DynamicMusic.gd")
const AudioMixerScript = preload("res://scripts/AudioMixer.gd")
const VisualEffectsScript = preload("res://scripts/VisualEffects.gd")

## 「手感」集中管理：顿帧、屏幕震动、音效。
## 打击感是打字游戏里最值钱的东西——敲对一个词必须有明确的回报。

const HITSTOP_TIME := 0.055

# ---------------------------------------------------------------- 音效
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _stream_variants: Dictionary = {}
## 键音可能吵，做成可关（设置里留 switch 用）
var key_sound_enabled := true
var master_volume_db := -8.0

# ---------------------------------------------------------------- 背景音乐
const AUDIO_BUSES := ["Music", "Typing", "Weapons", "Impacts", "UI"]
var _bgm_players: Dictionary = {}
## 当前在放的曲子
var current_bgm: String = ""
var bgm_enabled := true
var music_volume := 0.78
var sfx_volume := 0.82
var effect_quality := 2
var reduced_motion := false
var _settings := ConfigFile.new()
var _music: Node
var _mixer: Node
var _visual: Node
var _shake_strength: float:
	get:
		return _visual.shake_strength if _visual != null else 0.0
var _hitstop_active: bool:
	get:
		return _visual.hitstop_active if _visual != null else false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	_load_audio_settings()
	_mixer = AudioMixerScript.new()
	_mixer.name = "AudioMixer"
	add_child(_mixer)
	_mixer.initialize()
	_players = _mixer.players
	_streams = _mixer.streams
	_stream_variants = _mixer.stream_variants
	_music = DynamicMusicScript.new()
	_music.name = "DynamicMusic"
	add_child(_music)
	_music.initialize()
	_bgm_players = _music.players
	_visual = VisualEffectsScript.new()
	_visual.name = "VisualEffects"
	add_child(_visual)
	_visual.set_quality(effect_quality)
	_visual.set_reduced_motion(reduced_motion)


func _load_audio_settings() -> void:
	if _settings.load("user://audio_settings.cfg") == OK:
		music_volume = float(_settings.get_value("audio", "music", music_volume))
		sfx_volume = float(_settings.get_value("audio", "sfx", sfx_volume))
		effect_quality = clampi(int(_settings.get_value("visual", "quality", effect_quality)), 0, 2)
		reduced_motion = bool(_settings.get_value("visual", "reduced_motion", reduced_motion))
	_apply_audio_volumes()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	_apply_audio_volumes()
	_save_audio_settings()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_audio_volumes()
	_save_audio_settings()


func set_effect_quality(value: int) -> void:
	effect_quality = clampi(value, 0, 2)
	if _visual != null:
		_visual.set_quality(effect_quality)
	_save_audio_settings()


func set_reduced_motion(enabled: bool) -> void:
	reduced_motion = enabled
	if _visual != null:
		_visual.set_reduced_motion(reduced_motion)
	_save_audio_settings()


func _cancel_hitstop() -> void:
	if _visual != null:
		_visual.cancel_hitstop()


func _restore_shake_offset() -> void:
	if _visual != null:
		_visual.reset()


func effect_particle_scale() -> float:
	return [0.42, 0.70, 1.0][effect_quality]


func effect_size_scale() -> float:
	return [0.74, 0.88, 1.0][effect_quality]


func _apply_audio_volumes() -> void:
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus >= 0:
		var base_db := linear_to_db(maxf(music_volume, 0.0001))
		AudioServer.set_bus_volume_db(music_bus, base_db + float(_combo_tier) * 0.7 if _combo_tier > 0 else base_db)
	for bus_name in ["Typing", "Weapons", "Impacts", "UI"]:
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0:
			AudioServer.set_bus_volume_linear(index, sfx_volume)


func _save_audio_settings() -> void:
	_settings.set_value("audio", "music", music_volume)
	_settings.set_value("audio", "sfx", sfx_volume)
	_settings.set_value("visual", "quality", effect_quality)
	_settings.set_value("visual", "reduced_motion", reduced_motion)
	_settings.save("user://audio_settings.cfg")


func _ensure_audio_buses() -> void:
	for bus_name in AUDIO_BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")
	var master_index := AudioServer.get_bus_index("Master")
	if master_index >= 0:
		var has_limiter := false
		for effect_index in range(AudioServer.get_bus_effect_count(master_index)):
			if AudioServer.get_bus_effect(master_index, effect_index) is AudioEffectLimiter:
				has_limiter = true
				break
		if not has_limiter:
			AudioServer.add_bus_effect(master_index, AudioEffectLimiter.new())


# ---------------------------------------------------------------- 对外接口

## 打对单词：顿帧 + 震动 + 音高随连击升高的「叮」
## 连击越高，震动和音效越带劲，给孩子「越打越顺」的感觉。
func on_word_hit(combo: int, strength: float = 1.0) -> void:
	do_hitstop(HITSTOP_TIME)
	var combo_boost: float = 0.0
	if combo >= 10:
		combo_boost = 2.2
	elif combo >= 5:
		combo_boost = 1.3
	elif combo >= 3:
		combo_boost = 0.6
	do_shake((3.0 + combo_boost) * strength)
	# 连击越高音越高：不用为每级准备素材，直接用 pitch_scale
	var pitch := 1.0 + minf(float(combo - 1) * 0.06, 0.6)
	play("hit", pitch, -6.0)
	var tier := 4 if combo >= 20 else (3 if combo >= 10 else (2 if combo >= 5 else (1 if combo >= 3 else 0)))
	if tier > _combo_tier:
		_combo_tier = tier
		_on_combo_tier(tier)


var _combo_tier := 0


func _on_combo_tier(tier: int) -> void:
	if _music != null:
		_music.set_combo_intensity(3 if tier == 1 else (5 if tier == 2 else (10 if tier == 3 else 20)))
		var bus := AudioServer.get_bus_index("Music")
		if bus >= 0:
			var base_db := linear_to_db(maxf(music_volume, 0.0001))
			var target := minf(base_db + float(tier) * 0.7, 0.0)
			var tw := create_tween()
			tw.set_ignore_time_scale(true)
			tw.tween_method(func(value: float): AudioServer.set_bus_volume_db(bus, value), AudioServer.get_bus_volume_db(bus), target, 0.45)
	play("combo_up", 0.95 + tier * 0.12, -10.0)
	if tier >= 3:
		_visual.flash_combo()


## 炮火命中：很轻的反馈，不能和「打对单词」抢
func on_bullet_hit() -> void:
	do_shake(1.0)


## 打错字母：温和的低音，不惩罚
func on_typo() -> void:
	play("miss", 1.0, -16.0)


## 敌人在单词层级越高，炸得越大越亮
func on_explosion(tier: int, big: bool = false, enemy_type: String = "") -> void:
	var s := 1.0 + float(clampi(tier - 1, 0, 3)) * 0.28 + (0.6 if big else 0.0)
	do_shake(3.5 * s)
	var chassis := "boss" if enemy_type == "BOSS" else ("tank" if enemy_type == "TANK" else ("scout" if enemy_type == "SCOUT" else "standard"))
	var impact_sfx := "enemy_" + chassis
	play(impact_sfx if _streams.has(impact_sfx) else "boom", 1.0 - float(clampi(tier - 1, 0, 3)) * 0.08, -8.0)


## 漏怪：低沉警报
func on_leak() -> void:
	do_shake(5.0)
	play("leak", 1.0, -10.0)


## 切背景音乐：菜单、主战斗、句子、Boss 和结算曲目均使用同一淡入淡出入口。
## 主战斗的鼓组和主旋律分轨按连击同步加入。
func play_bgm(track: String, fade: float = 0.6) -> void:
	if _music == null:
		return
	_music.enabled = bgm_enabled
	_music.play_track(track, fade)
	current_bgm = _music.current_track


func stop_bgm(fade: float = 0.5) -> void:
	play_bgm("", fade)


func is_bgm_playing(track: String) -> bool:
	return _music != null and _music.is_playing(track)


func play(sfx: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if _mixer != null:
		_mixer.play(sfx, pitch, volume_db, master_volume_db)


## 打字键音：音量压得很低，只是「咔」的一下
func play_key() -> void:
	if not key_sound_enabled:
		return
	play("key", randf_range(0.96, 1.04), -22.0)


func play_backspace() -> void:
	if not key_sound_enabled:
		return
	play("backspace", randf_range(0.96, 1.04), -23.0)


func play_skill_activation(skill_name: String) -> void:
	var key := "skill_" + skill_name.to_lower()
	if _streams.has(key):
		play(key, randf_range(0.97, 1.03), -7.0)
	else:
		play("combo_up", 0.78 if skill_name == "ICE" else 1.22, -7.0)


func set_combo_intensity(combo: int) -> void:
	var tier := 4 if combo >= 20 else (3 if combo >= 10 else (2 if combo >= 5 else (1 if combo >= 3 else 0)))
	_combo_tier = tier
	if _music != null:
		_music.set_combo_intensity(combo)
	if combo != 0:
		return
	var bus := AudioServer.get_bus_index("Music")
	if bus < 0:
		return
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	var target_db := linear_to_db(maxf(music_volume, 0.0001))
	tw.tween_method(func(value: float): AudioServer.set_bus_volume_db(bus, value), AudioServer.get_bus_volume_db(bus), target_db, 0.65)


const WEAPON_SFX := {
	"PISTOL": "wpn_pistol",
	"RIFLE": "wpn_rifle",
	"SMG": "wpn_smg",
	"SHOTGUN": "wpn_shotgun",
	"SNIPER": "wpn_sniper",
	"LASER": "wpn_laser",
	"ROCKET": "wpn_rocket",
	"GRENADE": "wpn_grenade",
}


## 武器开火音效：按当前武器区分音色；高射速武器与逐字母点射适当压低音量避免吵耳
func play_weapon_fire(weapon_name: String, is_typing_tap: bool = false) -> void:
	var sfx: String = String(WEAPON_SFX.get(weapon_name, "wpn_pistol"))
	if is_typing_tap:
		play(sfx, randf_range(1.06, 1.16), -14.0)
		return
	var vol := -12.0
	match weapon_name:
		"SMG", "LASER":
			vol = -16.0
		"RIFLE":
			vol = -14.0
		"SHOTGUN", "SNIPER", "ROCKET", "GRENADE":
			vol = -9.5
	play(sfx, randf_range(0.95, 1.05), vol)


## BOSS 战开场：低频轰鸣 + 一次震动，配合专属 BGM 切换
func on_boss_battle_start() -> void:
	do_shake(9.0)
	play("boom", 0.72, -5.0)
	play("combo_up", 0.7, -10.0)


## BOSS 被击破：最重的一次反馈
func on_boss_defeated() -> void:
	do_shake(14.0, 18.0)
	play("boom", 0.6, -3.0)
	play("hit", 0.8, -6.0)


func do_hitstop(duration: float = HITSTOP_TIME) -> void:
	if _visual != null:
		_visual.do_hitstop(duration)


func set_shake_target(_target: Control) -> void:
	# 保留接口：现在震动走 viewport，不再需要指定节点
	pass


func do_shake(strength: float, decay: float = 26.0) -> void:
	if _visual != null:
		_visual.do_shake(strength, decay, effect_size_scale())


## 回到菜单/重开时清干净，避免 time_scale 卡在 0.05、画面永久偏移
func reset() -> void:
	_combo_tier = 0
	if _visual != null:
		_visual.reset()
	if _music != null:
		_music.reset()
	current_bgm = ""
