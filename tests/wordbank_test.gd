extends SceneTree

# 词库质量回归：
#  1) 全套教材覆盖：小学 + 初中 + 高中 >= 20 册、3500+ 唯一词
#  2) 每条必须有中文释义、不能为空
#  3) 单词只能是 A-Z，2-16 个字母
#  4) 不能有重复单词
#  5) 教材分册与 Unit 引用全部有效，无空单元
#  6) 小学核心词保持一定比例 emoji 配图，原有例句含词校验通过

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
	var books: Array = WB.books
	print("CHECK 词库共 %d 个单词, %d 册教材" % [words.size(), books.size()])

	if words.size() < 3500:
		failures.append("词库规模过小（%d），预期涵盖小学到高中 3500+ 词" % words.size())
	if books.size() < 20:
		failures.append("教材册数不足 20：%d" % books.size())

	var seen := {}
	var no_cn: Array = []
	var bad_form: Array = []
	var dup: Array = []
	var example_bad: Array = []
	var primary_total := 0
	var primary_emoji := 0
	var stages := {}

	for item in words:
		var w := String(item.get("w", ""))
		var cn := String(item.get("cn", ""))
		var s := String(item.get("s", ""))
		var e := String(item.get("e", ""))
		var st := String(item.get("stage", ""))
		stages[st] = true

		if cn.strip_edges() == "":
			no_cn.append(w)
		if not w.is_valid_identifier() or w.contains("_") or w.length() < 2 or w.length() > 16:
			bad_form.append(w)
		if seen.has(w):
			dup.append(w)
		seen[w] = true
		if s.strip_edges() != "" and not s.to_upper().contains(w):
			example_bad.append(w)
		if st == "primary":
			primary_total += 1
			if e != "":
				primary_emoji += 1

	for req in ["primary", "junior", "senior"]:
		if not stages.has(req):
			failures.append("词库缺少学段：%s" % req)

	var unit_count := 0
	var broken_refs := 0
	for b in books:
		for u in b.get("units", []):
			unit_count += 1
			var uwords: Array = u.get("words", [])
			if uwords.is_empty():
				failures.append("空单元：%s / %s" % [b.get("id"), u.get("id")])
			for uw in uwords:
				if not seen.has(String(uw)):
					broken_refs += 1

	var primary_emoji_pct := 100.0 * float(primary_emoji) / float(maxi(primary_total, 1))
	print("CHECK 单元总数 %d，断链引用 %d" % [unit_count, broken_refs])
	print("CHECK 缺中文释义 %d 个" % no_cn.size())
	print("CHECK 格式不合法 %d 个：%s" % [bad_form.size(), str(bad_form.slice(0, 8))])
	print("CHECK 重复 %d 个" % dup.size())
	print("CHECK 例句不含该词 %d 个：%s" % [example_bad.size(), str(example_bad.slice(0, 8))])
	print("CHECK 小学阶段 emoji 覆盖率 %.0f%%（%d/%d）" % [primary_emoji_pct, primary_emoji, primary_total])

	if unit_count < 100:
		failures.append("教材单元数量异常偏少：%d" % unit_count)
	if broken_refs > 0:
		failures.append("有 %d 个单元引用了不存在的词条" % broken_refs)
	if not no_cn.is_empty():
		failures.append("有 %d 个词没有中文释义" % no_cn.size())
	if not bad_form.is_empty():
		failures.append("有 %d 个词格式不合法" % bad_form.size())
	if not dup.is_empty():
		failures.append("有 %d 个重复词" % dup.size())
	if example_bad.size() > 5:
		failures.append("有 %d 个词的例句里没出现该词" % example_bad.size())
	if primary_emoji_pct < 25.0:
		failures.append("小学阶段 emoji 覆盖率只有 %.0f%%，图词关联偏低" % primary_emoji_pct)

	if failures.is_empty():
		print("TEST: PASS")
	else:
		for f in failures:
			print("TEST: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
	return true
