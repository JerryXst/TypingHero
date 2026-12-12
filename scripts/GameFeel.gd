extends Node

## 「手感」集中管理：顿帧、屏幕震动、音效。
## 打击感是打字游戏里最值钱的东西——敲对一个词必须有明确的回报。

# ---------------------------------------------------------------- 顿帧
## 打对单词时短暂压低时间流速，制造「打中了」的停顿感。
const HITSTOP_SCALE := 0.05
const HITSTOP_TIME := 0.055
var _hitstop_timer := 0.0
var _hitstop_active := false

# ---------------------------------------------------------------- 震动
## 用视口的 canvas_transform 做震屏。
## 不能去改 Control 的 position：MiddlePanel 是 HBoxContainer 的子节点，
## 布局每帧都会覆写 position，手动改会和布局打架（实测把战场推歪一百多像素）。
var _shake_strength := 0.0
var _shake_decay := 0.0
var _shake_offset := Vector2.ZERO

# ---------------------------------------------------------------- 音效
const SFX_DIR := "res://assets/sfx/"
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _streams: Dictionary = {}
const PLAYER_POOL := 12
## 键音可能吵，做成可关（设置里留 switch 用）
var key_sound_enabled := true
var master_volume_db := -8.0

# ---------------------------------------------------------------- 背景音乐
## 两首程序合成的循环（tools/gen_bgm.py）：平时一首、BOSS 战一首。
## 之前只有音效完全没有音乐，BOSS 战也就没有「换了个场地」的感觉。
const BGM_DIR := "res://assets/bgm/"
const BGM_TRACKS := ["main", "boss"]
const BGM_VOLUME_DB := -15.0
const BGM_MUTE_DB := -60.0
var _bgm_players: Dictionary = {}
## 当前在放的曲子（"" / "main" / "boss"）
var current_bgm: String = ""
var bgm_enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_pool()
	_load_streams()
	_build_bgm()


## 背景音乐播放器：一首一个 player，切换时交叉淡入淡出，不用手动停上一首
func _build_bgm() -> void:
	for name in BGM_TRACKS:
		var track := String(name)
		var path: String = BGM_DIR + "bgm_" + track + ".wav"
		if not ResourceLoader.exists(path):
			print("GameFeel: 缺少背景音乐 ", path)
			continue
		var stream = load(path)
		# wav 默认循环是关的：这里显式打开，否则放完一遍就静音了
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = int(stream.data.size() / 2) - 1
		var p := AudioStreamPlayer.new()
		p.name = "Bgm_" + track
		p.stream = stream
		p.bus = "Master"
		p.volume_db = BGM_MUTE_DB
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_bgm_players[track] = p


func _build_pool() -> void:
	for i in range(PLAYER_POOL):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_players.append(p)


func _load_streams() -> void:
	var names := [
		"key", "hit", "miss", "boom", "combo_up", "leak",
		"wpn_pistol", "wpn_rifle", "wpn_smg", "wpn_shotgun",
		"wpn_sniper", "wpn_laser", "wpn_rocket", "wpn_grenade",
	]
	for n in names:
		var path: String = SFX_DIR + String(n) + ".wav"
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
		else:
			print("GameFeel: 缺少音效 ", path)


func _process(delta: float) -> void:
	# 顿帧：到点恢复。用真实时间推进，不受 time_scale 影响
	if _hitstop_active:
		_hitstop_timer -= delta / maxf(Engine.time_scale, 0.001)
		if _hitstop_timer <= 0.0:
			Engine.time_scale = 1.0
			_hitstop_active = false

	# 震动：衰减到 0
	if _shake_strength > 0.0:
		_shake_strength = maxf(_shake_strength - _shake_decay * delta, 0.0)
		var vp := get_viewport()
		if vp == null:
			return
		if _shake_strength <= 0.01:
			if _shake_offset != Vector2.ZERO:
				var ct := vp.canvas_transform
				ct.origin -= _shake_offset
				vp.canvas_transform = ct
				_shake_offset = Vector2.ZERO
		else:
			var want := Vector2(
				randf_range(-_shake_strength, _shake_strength),
				randf_range(-_shake_strength, _shake_strength)
			)
			var ct := vp.canvas_transform
			ct.origin += want - _shake_offset
			vp.canvas_transform = ct
			_shake_offset = want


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
	if combo >= 3:
		play("combo_up", 1.0 + minf(float(combo) * 0.05, 0.5), -12.0)
	if combo >= 10:
		_flash_screen()


## x10 连击：屏幕边缘泛一层暖光，不用贴图，用四个渐变边条叠出来
func _flash_screen() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.85, 0.4, 0.28)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(flash)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(flash, "color:a", 0.0, 0.28)
	tw.tween_callback(layer.queue_free)


## 炮火命中：很轻的反馈，不能和「打对单词」抢
func on_bullet_hit() -> void:
	do_shake(1.0)


## 打错字母：温和的低音，不惩罚
func on_typo() -> void:
	play("miss", 1.0, -16.0)


## 敌人在单词层级越高，炸得越大越亮
func on_explosion(tier: int, big: bool = false) -> void:
	var s := 1.0 + float(clampi(tier - 1, 0, 3)) * 0.28 + (0.6 if big else 0.0)
	do_shake(3.5 * s)
	play("boom", 1.0 - float(clampi(tier - 1, 0, 3)) * 0.08, -8.0)


## 漏怪：低沉警报
func on_leak() -> void:
	do_shake(5.0)
	play("leak", 1.0, -10.0)


## 切背景音乐："main" 平时、"boss" BOSS 战。传 "" 等于全部淡出。
func play_bgm(track: String, fade: float = 0.6) -> void:
	if not bgm_enabled:
		current_bgm = track
		return
	if track == current_bgm:
		return
	current_bgm = track
	for name in _bgm_players.keys():
		var key := String(name)
		var p: AudioStreamPlayer = _bgm_players[key]
		if key == track:
			if not p.playing:
				p.volume_db = BGM_MUTE_DB
				p.play()
			_fade_bgm(p, BGM_VOLUME_DB, fade)
		else:
			if p.playing:
				_fade_bgm(p, BGM_MUTE_DB, fade, true)


func stop_bgm(fade: float = 0.5) -> void:
	play_bgm("", fade)


func _fade_bgm(player: AudioStreamPlayer, to_db: float, fade: float, stop_after: bool = false) -> void:
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(player, "volume_db", to_db, maxf(fade, 0.01))
	if stop_after:
		tw.tween_callback(player.stop)


func is_bgm_playing(track: String) -> bool:
	var p = _bgm_players.get(track)
	if p == null or not (p as AudioStreamPlayer).playing:
		return false
	return current_bgm == track


func play(sfx: String, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	if not _streams.has(sfx):
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _streams[sfx]
	p.pitch_scale = clampf(pitch, 0.5, 2.0)
	p.volume_db = volume_db + master_volume_db
	p.play()


## 打字键音：音量压得很低，只是「咔」的一下
func play_key() -> void:
	if not key_sound_enabled:
		return
	play("key", randf_range(0.96, 1.04), -22.0)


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
	if not Global.is_game_active:
		return
	Engine.time_scale = HITSTOP_SCALE
	_hitstop_timer = duration
	_hitstop_active = true


func set_shake_target(_target: Control) -> void:
	# 保留接口：现在震动走 viewport，不再需要指定节点
	pass


func do_shake(strength: float, decay: float = 26.0) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_decay = decay


## 回到菜单/重开时清干净，避免 time_scale 卡在 0.05、画面永久偏移
func reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_hitstop_timer = 0.0
	_shake_strength = 0.0
	var vp := get_viewport()
	if vp != null and _shake_offset != Vector2.ZERO:
		var ct := vp.canvas_transform
		ct.origin -= _shake_offset
		vp.canvas_transform = ct
	_shake_offset = Vector2.ZERO
