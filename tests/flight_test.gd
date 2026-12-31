extends SceneTree
## 飛行好不好看懂：比較燕子和一般戰機的動作。
## godot --headless -s tests/flight_test.gd
##   甩頭：機頭每秒轉超過 150 度的時間比例（花式動作除外）
##   側飛：機頭和航跡差超過 35 度的時間比例（花式動作除外）——這時看起來不像飛機
##   抖動：每分鐘左右滾轉換邊幾次
##   半徑：用力轉彎時的平均半徑，太小就看不出弧線

func _init() -> void:
	var ace := _measure(0)
	var norm := _measure(1)
	print("燕子　甩頭 %.1f%%　側飛 %.1f%%　抖動 %.0f 次/分　半徑 %.0f 公尺　花式 %.1f 次/分" % ace)
	print("一般　甩頭 %.1f%%　側飛 %.1f%%　抖動 %.0f 次/分　半徑 %.0f 公尺　花式 %.1f 次/分" % norm)
	var ok: bool = ace[0] < 3.0 and ace[1] < 8.0 and ace[2] < norm[2] * 1.5 and ace[3] > 130.0 and ace[4] > 1.0
	print("PASS 燕子飛得像飛機" if ok else "FAIL 燕子飛得不像飛機")
	quit(0 if ok else 1)


func _measure(team: int) -> Array:
	var n := 0
	var whip := 0
	var side := 0
	var flips := 0
	var stunts := 0
	var radius := 0.0
	var turns := 0
	for s in 4:
		var m := Mission.new()
		m.defend = true
		m.cap = 2
		m.reserve = 0
		m.aces = 1
		m.kind = Theater.Kind.AIR_RAID
		var sim := BattleSim.new(s, m, [0, 0, 0, 1])
		var f: Fighter = sim.fighters[0] if team == 0 else sim.squads[1].members[0]
		var last := 0.0
		while sim.result == BattleSim.Result.ONGOING and f.flying():
			var nose := f.fwd()
			var track := f.path()
			sim.step(1.0 / 60.0)
			for e in sim.drain():
				stunts += int(e.type == "stunt" and e.who == f)
			n += 1
			if f.move < Fighter.Move.COBRA:
				whip += int(nose.angle_to(f.fwd()) * 60.0 > deg_to_rad(150.0))
				side += int(f.fwd().angle_to(f.path()) > deg_to_rad(35.0))
				var rate := track.angle_to(f.path()) * 60.0
				if rate > 0.6:
					radius += f.speed / rate
					turns += 1
			if absf(f.roll_v) > 1.2 and signf(f.roll_v) != last:
				flips += 1
				last = signf(f.roll_v)
		sim.dispose()
	return [100.0 * whip / n, 100.0 * side / n, flips * 3600.0 / n, radius / maxf(turns, 1), stunts * 3600.0 / n]
