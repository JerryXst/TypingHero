extends Sprite2D

func _ready():
	# Start small
	scale = Vector2(0.1, 0.1)
	
	# Animate scale up and alpha down
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector2(2.0, 2.0), 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 0.0, 0.4).set_delay(0.1)
	tween.chain().tween_callback(queue_free)
