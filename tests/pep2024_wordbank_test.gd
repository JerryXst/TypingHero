extends SceneTree

# 人教版（2024）义务教育新教材统一更新验收：
# 以照片中的八上 Unit 7/8 及新七上/七下/八下/九上/九下单元名为锚点，确认旧册次已被替换而不是并存。
var failures := PackedStringArray()
const EXPECT := {
	"pep-primary-g3-s1": ["三年级上册（2024新版）", 6, 106, "Unit 1 Making friends"],
	"pep-primary-g3-s2": ["三年级下册（2024新版）", 6, 113, "Unit 1 Meeting new people"],
	"pep-primary-g4-s1": ["四年级上册（2024新版）", 6, 100, "Unit 1 Helping at home"],
	"pep-primary-g4-s2": ["四年级下册（2024新版）", 6, 98, "Unit 1 Class rules"],
	"pep-primary-g5-s1": ["五年级上册（2024新版）", 6, 114, "Unit 1 Different friends"],
	"pep-primary-g5-s2": ["五年级下册（2024新版）", 6, 131, "Unit 1 Following the rules"],
	"pep-primary-g6-s1": ["六年级上册（2024新版）", 6, 126, "Unit 1 Amazing places"],
	"pep-primary-g6-s2": ["六年级下册（2024新版）", 4, 86, "Unit 1 Happy together"],
	"pep-junior-g7-s1": ["七年级上册（2024新版）", 10, 255, "Starter Unit 1 Hello!"],
	"pep-junior-g7-s2": ["七年级下册（2024新版）", 8, 356, "Unit 1 Animal Friends"],
	"pep-junior-g8-s1": ["八年级上册（2024新版）", 8, 439, "Unit 1 Happy Holiday"],
	"pep-junior-g8-s2": ["八年级下册（2024新版）", 8, 448, "Unit 1 Time to Relax"],
	"pep-junior-g9": ["九年级上册（2024新版）", 8, 382, "Unit 1 The Changing World"],
	"pep-junior-g9-s2": ["九年级下册（2024新版）", 5, 192, "Unit 1 Let's Celebrate!"],
}
const U7 := "PREDICTION OUTER WORSE TICKET POSITIVE TRAFFIC TECHNOLOGY VIDEO TRANSPORT SYSTEM EFFICIENT EDUCATION LENGTH TOPIC PARTNER SHALL PASS WINNER CURE CANCER CONCERT CASH WALLET GUEST CHIEF RESEARCHER RESEARCH FUTURIST EVERYWHERE ROBOTICS INDUSTRY SERVICE DISASTER EMERGENCY DISAPPEAR CHALLENGING PILOT EXPERT REPLACE CREATIVITY EMOTIONAL INTELLIGENCE MENTION REFRIGERATOR LOW ACCEPT INFLUENCE CREATIVE IMPOSSIBLE QUALITY DEVELOP GERMAN VALUABLE PUBLIC MEDICAL CHALLENGE TASK DEPEND"
const U8 := "COMMUNICATION SIGN SPEAKER REHEARSAL LOCAL PROFESSOR SPEECH ARGUE PREFER CALM EXPRESSION CHANCE MEETING DIFFICULTY LINE DETAIL REUNION SERIOUSLY TRAINING NERVOUS STRANGER TIP CAREFULLY LISTENER POINT SURELY CONTINUE IMPOLITE PERSONAL SINCERE PAY ATTENTION OFFER REASONABLE SOCIAL MEDIUM TRUST MISUNDERSTANDING EVENT COST OPPORTUNITY BENEFIT REPLY HONOUR SINCERELY OPENING CLOSING SENTENCE DATE CLAUSE SUSAN JONES"
const UNIT_TITLES := {
	"pep-junior-g8-s2": ["Unit 1 Time to Relax", "Unit 2 Stay Healthy", "Unit 3 Growing Up", "Unit 4 The Wonders of Nature", "Unit 5 Nature's Temper", "Unit 6 Crossing Cultures", "Unit 7 A Good Read", "Unit 8 Making a Difference"],
	"pep-junior-g9": ["Unit 1 The Changing World", "Unit 2 Inspiring People", "Unit 3 Smart Learning", "Unit 4 Our Memory", "Unit 5 Power of Ideas", "Unit 6 Beyond Earth", "Unit 7 Feel the Rhythm", "Unit 8 More than a Game"],
	"pep-junior-g9-s2": ["Unit 1 Let's Celebrate!", "Unit 2 A Look into the Past", "Unit 3 A Taste of Art", "Unit 4 Reduce, Reuse, Recycle", "Unit 5 Open to New Beginnings"],
}

func _initialize():
	_run.call_deferred()

func _run():
	for i in 3: await process_frame
	var wb = root.get_node("WordBank")
	for bid in EXPECT:
		var exp: Array = EXPECT[bid]
		var b: Dictionary = wb.get_book(bid)
		if b.is_empty():
			failures.append("缺册次：" + bid)
			continue
		if String(b.name) != exp[0]: failures.append("%s 名称应为 %s，实际 %s" % [bid, exp[0], b.name])
		var units: Array = b.units
		if units.size() != int(exp[1]): failures.append("%s 单元数 %d≠%d" % [bid, units.size(), exp[1]])
		var count := 0
		for u in units:
			count += (u.words as Array).size()
		if count != int(exp[2]): failures.append("%s 单词数 %d≠%d" % [bid, count, exp[2]])
		if units.is_empty() or String(units[0].name) != String(exp[3]):
			failures.append("%s 首单元应为 %s，实际 %s" % [bid, exp[3], "" if units.is_empty() else units[0].name])
		if String(b.get("edition", "")) != "pep2024": failures.append(bid + " 未使用 pep2024 版本标记")
		for u in units:
			for w in u.words:
				var sw := String(w)
				if not sw.is_valid_identifier() or sw != sw.to_upper() or sw.length() < 2 or sw.length() > 16:
					failures.append("不可玩词：%s/%s" % [u.id, sw])
				var item: Dictionary = wb.lookup(sw)
				if item.is_empty() or String(item.get("cn", "")).strip_edges() == "":
					failures.append("缺中文释义：" + sw)
	if wb.get_book("pep2024-junior-g8-s1").size() > 0:
		failures.append("新旧八上不应并存")
	for bid in UNIT_TITLES:
		var b: Dictionary = wb.get_book(bid)
		var names: Array = []
		for u in b.get("units", []): names.append(String(u.name))
		for t in UNIT_TITLES[bid]:
			if not names.has(t): failures.append("%s 缺单元 %s" % [bid, t])
	var old8: Dictionary = wb.get_book("pep-junior-g8-s1")
	var w7: Array = wb.get_unit("pep-junior-g8-s1", "u7").get("words", [])
	var w8: Array = wb.get_unit("pep-junior-g8-s1", "u8").get("words", [])
	for w in U7.split(" "):
		if not w7.has(w): failures.append("八上 Unit7 缺词：" + w)
	for w in U8.split(" "):
		if not w8.has(w): failures.append("八上 Unit8 缺词：" + w)
	for stale in ["PARAGLIDING", "BLENDER", "YOGURT"]:
		var has := false
		for u in old8.units:
			if (u.words as Array).has(stale): has = true
		if has: failures.append("八上仍混入旧版词：" + stale)
	var g6b: Dictionary = wb.get_book("pep-primary-g6-s2")
	if (wb.get_unit("pep-primary-g6-s2", "u4").get("words", []) as Array).has("INVENT") == false:
		failures.append("六下新教材 Unit 4 缺词 INVENT")
	var lantern: Dictionary = wb.lookup("LANTERN")
	if lantern.is_empty() or not String(lantern.get("cn", "")).contains("灯笼"):
		failures.append("九下 LANTERN 释义异常")
	var clean = JSON.parse_string(FileAccess.get_file_as_string("res://data/pep2024_books.json"))
	for b in clean.books:
		var phrase_count := 0
		for u in b.units:
			phrase_count += (u.phrases as Array).size()
		if phrase_count == 0: failures.append("缺短语参考：" + b.id)
	var b8: Dictionary = {}
	for b in clean.books:
		if String(b.id) == "pep-junior-g8-s1": b8 = b
	var body8 := JSON.stringify(b8.units[7].phrases)
	for ph in ["face to face", "text message", "pay attention", "take place"]:
		if not body8.contains(ph): failures.append("八上 Unit8 短语清单缺少：" + ph)
	if not wb.select_curriculum_target("pep-junior-g8-s1", "u7") > 0:
		failures.append("无法定位到新版八上 Unit 7")
	var cur: Dictionary = wb.current_lesson()
	if String(cur.get("book_id", "")) != "pep-junior-g8-s1" or String(cur.get("unit_id", "")) != "u7":
		failures.append("定位 Unit 7 失败：" + str(cur.get("unit_name", "")))
	if failures.is_empty():
		print("PEP2024 UNIFIED: PASS - 14 new books, all compulsory old editions replaced")
	else:
		for f in failures: print("PEP2024 UNIFIED: FAIL - ", f)
	quit(0 if failures.is_empty() else 1)
