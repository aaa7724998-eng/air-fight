class_name RadioDirector
extends RefCounted
## 把模擬事件變成無線電對話：挑台詞、排優先順序、避免洗頻。

signal line_started(who: String, nick: String, persona: String, text: String, duration: float)

const TOWER := "高塔"
const AWACS := "天眼"
## 事件： [優先度, 同一人同事件的冷卻秒數, 在佇列中的保存秒數]
const RULES := {
	"start": [2, 0.0, 8.0], "shadow": [5, 0.0, 12.0], "clash": [5, 14.0, 4.0], "launch": [3, 3.0, 1.8], "kill": [3, 0.0, 6.0], "kill_multi": [3, 0.0, 6.0],
	"saved": [4, 0.0, 9.0], "tailed": [1, 16.0, 2.5], "missile_in": [1, 14.0, 1.5], "hit": [2, 8.0, 3.0],
	"hp_low": [3, 0.0, 6.0], "panic": [3, 0.0, 5.0], "ack_air": [5, 0.0, 5.0], "ack_strike": [5, 0.0, 5.0], "ack_escort": [5, 0.0, 5.0],
	"ack_withdraw": [5, 0.0, 6.0], "ack_hold": [5, 0.0, 5.0], "adapt_fight": [4, 20.0, 4.0], "adapt_strike": [3, 25.0, 4.0], "request_taken": [5, 0.0, 5.0], "refuse_support": [5, 0.0, 6.0], "refuse_withdraw": [5, 0.0, 6.0],
	"rifle": [3, 6.0, 1.8], "ground_down": [4, 0.0, 4.0], "base_down": [6, 0.0, 9.0], "no_agm": [4, 0.0, 8.0],
	"sam": [2, 12.0, 1.8], "evaded": [2, 9.0, 2.0], "flare": [1, 14.0, 1.2], "take_lead": [6, 0.0, 9.0],
	"lead_cover": [3, 8.0, 3.0], "lead_home": [4, 0.0, 5.0], "ack_retreat": [3, 0.0, 6.0],
	"withdrawn": [2, 0.0, 8.0], "no_missiles": [1, 0.0, 4.0],
	"eject": [6, 0.0, 9.0], "kia": [6, 0.0, 9.0], "ally_eject": [5, 0.0, 12.0], "ally_kia": [5, 0.0, 14.0],
	"alone": [4, 0.0, 14.0], "last_enemy": [2, 0.0, 6.0], "win": [7, 0.0, 30.0], "win_defend": [7, 0.0, 30.0], "draw": [7, 0.0, 30.0],
	"guns": [2, 9.0, 1.2], "low_energy": [0, 30.0, 2.0],
	"chatter": [0, 0.0, 1.0],
}

var sim: BattleSim
var clock := 0.0
var _queue: Array[Dictionary] = []
var _busy_until := 0.0
var _last_said := {}      ## 事件+人 -> 時間
var _recent: Array[String] = []
var _next_chatter := 14.0
var _next_taunt := 13.0    ## 下次敵人在公頻喊話的時間
var _next_muse := 3.0
var _next_war := 18.0      ## 下次地面、艦隊或友軍插話的時間
var _last_plan := -20.0
var _next_ask := 9.0       ## 下次有人向沉默隊長問話的時間
var _seq := 0


func _init(battle: BattleSim) -> void:
	sim = battle


func handle(e: Dictionary) -> void:
	var type: String = e.type
	if e.who and e.who.npc:           # 正規軍不上精英頻道
		return
	_enemy(type, e)
	_war(type, e)
	if type == "order":
		var at: String = "，目標%s" % e.group if e.group != "" and e.order == Squad.Cmd.ATTACK else ("，保護%s" % e.group if e.group != "" and e.order == Squad.Cmd.COVER else "")
		var text: String = ["%s，原地待命。", "%s，攻擊%s！", "%s，掩護%s！", "%s全隊，撤退！"][e.order].replace("%s！", "！" if at == "" else "！") % e.squad
		if at != "":
			text = text.trim_suffix("！") + at + "！"
		_push(TOWER, "", "tower", text, 8, 4.0, 0.0)
		return
	if type == "start":
		if sim.mission.airship > 0:
			_push("蒼穹號", "", "vet", "空中戰艦蒼穹號進入戰區。各位，到我的影子裡來。", 5, 14.0, 3.0)
		if sim.mission.awacs > 0:
			_push(AWACS, "", "care", "這裡是預警機天眼，已就位。整片天空我都看得到，放心飛。", 5, 12.0, 1.0)
		for sq in sim.squads:      # 每個小隊的隊長報到
			var talkers := sq.members.filter(func(f: Fighter) -> bool: return not f.quiet)
			if sq.team == 0 and sq.index < BattleSim.REGULAR and not talkers.is_empty():
				_say("start", talkers[0], e)
		_warn_shadow(sim.squads.filter(func(q: Squad) -> bool: return q.team == 1 and q.launch_at < 0.0))
		return
	if type == "reinforce":
		_push(TOWER, "", "tower", ("注意，%s隊起飛了！" if sim.launcher() else "注意，敵方增援%s隊趕到！") % e.group, 5, 6.0, 0.0)
		_warn_shadow(sim.squads.filter(func(q: Squad) -> bool: return q.name == e.group))
	elif type == "runway_down":
		_push(TOWER, "", "tower", "確認航空母艦沉沒，艦載機飛不起來了。" if sim.mission.kind == Theater.Kind.FLEET else "確認跑道癱瘓，敵方增援上不來了。", 5, 8.0, 0.0)
	elif type == "base_down":
		_push(TOWER, "", "tower", "目標全部達成！要返航還是繼續打，由你決定。", 5, 9.0, 1.0)
	elif type == "rail_charge":
		_push(TOWER, "", "tower", "軌道砲正在充能，瞄準%s！改變航向！" % e.who.callsign, 5, 2.5, 0.0)
	elif type == "airship_down":
		_push(TOWER, "", "tower", "蒼穹號受損嚴重，正在脫離戰場！", 6, 6.0, 0.0)
	elif type == "support_call":
		_push(TOWER, "", "tower", "轟炸機編隊出發，抵達目標要半分鐘。清掉防空、護送它們！" if e.kind == BattleSim.Support.BOMB else "遠程飛彈鎖定完成，五秒後齊射！", 6, 5.0, 0.0)
	elif type == "tailed" and sim.mission.awacs > 0 and e.who.team == 0 and not e.who.quiet and clock - _last_said.get("awacs", -99.0) > 14.0:
		_last_said["awacs"] = clock
		_push(AWACS, "", "care", ["%s，六點鐘方向有敵機。", "%s，有人盯上你了，注意後方。", "%s，敵機在你背後，建議急轉。"].pick_random() % e.who.callsign, 3, 2.5, 0.0)
	elif type == "tired":
		_push(TOWER, "", "tower", "SHADOW 22 跟不上了！就是現在！", 6, 4.0, 0.0)
	elif type == "breach":
		_push(TOWER, "", "tower", "%s突破防線！" % e.group, 5, 3.0, 0.0)
	elif type == "icbm":
		_push(TOWER, "", "tower", "洲際飛彈升空了……我們失敗了。", 7, 30.0, 0.0)
	elif type == "homebound":
		_push(TOWER, "", "tower", "任務完成。全隊返航，辛苦了。", 6, 9.0, 0.0)
	elif type == "bomber_down":
		_push(TOWER, "", "tower", "一架轟炸機被擊落！需要護航！", 5, 4.0, 0.0)
	if type == "withdrawn" and sim.done:
		return
	if type == "lose":
		if sim.fighters.any(func(f: Fighter) -> bool: return f.fate == Fighter.Fate.WITHDRAWN):
			_push(TOWER, "", "tower", "全隊已脫離，任務中止。人回來就好。", 7, 30.0, 0.0)
			return
		_push(TOWER, "", "tower", "……全隊請回答。任何人，請回答。", 7, 30.0, 2.0)
		return
	if type in ["eject", "kia"]:   # 離開的人不會再說原本排隊中的話
		_queue = _queue.filter(func(q: Dictionary) -> bool: return q.who != e.who.callsign)
	if e.who and e.who.team == 0 and RULES.has(type):
		_say(type, e.who, e)


## 高塔點名 SHADOW，再由一位隊友反應
func _warn_shadow(list: Array) -> void:
	for q: Squad in list:
		var n := q.members[0].shadow
		if n == 0:
			continue
		_push(TOWER, "", "tower", "全機警戒！是 SHADOW 22！" if n == Mission.TOP_SHADOW else "警告，確認 SHADOW %d 編隊！" % n, 6, 10.0, 0.5)
		var mates := sim.team_flying(0).filter(func(f: Fighter) -> bool: return not f.quiet)
		if not mates.is_empty():
			_say("shadow", mates.pick_random(), {"target": q.members[0]})
		return


func update(dt: float) -> void:
	clock += dt
	if clock > _next_war and sim.result == BattleSim.Result.ONGOING:
		_next_war = clock + randf_range(13.0, 20.0)
		_side_talk()
	if clock > _next_muse and sim.result == BattleSim.Result.ONGOING and not sim.done and not sim.is_duel:
		_next_muse = clock + randf_range(24.0, 36.0)
		var ours := sim.team_flying(0).size()
		var foes := sim.team_flying(1).size()
		_muse("start" if clock < 12.0 else ("losing" if foes * 2 < ours else ("winning" if ours * 2 < foes else "calm")), "", 3)
	if clock > _next_taunt and sim.result == BattleSim.Result.ONGOING and not sim.done:
		_next_taunt = clock + randf_range(20.0, 30.0)
		_taunt()
	if clock > _next_ask and sim.result == BattleSim.Result.ONGOING:
		_next_ask = clock + randf_range(14.0, 22.0)
		var askers := sim.team_flying(0).filter(func(f: Fighter) -> bool: return f.voice != "")
		if not askers.is_empty():
			_ask(askers[randi() % askers.size()])
	if clock < _busy_until:
		return
	_queue = _queue.filter(func(q: Dictionary) -> bool: return q.expire > clock)
	var best := {}
	for q in _queue:
		if q.ready <= clock and (best.is_empty() or q.prio > best.prio or (q.prio == best.prio and q.seq < best.seq)):
			best = q
	if best.is_empty():
		if _queue.is_empty() and clock > _next_chatter and sim.result == BattleSim.Result.ONGOING:
			_next_chatter = clock + 12.0
			var pool := sim.team_flying(0).filter(func(f: Fighter) -> bool: return not f.in_danger() and not f.quiet)
			if not pool.is_empty():
				_say("chatter", pool[randi() % pool.size()], {})
		return
	_queue.erase(best)
	var dur := clampf(0.75 + best.text.length() * 0.085, 1.1, 3.4)
	_busy_until = clock + dur + 0.15
	_next_chatter = maxf(_next_chatter, clock + 9.0)
	line_started.emit(best.who, best.nick, best.persona, best.text, dur)
	if best.has("reply"):         # 問完才輪到他回答，不會答非所問
		var f: Fighter = best.reply[0]
		if f.flying() and best.reply[1] != "":
			_push(f.callsign, f.nick, f.persona, best.reply[1], 5, 5.0, 0.0)
			_queue.back().prio = 9        # 緊接著說，誰都不能插隊
			if best.reply.size() > 2:
				_queue.back()["reply"] = best.reply[2]


func idle() -> bool:
	return _queue.is_empty() and clock >= _busy_until


## 挑一句最近沒講過的
func _fresh(pool: Array) -> String:
	var left := pool.filter(func(l: String) -> bool: return l not in _recent)
	var line: String = (left if not left.is_empty() else pool).pick_random()
	_recent.append(line)
	if _recent.size() > 60:
		_recent.pop_front()
	return line


func _talker() -> Fighter:
	var pool := sim.team_flying(0).filter(func(f: Fighter) -> bool: return not f.quiet)
	return null if pool.is_empty() else pool.pick_random()


## 隊友接一句話
func _echo(text: String, prio: int, delay: float) -> void:
	var f := _talker()
	if f:
		_push(f.callsign, f.nick, f.persona, text, prio, 6.0, delay)


## 戰局變化：敵方調度、突發狀況、階段推進
func _war(type: String, e: Dictionary) -> void:
	match type:
		"enemy_plan":
			var urgent: bool = e.plan in [Squad.Plan.PULL_OUT, Squad.Plan.SCREEN, Squad.Plan.PIN, Squad.Plan.STANDBY]
			if clock - _last_plan < (4.5 if urgent else 7.5) or not WarLines.COMMAND.has(e.plan) or clock < 5.0:
				return
			_last_plan = clock
			var fill := func(l: String) -> String:
				return l.replace("{s}", e.squad.name).replace("{g}", e.group if e.group != "" else "他們").replace("{p}", sim.mission.base_name)
			var order: String = fill.call(_fresh(WarLines.COMMAND[e.plan]))
			if e.avoid != "":
				order += _fresh(WarLines.AVOID).replace("{a}", e.avoid)
			_push("敵軍指揮官", "", "enemy", order, 5, 8.0, 0.0)
			var chief: Fighter = e.squad.leader()
			if randf() < 0.55:
				_push(chief.callsign if chief else e.squad.name, "", "enemy", fill.call(_fresh(WarLines.COPY[e.plan])), 4, 7.0, 0.4)
			if WarLines.READ.has(e.plan) and randf() < 0.6:
				_echo(fill.call(_fresh(WarLines.READ[e.plan])), 3, 1.5)
		"twist":
			var set_: Array = WarLines.TWIST[e.kind]
			_push(TOWER, "", "tower", set_[0], 7, 8.0, 0.0)
			_echo(_fresh(set_.slice(1)), 5, 1.0)
		"boss_in":
			_push("王牌" + e.name, "", "enemy", _fresh(EnemyLines.BOSS[e.id]["in"]), 7, 9.0, 0.0)
			_muse("boss", e.name, 5)
			_push(TOWER, "", "tower", "確認敵方王牌「%s」！小心應付！" % e.name, 6, 9.0, 0.5)
		"wave":
			if e.team == 0:
				_push("友軍", "", "care", _fresh(WarLines.WAVE).replace("{p}", e.from), 6, 8.0, 0.0)
			else:
				_push(TOWER, "", "tower", "注意，敵軍增援從%s方向接近！" % e.from, 6, 8.0, 0.0)
		"front_call":
			_push(TOWER, "", "tower", "%s戰線同時遭到攻擊！能不能分一隊過去？" % e.name, 7, 9.0, 0.0)
		"slaughter":
			_push("友軍", "", "care", _fresh(WarLines.SLAUGHTER).replace("{n}", e.who.callsign).replace("{c}", str(e.count)), 6, 7.0, 0.0)
			var pal: Fighter = sim._any_ally(null)
			if pal and not pal.quiet:
				_push(pal.callsign, pal.nick, pal.persona, _fresh(WarLines.AVENGE), 4, 7.0, 0.6)
		"eject":
			if e.who.wind:
				_muse("ace_down", "", 6)
		"asset_down":
			_muse("asset", Ground.TYPES[e.kind][0], 5)
			_push(TOWER, "", "tower", e.text, 7, 8.0, 0.0)
		"shielded":
			if e.told:
				_push(TOWER, "", "tower", "飛彈被攔截！先拆掉反飛彈的，不然打不進去！", 7, 8.0, 0.0)
		"op_stage":                   # 總部下命令，副隊長代替燕子回話
			if clock > 2.0:
				_push(TOWER, "", "tower", "第%s項，%s。%s！" % [["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"][mini(e.index, 9)], e.title, e.why], 8, 9.0, 0.0)
				var chief: Fighter = sim._any_ally(null)
				if chief and not chief.quiet:
					_push(chief.callsign, chief.nick, chief.persona, _fresh(WarLines.OP_GO), 5, 8.0, 0.5)
		"op_done":
			_push(TOWER, "", "tower", _fresh(WarLines.OP_DONE).replace("{t}", e.title), 7, 7.0, 0.0)
		"special":
			var own: bool = e.who.team == 0
			if own and e.who.quiet:
				return
			var pool: Dictionary = WarLines.SPECIAL_ALLY if own else WarLines.SPECIAL_FOE
			_push(e.who.callsign, e.who.nick if own else "", e.who.persona if own else "enemy", _fresh(pool[e.kind]), 5, 4.0, 0.0)
		"shield", "snipe", "charge":
			var gap: float = {"shield": 9.0, "snipe": 16.0, "charge": 18.0}[type]
			if not e.get("saved", false) and clock - _last_said.get(type, -99.0) < gap:
				return
			_last_said[type] = clock
			var lines: Array = WarLines.SHIELD_SAVE if e.get("saved", false) else {"shield": WarLines.SHIELD, "snipe": WarLines.SNIPE, "charge": WarLines.CHARGE}[type]
			_push(e.who.callsign, e.who.nick, e.who.persona, _fresh(lines).replace("{g}", e.get("group", "")), 6 if e.get("saved", false) else 4, 4.0, 0.0)
		"superior":
			_push(TOWER, "", "tower", _fresh(WarLines.SUPERIOR).replace("{t}", e.title.trim_prefix("摧毀").trim_prefix("擊落")), 7, 7.0, 0.0)
		"unleash":
			_echo(_fresh(WarLines.RUSH_GO), 7, 0.4)
		"rush":
			if e.phase == BattleSim.Rush.DIVE:
				_echo(_fresh(WarLines.RUSH_DIVE), 5, 0.0)
		"rush_end":
			if e.broken:
				_echo(_fresh(WarLines.RUSH_BROKEN), 6, 0.0)
		"last_stand":
			_push("ACE2", "雨傘", "care", "燕子！……後座的，你們還在嗎？回答我！", 8, 6.0, 0.0)
		"marked":                     # 後座標了目標，燕子偶爾會應一聲
			if clock - _last_said.get("marked", -99.0) > 11.0 and randf() < 0.6:
				_last_said["marked"] = clock
				_push(e.who.callsign, e.who.nick, e.who.persona, "是。", 5, 2.5, 0.15)
		"rearm", "rearmed":
			if e.who and not e.who.quiet:
				_push(e.who.callsign, e.who.nick, e.who.persona, _fresh(WarLines.REARM if type == "rearm" else WarLines.REARMED), 4, 6.0, 0.0)
		"diverted":
			if e.who and not e.who.quiet:
				_push(e.who.callsign, e.who.nick, e.who.persona, "收到，我們轉往%s！這裡交給你們了！" % e.name, 6, 7.0, 0.0)
		"bad_intel":
			_push(TOWER, "", "tower", _fresh(WarLines.BAD_INTEL), 7, 8.0, 0.0)
			_echo(_fresh(WarLines.BAD_REPLY), 5, 1.0)
		"phase":
			_push(TOWER, "", "tower", e.text + "！", 6, 7.0, 0.0)
			_echo(_fresh(WarLines.PHASE), 2, 1.5)
		"request":
			_push(e.name, "", "rookie", _fresh(WarLines.REQUEST).replace("{g}", e.foe), 6, 7.0, 0.0)
		"request_done":
			_push(e.name, "", "care", _fresh(WarLines.THANKS), 5, 7.0, 0.5)
		"request_failed":
			_push(e.name, "", "rookie", _fresh(WarLines.TOO_LATE), 5, 7.0, 0.5)
		"base_down":
			_push("敵軍指揮官", "", "enemy", _fresh(WarLines.ENEMY.done).replace("{p}", sim.mission.base_name), 5, 8.0, 2.0)


## 地面、艦隊、友軍和敵方基層輪流插話，讓人感覺不只有自己在打
func _side_talk() -> void:
	var options := []
	var tanks := sim.column_left()
	if tanks > 0 and sim.mission.kind == Theater.Kind.PUSH:
		options.append(["地面縱隊", "vet", WarLines.GROUND.tank_low if tanks <= 3 else WarLines.GROUND.tank])
	if sim.grounds.any(func(g: Ground) -> bool: return g.team == 0 and g.place == "sea" and g.alive()):
		options.append(["艦隊", "tower", WarLines.GROUND.ship])
	if sim.phase == 1:
		options.append(["空降部隊", "rookie", WarLines.GROUND.drop])
		options.append(["空降部隊", "rookie", WarLines.GROUND.drop])
	if sim.fighters.any(func(f: Fighter) -> bool: return f.npc and f.team == 0 and f.flying()):
		options.append(["友軍", "care", WarLines.GROUND.regular])
	if sim.enemy_grounds():
		options.append(["敵方地面", "enemy", WarLines.ENEMY.ground])
	if sim.bounty > 60:
		options.append(["敵機", "enemy", WarLines.ENEMY.loss])
	var f := _talker()
	if f:
		var chat: Array = WarLines.CHAT.get(f.voice, WarLines.CHAT.get(f.persona, []))
		if not chat.is_empty():
			options.append([f.callsign, f.persona, chat, f.nick])
	if options.is_empty():
		return
	var o: Array = options.pick_random()
	_push(o[0], o[3] if o.size() > 3 else "", o[1], _fresh(o[2]), 2, 5.0, 0.0)


## 敵人在公頻上對戰況的反應；一般敵機話少一點，免得蓋過自己人
func _enemy(type: String, e: Dictionary) -> void:
	var f: Fighter = e.who
	var t: Fighter = e.get("target")
	if type == "kill_multi":
		type = "kill"
	elif type == "clash":             # 事件的主角是被逼退的 ACE，開口的是 22
		f = e.target
		t = e.who
	elif type == "base_down":
		var left := sim.team_flying(1)
		f = null if left.is_empty() else left.pick_random()
	if f == null or f.team != 1 or not EnemyLines.LINES.has(type):
		return
	if f.boss > 0 and EnemyLines.BOSS[f.boss].has(type):      # 王牌有自己的話
		_push(f.callsign, "", "enemy", _fill(_fresh(EnemyLines.BOSS[f.boss][type]), "{t}", t.callsign if t else "你"), 7, 7.0, 0.0)
		return
	var voice := EnemyLines.voice(f)
	var pool: Array = EnemyLines.LINES[type].get(voice, []).filter(func(l: String) -> bool: return l not in _recent)
	var key := "enemy_" + type + voice
	if pool.is_empty() or clock - _last_said.get(key, -999.0) < 12.0 or randf() > {"grunt": 0.3, "shadow": 0.6, "shadow22": 1.0}[voice]:
		return
	_last_said[key] = clock
	var line: String = pool.pick_random()
	_recent.append(line)
	_push(f.callsign, "", "enemy", _fill(_fill(line, "{me}", f.callsign), "{t}", t.callsign if t else "你"), 6 if voice == "shadow22" else 3, 6.0, 0.0)


## 公頻對嗆：敵人先開口，我方隊友回嘴；只有燕子在時沒人回
func _taunt() -> void:
	var foes := sim.team_flying(1)
	if foes.is_empty():
		return
	foes.sort_custom(func(a: Fighter, b: Fighter) -> bool: return (a.shadow if a.shadow else 9999) < (b.shadow if b.shadow else 9999))
	var f: Fighter = foes[0] if foes[0].shadow and randf() < 0.7 else foes.pick_random()      # 有 SHADOW 在場就輪不到別人說話
	var voice := EnemyLines.voice(f)
	var mates := sim.team_flying(0).filter(func(m: Fighter) -> bool: return not m.quiet)
	if mates.is_empty():
		var pool: Array = EnemyLines.DUELS.alone.filter(func(d: Array) -> bool: return d[0] == voice and d[1] not in _recent)
		if not pool.is_empty():
			var said: Array = pool.pick_random()
			_recent.append(said[1])
			_push(f.callsign, "", "enemy", said[1], 4, 5.0, 0.0)
		return
	var options := []                 # 只挑現場有人接得上話的
	for d: Array in EnemyLines.DUELS[voice]:
		for m: Fighter in mates:
			var id := m.voice if d[1].has(m.voice) else ("" if m.voice != "" else m.persona)
			if d[1].has(id) and d[0] not in _recent:
				options.append([d[0], m, d[1][id]])
	if options.is_empty():
		return
	var o: Array = options.pick_random()
	_recent.append(o[0])
	_push(f.callsign, "", "enemy", o[0], 4, 5.0, 0.0)
	_queue.back()["reply"] = [o[1], o[2]]


## 隊友向沉默的隊長問話；答案照當下的實際情況
func _ask(asker: Fighter) -> bool:
	var quiet := sim.team_flying(0).filter(func(f: Fighter) -> bool: return f.quiet)
	if quiet.is_empty():
		return false
	var f: Fighter = quiet[0]
	var truth := {"yes": true, "no": false, "kills": f.kills > 0, "strike": f.squad.order == Squad.Order.STRIKE,
		"tailed": f.threat != null, "empty": f.missiles == 0, "few": sim.team_flying(1).size() <= 3,
		"ahead": f.kills > asker.kills}
	var pool := AceLines.ASKS.filter(func(a: Array) -> bool: return a[0] == asker.voice)
	if pool.is_empty():
		return false
	var fresh := pool.filter(func(a: Array) -> bool: return a[1] not in _recent)
	var a: Array = (fresh if not fresh.is_empty() else pool).pick_random()
	_recent.append(a[1])
	var yes: bool = truth[a[2]]
	_push(asker.callsign, asker.nick, asker.persona, _fill(a[1], "{n}", f.nick).replace("機場", sim.mission.word()), 4, 5.0, 0.0)
	_queue.back()["reply"] = [f, "是。" if yes else "不是。", [asker, (a[3] if yes else a[4]).replace("機場", sim.mission.word())]]
	return true


func _say(type: String, f: Fighter, e: Dictionary) -> void:
	if type == "clash":           # 被逼退的人不說話，由旁邊的隊友驚呼
		var near := sim.team_flying(0).filter(func(m: Fighter) -> bool: return m != f and not m.quiet)
		if near.is_empty():
			return
		f = near.pick_random()
	if f.quiet:                   # 隊長不開口，由副隊長代為回報；單飛時就沒人說話
		if not (type.begins_with("ack_") or type in ["win", "win_defend", "base_down", "lead_cover", "ally_eject", "ally_kia"]):
			return
		var mates := f.squad.active().filter(func(m: Fighter) -> bool: return not m.quiet and m != e.get("other"))
		if mates.is_empty():
			return
		f = mates[0]
	var rule: Array = RULES[type]
	var key := type + f.callsign
	if rule[1] > 0.0 and clock - _last_said.get(key, -999.0) < rule[1]:
		return
	var text := pick(type, f, e)
	if text == "":
		return
	_last_said[key] = clock
	# 有人陣亡後，留一段沉默再讓隊友開口
	_push(f.callsign, f.nick, f.persona, text, rule[0], rule[2], 3.2 if type == "ally_kia" else 0.0)


## 敵軍指揮官自己說話
func _muse(key: String, thing: String, prio: int) -> void:
	_push("敵軍指揮官", "", "enemy", _fresh(WarLines.MUSING[key]).replace("{g}", thing), prio, 7.0, 0.3)


func _push(who: String, nick: String, persona: String, text: String, prio: int, keep: float, delay: float) -> void:
	_seq += 1
	_queue.append({"who": who, "nick": nick, "persona": persona, "text": text, "prio": prio, "expire": clock + delay + keep,
		"ready": clock + delay, "seq": _seq})
	if prio >= 6:   # 重要台詞插隊，清掉閒聊
		_busy_until = minf(_busy_until, clock + 0.25)
		_queue = _queue.filter(func(q: Dictionary) -> bool: return q.prio >= 2)


func pick(type: String, f: Fighter, e: Dictionary) -> String:
	var table: Dictionary = RadioLines.LINES.get(type, {})
	var own: Array = AceLines.LINES.get(type, {}).get(f.voice, [])
	var lines: Array = own if not own.is_empty() else table.get(f.persona, table.get("*", []))
	var other: Fighter = e.get("other")
	var plain: Array[String] = []
	var special: Array[String] = []
	for l: Variant in lines:
		if own.is_empty() and f.squad.index != 0 and _named(l if l is String else l[1]):
			continue
		if l is String:
			plain.append(l)
		elif _match(l[0], f, other):
			special.append(l[1])
	var pool := plain
	if not special.is_empty() and (plain.is_empty() or randf() < 0.75):
		pool = special
	var fresh := pool.filter(func(s: String) -> bool: return s not in _recent)
	if fresh.is_empty():
		fresh = pool
	if fresh.is_empty():
		return ""
	var raw: String = fresh[randi() % fresh.size()]
	_recent.append(raw)
	if _recent.size() > 30:
		_recent.pop_front()
	var t: Fighter = e.get("target")
	raw = raw.replace("{g}", e.get("group", "")).replace("機場", sim.mission.word())
	raw = _fill(_fill(raw, "{me}", f.callsign), "{n}", other.nick if other else "兄弟")
	return _fill(_fill(raw, "{t}", t.callsign if t else "敵機"), "{o}", other.callsign if other else "隊友")


func _named(text: String) -> bool:
	return "隊長" in text or BattleSim.ROSTER[0].any(func(p: Dictionary) -> bool: return p.nick in text)


## 代入名字。名字結尾是中文時，去掉台詞裡的排版空格
func _fill(text: String, key: String, name: String) -> String:
	text = text.replace(" " + key, key)
	if name.unicode_at(name.length() - 1) > 127:
		text = text.replace(key + " ", key)
	return text.replace(key, name)


func _match(cond: String, f: Fighter, other: Fighter) -> bool:
	for c in cond.split(" "):
		var ok := false
		if c == "hurt":
			ok = f.hp <= 35.0
		elif c == "k2":
			ok = f.kills >= 2
		elif c == "k3":
			ok = f.kills >= 3
		elif c == "owed":
			ok = other != null and f.saved_by == other
		elif c == "few":
			ok = f.squad.active().size() <= 2
		elif c.begins_with("up:"):
			ok = f.squad.active().any(func(a: Fighter) -> bool: return a != f and a.persona == c.substr(3))
		elif c.begins_with("o:"):
			ok = other != null and other.persona == c.substr(2) and other.squad == f.squad
		if not ok:
			return false
	return true
