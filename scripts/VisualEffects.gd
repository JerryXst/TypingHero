extends Node

## Battlefield-only hit stop, camera shake, and combo celebration effects.
const HITSTOP_SCALE := 0.05

var effect_quality := 2
var reduced_motion := false
var hitstop_timer := 0.0
var hitstop_active := false
var shake_strength := 0.0
var shake_decay := 0.0
var shake_offset := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if hitstop_active:
		hitstop_timer -= delta / maxf(Engine.time_scale, 0.001)
		if hitstop_timer <= 0.0:
			Engine.time_scale = 1.0
			hitstop_active = false
	if shake_strength <= 0.0:
		return
	shake_strength = maxf(shake_strength - shake_decay * delta, 0.0)
	var viewport := get_viewport()
	if viewport == null:
		return
	if shake_strength <= 0.01:
		_restore_shake(viewport)
		return
	var wanted := Vector2(randf_range(-shake_strength, shake_strength), randf_range(-shake_strength, shake_strength))
	var transform := viewport.canvas_transform
	transform.origin += wanted - shake_offset
	viewport.canvas_transform = transform
	shake_offset = wanted


func set_quality(value: int) -> void:
	effect_quality = value
	if effect_quality == 0:
		cancel_hitstop()


func set_reduced_motion(value: bool) -> void:
	reduced_motion = value
	if reduced_motion:
		cancel_hitstop()
		shake_strength = 0.0
		_restore_shake(get_viewport())


func do_hitstop(duration: float) -> void:
	if reduced_motion or effect_quality == 0 or not Global.is_game_active:
		return
	Engine.time_scale = HITSTOP_SCALE
	hitstop_timer = duration
	hitstop_active = true


func do_shake(strength: float, decay: float, size_scale: float) -> void:
	if reduced_motion or effect_quality == 0:
		return
	shake_strength = maxf(shake_strength, strength * size_scale)
	shake_decay = decay


func flash_combo() -> void:
	if reduced_motion or effect_quality == 0:
		return
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.85, 0.4, 0.28)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(flash)
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(flash, "color:a", 0.0, 0.28)
	tween.tween_callback(layer.queue_free)


func cancel_hitstop() -> void:
	if hitstop_active:
		Engine.time_scale = 1.0
	hitstop_active = false
	hitstop_timer = 0.0


func reset() -> void:
	Engine.time_scale = 1.0
	hitstop_active = false
	hitstop_timer = 0.0
	shake_strength = 0.0
	_restore_shake(get_viewport())


func _restore_shake(viewport: Viewport) -> void:
	if viewport == null or shake_offset == Vector2.ZERO:
		return
	var transform := viewport.canvas_transform
	transform.origin -= shake_offset
	viewport.canvas_transform = transform
	shake_offset = Vector2.ZERO
