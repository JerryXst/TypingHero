extends SceneTree

# 验证 Godot 能否用系统字体渲染「彩色」emoji：真的截图看像素颜色
var ticks := 0
var ready_done := false


func _process(_delta: float) -> bool:
	ticks += 1
	if not ready_done:
		ready_done = true
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Apple Color Emoji"])
		font.allow_system_fallback = true

		var bg := ColorRect.new()
		bg.color = Color(0.1, 0.1, 0.12)
		bg.size = Vector2(600, 200)
		root.add_child(bg)

		var lbl := Label.new()
		lbl.text = "🍎🐱🚀🐟"
		lbl.add_theme_font_override("font", font)
		lbl.add_theme_font_size_override("font_size", 64)
		lbl.position = Vector2(24, 40)
		root.add_child(lbl)
		return false

	if ticks < 3:
		return false

	var img: Image = root.get_texture().get_image()
	img.save_png("res://tests/emoji.png")

	# 统计非灰阶像素：彩色 emoji 会有明显色相
	var colored := 0
	var total := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			total += 1
			var mx: float = maxf(c.r, maxf(c.g, c.b))
			var mn: float = minf(c.r, minf(c.g, c.b))
			if mx - mn > 0.15 and mx > 0.25:
				colored += 1
	print("EMOJI 彩色像素 %d / %d = %.1f%%" % [colored, total, 100.0 * float(colored) / float(total)])
	print("EMOJI 判定：", "彩色可用" if colored > 50 else "只有单色轮廓或缺失")
	quit()
	return true
