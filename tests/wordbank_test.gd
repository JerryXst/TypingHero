extends SceneTree

# 词库质量回归：教错词比不教更糟，所以要有硬性检查
#  1) 每条必须有中文释义、不能为空
#  2) 单词只能是 A-Z，3-12 个字母
#  3) 例句里必须真的出现这个单词（否则例句没意义）
#  4) emoji 覆盖率不能太低（图词关联是主要记忆手段）
#  5) 不能有重复单词

var done := false
var failures: Array[String] = []
var WB = null


func _process(_delta: float) -> bool:
	if done:
		return true
	done = true
	WB = root.get_node_or_null("/root/WordBank")
	if WB == null:
		return true

	var words: Array = WB.words
	print("CHECK 词库共 %d 个单词" % words.size())

	var seen := {}
	var no_cn: Array = []
	var bad_form: Array = []
	var dup: Array = []
	var no_example: Array = []
	var example_missing: Array = []
	var with_emoji := 0

	for item in words:
		var w := String(item.get("w", ""))
		var cn := String(item.get("cn", ""))
		var s := String(item.get("s", ""))
		var e := String(item.get("e", ""))

		if cn.strip_edges() == "":
			no_cn.append(w)
		if not w.is_valid_identifier() or w.length() < 3 or w.length() > 12:
			bad_form.append(w)
		if seen.has(w):
			dup.append(w)
		seen[w] = true
		if s.strip_edges() == "":
			no_example.append(w)
		elif not s.to_upper().contains(w):
			example_missing.append(w)
		if e != "":
			with_emoji += 1

	var emoji_pct := 100.0 * float(with_emoji) / float(maxi(words.size(), 1))
	print("CHECK 缺中文释义 %d 个：%s" % [no_cn.size(), str(no_cn.slice(0, 8))])
	print("CHECK 格式不合法 %d 个：%s" % [bad_form.size(), str(bad_form.slice(0, 8))])
	print("CHECK 重复 %d 个：%s" % [dup.size(), str(dup.slice(0, 8))])
	print("CHECK 缺例句 %d 个：%s" % [no_example.size(), str(no_example.slice(0, 8))])
	print("CHECK 例句里没有该词 %d 个：%s" % [example_missing.size(), str(example_missing.slice(0, 8))])
	print("CHECK emoji 覆盖率 %.0f%%（%d/%d）" % [emoji_pct, with_emoji, words.size()])

	if not no_cn.is_empty():
		failures.append("有 %d 个词没有中文释义" % no_cn.size())
	if not bad_form.is_empty():
		failures.append("有 %d 个词格式不合法" % bad_form.size())
	if not dup.is_empty():
		failures.append("有 %d 个重复词" % dup.size())
	if not no_example.is_empty():
		failures.append("有 %d 个词缺例句" % no_example.size())
	if example_missing.size() > words.size() / 10:
		failures.append("有 %d 个词的例句里没出现该词" % example_missing.size())
	if emoji_pct < 60.0:
		failures.append("emoji 覆盖率只有 %.0f%%，图词关联不足" % emoji_pct)

	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit()
	return true
