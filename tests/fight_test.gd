extends SceneTree
## 空戰效率：飛機是不是有目的地飛，武器有沒有用。 godot --headless -s tests/fight_test.gd
##   對敵：和目標距離 4 公里內時，機頭朝著目標 45 度內的時間比例
##   花招：做特殊機動的時間比例，太高就是亂動
##   首發：第一枚飛彈的發射距離；命中：飛彈命中率；擊落：每分鐘雙方被擊落幾架

func _init() -> void:
	for team in 2:
		var n := 0
		var onto := 0
		var trick := 0
		var first := 0.0
		var shots := 0
		var hits := 0
		var downs := 0
		var secs := 0.0
		for s in 6:
			var m := Mission.new()
			m.defend = true
			m.kind = Theater.Kind.AIR_RAID
			m.cap = 2
			m.reserve = 0
			m.aces = 4
			var sim := BattleSim.new(s, m, [0, 0, 0, 1] if team == 0 else [1, 1, 0, 0])
			var opened := false
			while sim.result == BattleSim.Result.ONGOING and sim.time < 90.0:
				sim.step(1.0 / 60.0)
				for e in sim.drain():
					if e.type == "launch":
						shots += 1
						if not opened:
							opened = true
							first += e.who.pos.distance_to(e.target.pos) / 6.0
					hits += int(e.type == "boom")
					downs += int(e.type == "down")
				for f in sim.team_flying(0):
					if f.target and f.target.flying() and f.target.pos.distance_to(f.pos) < 4000.0:
						n += 1
						onto += int(f.fwd().angle_to(f.target.pos - f.pos) < 0.785)
						trick += int(f.move != Fighter.Move.NONE)
			secs += sim.time
			sim.dispose()
		print("%s　對敵 %d%%　花招 %d%%　首發 %d 公尺　命中 %d%%　擊落 %.1f 架/分" % [["ACE", "一般"][team], 100 * onto / n, 100 * trick / n, first, 100 * hits / maxi(shots, 1), downs * 60.0 / secs])
	quit()
