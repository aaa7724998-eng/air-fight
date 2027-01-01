extends SceneTree
## 檢查台詞庫：字型缺字、代換殘留、條件拼字，並印出一場戰鬥的無線電紀錄。

## godot --headless -s tests/radio_test.gd -- [lines | quiet | open]，不指定就全部跑
func _init() -> void:
	var bad := 0
	var a := OS.get_cmdline_user_args()
	var only := a[0] if a.size() > 0 else ""
	if only in ["", "lines"]:
		bad += _lines()
	if only in ["", "quiet"]:
		bad += _quiet(4) + _quiet(1)
	if only in ["", "open"]:
		bad += _open_channel()
	quit(1 if bad else 0)


func _lines() -> int:
	var bad := 0
	var font: Font = load("res://assets/fonts/NotoSansTC-subset.ttf")
	var known := RegEx.create_from_string("^(hurt|k2|k3|owed|few|(o|up):(vet|rookie|ace|care))$")
	for book: Dictionary in [RadioLines.LINES, AceLines.LINES]:
		for ev: String in book:
			if not RadioDirector.RULES.has(ev):
				bad += 1
				print("沒有規則: ", ev)
			for p: String in book[ev]:
				for l: Variant in book[ev][p]:
					var text: String = l if l is String else l[1]
					if l is Array:
						for c: String in l[0].split(" "):
							if known.search(c) == null:
								bad += 1
								print("未知條件: ", c)
					for i in text.length():
						if not font.has_char(text.unicode_at(i)):
							bad += 1
							print("缺字: ", text[i], " in ", text)
	for a: Array in AceLines.ASKS:
		for part: String in [a[1], a[3], a[4]]:
			for c in part.length():
				if not font.has_char(part.unicode_at(c)):
					bad += 1
					print("缺字: ", part[c], " in ", part)
	var src_enemy := FileAccess.get_file_as_string("res://scripts/radio/enemy_lines.gd") + FileAccess.get_file_as_string("res://scripts/radio/war_lines.gd") \
		+ FileAccess.get_file_as_string("res://scripts/campaign/theater.gd") + FileAccess.get_file_as_string("res://scripts/campaign/map_screen.gd") + FileAccess.get_file_as_string("res://scripts/sim/battle_sim.gd")
	for i in src_enemy.length():
		if src_enemy.unicode_at(i) > 127 and not font.has_char(src_enemy.unicode_at(i)):
			bad += 1
			print("缺字: ", src_enemy[i])
	for path: String in ["res://scripts/view/hud.gd", "res://scripts/main.gd", "res://scripts/view/brief_screen.gd", "res://scripts/campaign/diplomacy.gd",
			"res://scripts/campaign/news_desk.gd", "res://scripts/campaign/general_staff.gd", "res://scripts/campaign/campaign.gd", "res://scripts/radio/radio_director.gd", "res://scripts/view/copilot_hud.gd", "res://scripts/campaign/high_command.gd", "res://scripts/campaign/map_screen.gd", "res://scripts/radio/war_lines.gd", "res://scripts/sim/operation.gd", "res://scripts/sim/seat_ops.gd", "res://scripts/sim/missile.gd"]:
		var src := FileAccess.get_file_as_string(path)
		for i in src.length():
			if src.unicode_at(i) > 127 and not font.has_char(src.unicode_at(i)):
				bad += 1
				print("介面缺字: ", src[i])
	print("台詞總數 ", RadioLines.count(), "，錯誤 ", bad)

	var said := 0
	var secs := 0.0
	for s in 6:
		var sim := BattleSim.new(s + 50, null, [1, 2, 3])
		var radio := RadioDirector.new(sim)
		var log: Array[String] = []
		radio.line_started.connect(func(who: String, nick: String, _p: String, text: String, _d: float) -> void:
			log.append("%5.1f %s %s：%s" % [radio.clock, who, nick, text]))
		var n := 0
		while (sim.result == BattleSim.Result.ONGOING or not radio.idle()) and radio.clock < 300.0:
			sim.step(1.0 / 60.0)
			n += 1
			if n % 500 == 0:
				# 輪流對小隊改派任務
				var q := sim.squads[(n / 500) % 3]
				if q.active().size() <= 2:
					sim.command(Squad.Cmd.WITHDRAW, q)
				elif n % 2000 == 0:
					sim.command([Squad.Cmd.HOLD, Squad.Cmd.ATTACK, Squad.Cmd.COVER][randi() % 3], q)
			for e in sim.drain():
				radio.handle(e)
			radio.update(1.0 / 60.0)
		for l in log:
			if "{" in l:
				bad += 1
		said += log.size()
		secs += radio.clock
		if s == 0:
			print("\n".join(log))
		sim.dispose()
	print("平均每 %.1f 秒一句" % (secs / said))
	return bad


## 燕子只會在隊友問話後立刻答「是」或「不是」；單飛時完全不說話
func _quiet(aces: int) -> int:
	var bad := 0
	var replies := 0
	for s in 6:
		var m := Mission.new()
		m.aces = aces
		m.reserve = 2
		var sim := BattleSim.new(s, m, [0, 0, 0, 2])
		var radio := RadioDirector.new(sim)
		var log: Array[String] = []
		radio.line_started.connect(func(_w: String, nick: String, _p: String, text: String, _d: float) -> void:
			log.append(nick + "：" + text))
		while (sim.result == BattleSim.Result.ONGOING or not radio.idle()) and radio.clock < 300.0:
			sim.step(1.0 / 60.0)
			for e in sim.drain():
				radio.handle(e)
			radio.update(1.0 / 60.0)
		if s == 0:
			print("\n".join(log))
		for i in log.size():
			if log[i].begins_with("燕子"):
				replies += 1
				if log[i] not in ["燕子：是。", "燕子：不是。"] or i == 0 or not log[i - 1].contains("：燕子，"):
					bad += 1
					print("燕子說錯話: ", log[i])
		sim.dispose()
	if aces == 1 and replies > 0 or aces == 4 and replies == 0:
		bad += 1
	print("%s 燕子（%d 人編隊）回答 %d 次" % ["FAIL" if bad else "PASS", aces, replies])
	return bad


## 公頻：SHADOW 22 在場時要聽得到他說話；單飛時敵人自言自語，燕子不回
func _open_channel() -> int:
	var bad := 0
	for aces: int in [4, 1]:
		var m := Mission.new()
		m.aces = aces
		m.cap = 2
		m.reserve = 0
		m.shadows = [22]
		m.defend = true
		var top := 0
		var log: Array[String] = []
		for s in 3:
			var sim := BattleSim.new(s, m, [0, 0, 0, 1])
			var radio := RadioDirector.new(sim)
			radio.line_started.connect(func(w: String, nick: String, p: String, text: String, _d: float) -> void:
				if p == "enemy" or not log.is_empty() and log[-1].begins_with("敵"):
					log.append(("敵 " if p == "enemy" else "　 ") + (nick if nick else w) + "：" + text))
			while (sim.result == BattleSim.Result.ONGOING or not radio.idle()) and radio.clock < 120.0:
				sim.step(1.0 / 60.0)
				for e in sim.drain():
					radio.handle(e)
				radio.update(1.0 / 60.0)
			sim.dispose()
		for l in log:
			top += int(l.begins_with("敵 SHADOW 22："))
			bad += int("燕子：" in l and aces == 1 or "{" in l)
		bad += int(top == 0)
		print("%s 公頻（%d 人）22 說了 %d 句\n%s" % ["FAIL" if bad else "PASS", aces, top, "\n".join(log)])
	return bad
