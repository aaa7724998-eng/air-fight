extends SceneTree
## 檢查台詞庫：字型缺字、代換殘留、條件拼字，並印出一場戰鬥的無線電紀錄。

func _init() -> void:
	var bad := 0
	var font: Font = load("res://assets/fonts/NotoSansTC-subset.ttf")
	var known := RegEx.create_from_string("^(hurt|k2|k3|owed|few|(o|up):(vet|rookie|ace|care))$")
	for ev: String in RadioLines.LINES:
		if not RadioDirector.RULES.has(ev):
			bad += 1
			print("沒有規則: ", ev)
		for p: String in RadioLines.LINES[ev]:
			for l: Variant in RadioLines.LINES[ev][p]:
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
	for path: String in ["res://scripts/view/hud.gd", "res://scripts/main.gd"]:
		var src := FileAccess.get_file_as_string(path)
		for i in src.length():
			if src.unicode_at(i) > 127 and not font.has_char(src.unicode_at(i)):
				bad += 1
				print("介面缺字: ", src[i])
	print("台詞總數 ", RadioLines.count(), "，錯誤 ", bad)

	var said := 0
	var secs := 0.0
	for s in 6:
		var sim := BattleSim.new(s + 50)
		var radio := RadioDirector.new(sim)
		var log: Array[String] = []
		radio.line_started.connect(func(who: String, nick: String, _p: String, text: String, _d: float) -> void:
			log.append("%5.1f %s %s：%s" % [radio.clock, who, nick, text]))
		var n := 0
		while (sim.result == BattleSim.Result.ONGOING or not radio.idle()) and radio.clock < 300.0:
			sim.step(1.0 / 60.0)
			n += 1
			if n % 500 == 0:
				# 輪流對兩個小隊下各種命令
				var q := sim.squads[(n / 500) % 2]
				var foe := sim.squads[2 + (n / 1000) % 2]
				if q.active().size() <= 2:
					sim.give_order(Squad.Order.WITHDRAW, q)
				elif n % 1500 == 0:
					sim.give_order(Squad.Order.SUPPORT, q, sim.squads[1 - q.index])
				else:
					sim.give_order(Squad.Order.ATTACK, q, foe)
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
	quit(1 if bad else 0)
