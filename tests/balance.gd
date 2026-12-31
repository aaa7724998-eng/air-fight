extends SceneTree
## 無畫面批次模擬： godot --headless -s tests/balance.gd -- <none|smart> <起始種子> <場數>

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var mode := a[0]
	var first := int(a[1])
	var n := int(a[2])
	var tally := {"mode": mode, "n": n, "win": 0, "lose": 0, "draw": 0, "time": 0.0, "short": 0,
		"lost_pilots": 0, "kia": 0, "orders": 0, "bad": 0, "ev": {}, "pilot_kills": {}, "pilot_lost": {}}
	for s in range(first, first + n):
		var sim := BattleSim.new(s)
		var t := 0.0
		while sim.result == BattleSim.Result.ONGOING and t < 300.0:
			sim.step(1.0 / 60.0)
			t += 1.0 / 60.0
			if mode == "smart" and int(t * 60) % 30 == 0:
				_command(sim, tally)
			for f in sim.fighters:
				if not f.pos.is_finite() or not f.basis.is_finite():
					tally.bad += 1
		for e in sim.drain():
			tally.ev[e.type] = tally.ev.get(e.type, 0) + 1
		tally[["draw", "win", "lose", "draw"][sim.result]] += 1
		if sim.result == BattleSim.Result.ONGOING:
			tally.bad += 1
		tally.time += sim.time / n
		if sim.time < 60.0:
			tally.short += 1
		for i in 4:
			var f := sim.fighters[i]
			tally.pilot_kills[f.persona] = tally.pilot_kills.get(f.persona, 0) + f.kills
			if f.fate in [Fighter.Fate.KIA, Fighter.Fate.EJECTED]:
				tally.lost_pilots += 1
				tally.pilot_lost[f.persona] = tally.pilot_lost.get(f.persona, 0) + 1
			if f.fate == Fighter.Fate.KIA:
				tally.kia += 1
		sim.dispose()
	print(JSON.stringify(tally))
	quit(1 if tally.bad > 0 else 0)


## 模擬一個反應正常的玩家
func _command(sim: BattleSim, tally: Dictionary) -> void:
	if sim.cp < 1.0:
		return
	var mine := sim.team_flying(0)
	for f in mine:
		if f.hp <= 30.0 and mine.size() > 1 and f.in_danger() and sim.give_order(BattleSim.Order.RETREAT, f):
			tally.orders += 1
			return
	if sim.ward == null:
		for f in mine:
			if f.threat and f.hp < 80.0 and sim.give_order(BattleSim.Order.COVER, f):
				tally.orders += 1
				return
	if sim.focus == null and sim.cp >= 2.0 and sim.time > 8.0:
		var weak: Fighter
		for e in sim.team_flying(1):
			if weak == null or e.hp < weak.hp:
				weak = e
		if sim.give_order(BattleSim.Order.FOCUS, weak):
			tally.orders += 1
