extends SceneTree
## ACE 隊：不會被擊落、單機就能打下機場、守不住也會輸，以及歸隊與招募的規則。
## godot --headless -s tests/ace_test.gd

var bad := 0


func _init() -> void:
	for s in 3:
		var m := Mission.generate(_rng(s), 2)
		m.aces = 1
		var sim := _play(s, m, [0, 0, 0, Squad.Order.STRIKE])
		var f := sim.fighters[0]
		_check(sim.result == BattleSim.Result.WIN and f.hp == 100.0, "單機打下強敵機場，毫髮無傷 (%d 秒)" % sim.time)
		sim.dispose()
	# 掉頭：原地把機頭甩向後方要多久，途中不掉高度
	var d := BattleSim.new(1, null, [0, 0, 0, 1])
	var a := d.fighters[0]
	a.speed = 600.0
	var from := a.pos
	var back := a.basis.z
	var t := 0.0
	while a.fwd().angle_to(back) > 0.1 and t < 5.0:
		d._fly_wind(a, back, 1.0, 1.0 / 60.0)
		t += 1.0 / 60.0
	_check(t < 1.0 and a.pos.y > from.y - 60.0, "%.2f 秒內掉頭，不掉高度" % t)
	d.dispose()
	var swarm := Mission.new()
	swarm.defend = true
	swarm.cap = 4
	swarm.reserve = 0
	swarm.skill = 0.65
	swarm.aces = 1
	var lost := _play(5, swarm, [0, 0, 0, 1])
	_check(lost.result == BattleSim.Result.LOSE and lost.fighters[0].flying(), "一個人守不住四隊敵機，但人活著")
	lost.dispose()
	var c := Campaign.start(1, 1)
	c.funds = 5000
	_check(c.aces() == 1 and not c.hire(0) and not c.available(0), "開局只有一人，還不能招募")
	for i in 6:
		c._win()
	_check(c.aces() == 4 and c.hire(0) and c.available(0) and c.funds == 4800, "六勝後到齊，可以招募")
	quit(1 if bad else 0)


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func _play(s: int, m: Mission, roles: Array) -> BattleSim:
	var sim := BattleSim.new(s, m, roles)
	while sim.result == BattleSim.Result.ONGOING:
		sim.step(1.0 / 60.0)
		sim.drain()
	return sim


func _check(ok: bool, what: String) -> void:
	bad += int(not ok)
	print(("PASS " if ok else "FAIL ") + what)
