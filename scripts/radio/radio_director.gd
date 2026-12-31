class_name RadioDirector
extends RefCounted
## 把模擬事件變成無線電對話：挑台詞、排優先順序、避免洗頻。

signal line_started(who: String, nick: String, persona: String, text: String, duration: float)

const TOWER := "高塔"
## 事件： [優先度, 同一人同事件的冷卻秒數, 在佇列中的保存秒數]
const RULES := {
	"start": [2, 0.0, 8.0], "shadow": [5, 0.0, 12.0], "clash": [5, 14.0, 4.0], "launch": [3, 3.0, 1.8], "kill": [3, 0.0, 6.0], "kill_multi": [3, 0.0, 6.0],
	"saved": [4, 0.0, 9.0], "tailed": [1, 16.0, 2.5], "missile_in": [1, 14.0, 1.5], "hit": [2, 8.0, 3.0],
	"hp_low": [3, 0.0, 6.0], "panic": [3, 0.0, 5.0], "ack_air": [5, 0.0, 5.0], "ack_strike": [5, 0.0, 5.0], "ack_escort": [5, 0.0, 5.0],
	"ack_withdraw": [5, 0.0, 6.0], "refuse_support": [5, 0.0, 6.0], "refuse_withdraw": [5, 0.0, 6.0],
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
var _next_ask := 9.0       ## 下次有人向沉默隊長問話的時間
var _seq := 0


func _init(battle: BattleSim) -> void:
	sim = battle


func handle(e: Dictionary) -> void:
	var type: String = e.type
	if type == "order":
		var text: String = ["", "%s，纏住敵機！" % e.squad, "%s，去打機場！" % e.squad, "%s，掩護%s！" % [e.squad, e.group],
			"%s全隊，撤退！" % e.squad][e.order]
		_push(TOWER, "", "tower", text, 8, 4.0, 0.0)
		return
	if type == "start":
		for sq in sim.squads:      # 每個小隊的隊長報到
			var talkers := sq.members.filter(func(f: Fighter) -> bool: return not f.quiet)
			if sq.team == 0 and not talkers.is_empty():
				_say("start", talkers[0], e)
		_warn_shadow(sim.squads.filter(func(q: Squad) -> bool: return q.team == 1 and q.launch_at < 0.0))
		return
	if type == "reinforce":
		_push(TOWER, "", "tower", "注意，%s隊從機場起飛！" % e.group, 5, 6.0, 0.0)
		_warn_shadow(sim.squads.filter(func(q: Squad) -> bool: return q.name == e.group))
	elif type == "runway_down":
		_push(TOWER, "", "tower", "確認跑道癱瘓，敵方增援上不來了。", 5, 8.0, 0.0)
	elif type == "base_down":
		_push(TOWER, "", "tower", "任務完成。全隊返航，辛苦了。", 5, 9.0, 1.0)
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
			if best.reply.size() > 2:
				_queue.back()["reply"] = best.reply[2]


func idle() -> bool:
	return _queue.is_empty() and clock >= _busy_until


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
	_push(asker.callsign, asker.nick, asker.persona, _fill(a[1], "{n}", f.nick), 4, 5.0, 0.0)
	_queue.back()["reply"] = [f, "是。" if yes else "不是。", [asker, a[3] if yes else a[4]]]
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
	raw = raw.replace("{g}", e.get("group", ""))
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
