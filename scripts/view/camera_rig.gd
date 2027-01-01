class_name CameraRig
extends RefCounted
## 鏡頭。玩家是旁觀的指揮官，不是飛行員，所以預設是「導播」：
## 鏡頭軸線對準「主角 → 對手」，並依戰況換鏡位，而不是黏在機尾看機頭方向。

enum Mode { DIRECTOR, CHASE, COCKPIT }
enum Shot { DUEL, REAR, SIDE, FLYBY, MISSILE, COCKPIT, WRECK, STUNT, POD, HERO }

const MODE_NAMES := ["導播", "追尾", "座艙"]
const SCREEN := Vector3(0, 0.975, -2.55)      ## 後座中央螢幕（機體座標）
const HEAD_YAW := 2.55          ## 頭加上身體最多能往後轉的角度
const HEAD_SPEED := {"vet": 4.5, "rookie": 8.0, "ace": 6.0, "care": 5.0}

var sim: BattleSim
var cam: Camera3D
var view: BattleView
var mode := Mode.DIRECTOR
var shot := Shot.DUEL
var subject: Fighter
var follow: Fighter             ## 玩家指定的人；null = 自動挑
var head := Quaternion.IDENTITY ## 飛行員頭部相對機身的朝向
var gazing_at := "前方"
var slow_t := 0.0               ## 新手教學時放慢的剩餘秒數
var back_seat := false          ## 玩家是副駕：從後座看，視線跟著標定的目標
var third := false              ## 機外第三人稱
var _off := Vector2.ZERO        ## 手指撥開的角度（左右、上下），放手後慢慢回正
var _sight_dir := Vector3.FORWARD    ## 頭現在看的方向（機體座標）
var _glance := Vector3.ZERO     ## 暫時瞄一眼的世界方向
var _chase_dir := Vector3.FORWARD
var _eye := Vector3.ZERO        ## 後座眼睛現在的位置（機體座標）
var _side_to := 0.0             ## 往哪一側探頭：-1 左、1 右、0 坐正
var _dive := 0.0                ## 0 坐在座艙、1 眼睛貼到中央螢幕
var _hero_t := 0.0              ## 機外短鏡頭剩餘秒數
var _hero_cd := 20.0
var _hero_side := 1.0
var _aim_yaw := 0.0             ## 準星的世界方位
var _aim_pitch := 0.0
var _idle_t := 9.0              ## 手指多久沒拖了
var _glance_t := 0.0
var _hold_point := Vector3.ZERO ## 導引彈準星黏住的地面點

var _axis := Vector3.FORWARD
var _snap := true
var _shot_t := 0.0
var _orbit := 0.0
var _side := 1.0
var _spot := Vector3.ZERO       ## 固定機位或墜毀點
var _missile: Missile
var _miss_t := 0.0
var why := ""                   ## 特技鏡頭：這個動作是為了什麼
var outcome := ""               ## 做完之後的結果
var cause_at := Vector3.ZERO    ## 起因（咬尾的敵機或飛彈）現在的位置
var _cause: Fighter
var _cause_m: Missile
var _cut_side := Vector3.RIGHT
var _last_stunt := -99.0
var _dt := 0.0
var _drag := Vector2.ZERO
var _drag_idle := 0.0
var _shake := 0.0
var _shoulder := 0.0
var _gaze_who: Fighter          ## 開始看的那架，中途換目標也先看完
var _yaw := 0.0
var _pitch := 0.0
var _yaw_v := 0.0
var _pitch_v := 0.0
var _gaze_t := 0.0
var _gaze := 0                  ## 0 前方 1 目標 2 後方威脅 3 飛彈


func _init(battle: BattleSim, camera: Camera3D, v: BattleView) -> void:
	sim = battle
	cam = camera
	view = v
	subject = sim.fighters[0]
	cam.fov = 60.0


func in_cockpit() -> bool:
	return shot == Shot.COCKPIT and not (back_seat and (third or sim.crew.climbing)) and subject != null and subject.flying()


func set_mode(m: Mode) -> void:
	mode = m
	if shot != Shot.WRECK:
		_begin(_choose_shot())


func set_follow(f: Fighter) -> void:
	follow = f
	if f and f.flying():
		_focus_on(f)


## 手指拖曳：暫時轉動視角，放開 2 秒後自動回正
func drag(delta: Vector2) -> void:
	_drag += Vector2(-delta.x, -delta.y) * 0.0055
	_drag.x = wrapf(_drag.x, -PI, PI)
	_drag.y = clampf(_drag.y, -1.2, 1.2)
	_drag_idle = 0.0


func shake(amount: float) -> void:
	_shake = maxf(_shake, clampf(amount, 0.0, 1.4))


# ---------------------------------------------------------------- 後座武器官的鏡頭

## 手指拖曳：轉頭。放大時動得慢一點
func aim_drag(rel: Vector2) -> void:
	var k := deg_to_rad(cam.fov) / 720.0 * 1.15
	if shot == Shot.POD:
		_aim_yaw -= rel.x * k
		_aim_pitch = clampf(_aim_pitch - rel.y * k, -1.35, 1.25)
	else:
		_off = Vector2(clampf(_off.x - rel.x * k, -2.8, 2.8), clampf(_off.y - rel.y * k, -1.3, 1.3))
	_idle_t = 0.0
	_hero_t = 0.0
	_glance_t = 0.0


func seat_rear() -> bool:
	return sim.crew.aim.dot(subject.fwd()) < 0.0


## 轉頭瞄一眼某個方向（新命令、燕子比手勢），之後自己回來
func look_to(dir: Vector3, secs := 1.5) -> void:
	_hero_t = 0.0
	_glance = dir.normalized()
	_glance_t = secs
	_off = Vector2.ZERO


## 眼睛馬上回到正前方
func look_ahead() -> void:
	_off = Vector2.ZERO
	_glance_t = 0.0


func _dir_of(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func _set_aim(dir: Vector3) -> void:
	_aim_yaw = atan2(-dir.x, -dir.z)
	_aim_pitch = asin(clampf(dir.y, -0.98, 0.98))


## 後座：眼睛固定在飛機上，飛機怎麼滾、畫面就怎麼滾。
## 沒事看正前方；盯住目標時頭跟著它轉；尾砲預設看正後方；手指可以撥開視線。
func _seat_shot(p: Vector3, _dt_: float, real: float, a: float) -> void:
	var c := sim.crew
	var body := view.plane_basis(subject, a)
	_idle_t += real
	_hero_t -= real
	_hero_cd -= real
	_glance_t -= real
	var pod := c.arm == SeatOps.Arm.LASER and not c.climbing and sim.qte.is_empty()
	_dive = move_toward(_dive, 1.0 if pod else 0.0, real / 0.42)
	if _idle_t > 1.4:                 # 放手後回正
		_off = _off.lerp(Vector2.ZERO, 1.0 - exp(-3.2 * real))
	var want := _want_look(c, p, body, a)
	# 頭的轉動：近的話穩穩跟住，差很多就快速轉過去，不會瞬間跳
	var gap := _sight_dir.angle_to(want)
	if gap > 3.0:                     # 幾乎正對面：從側邊轉，不要翻過頭頂
		want = Vector3.RIGHT if _sight_dir.x >= 0.0 else Vector3.LEFT
	_sight_dir = _sight_dir.slerp(want, 1.0 - exp(-(10.0 if gap < 0.5 else 7.0) * real)).normalized()
	c.belly = _sight_dir.y < (0.06 if c.belly else -0.04)
	_lean_to(_sight_dir, real)
	if pod:
		c.eye = p - body.y * 7.0
		_pod_aim(c)
	else:
		_hold_point = Vector3.ZERO
		c.eye = p + body * (_eye * BattleView.PLANE_SCALE)
		c.aim = body * _sight_dir
		_set_aim(c.aim)
	# 看頭頂或腳下時，用機身前後方向當上方，畫面才不會打轉
	var k := smoothstep(0.8, 0.97, absf(_sight_dir.y))
	var up := Vector3.UP.lerp(Vector3(0, 0, signf(_sight_dir.y)), k).normalized()
	head = Basis.looking_at(_sight_dir, up).get_rotation_quaternion()
	var want_fov := 68.0
	if shot == Shot.HERO:
		_hero_shot(p, real)
		return
	if shot == Shot.POD:
		cam.global_position = c.eye
		cam.global_basis = Basis.looking_at(c.aim, Vector3.UP if absf(c.aim.y) < 0.97 else body.z)
		want_fov = clampf(rad_to_deg(900.0 / maxf(c.eye.distance_to(sim.laser_at), 300.0)), 13.0, 34.0)
	elif third or c.climbing:         # 拉升時一定從機外看：飛機往上衝，整片目標在腳下
		_third_shot(p, body, real)
		want_fov = 62.0 + clampf((subject.speed - 250.0) / 300.0, 0.0, 1.0) * 10.0
	else:
		cam.global_position = c.eye if not pod else p + body * (_eye * BattleView.PLANE_SCALE)
		cam.global_basis = body * Basis(head)
		if c.arm == SeatOps.Arm.GUN and c.trigger:
			want_fov = 58.0
		if _dive > 0.0:               # 低頭湊近螢幕
			var d := smoothstep(0.0, 1.0, _dive)
			var face := Basis(Vector3.RIGHT, -0.42)
			var near := Transform3D((body * face).orthonormalized(), p + body * ((SCREEN + face.z * 0.17) * BattleView.PLANE_SCALE))
			cam.global_transform = cam.global_transform.orthonormalized().interpolate_with(near, d)
			want_fov = lerpf(68.0, 56.0, d)
	cam.fov = lerpf(cam.fov, want_fov, 1.0 - exp(-8.0 * real))
	if sim.turret_hot > 0.0:
		_shake = maxf(_shake, 0.16)
	if subject.firing:
		_shake = maxf(_shake, 0.1)
	_apply_shake(real)


func _pilot_ahead() -> bool:
	return _sight_dir.z < -0.75


## 現在該看哪裡（機體座標的方向）
func _want_look(c: SeatOps, p: Vector3, body: Basis, a: float) -> Vector3:
	var inv := body.inverse()
	var base := Vector3(0, -0.03, -1)
	var at: Object = null
	if not sim.qte.is_empty():        # 慢動作：直接看向威脅
		at = sim.qte.who
	elif c.climbing:                  # 拉升：低頭看整片目標
		var list := sim.op.targets() if sim.op else []
		if not list.is_empty():
			base = inv * p.direction_to(list[0].pos)
		elif not c.climb.is_empty():
			base = inv * p.direction_to(c.climb[0].pos)
	elif _glance_t > 0.0:
		base = inv * _glance
	elif c.focus:
		at = c.focus
	elif c.arm == SeatOps.Arm.GUN:
		base = Vector3(0, 0.04, 1)
	if at:
		var q: Vector3 = view.pose(at, a) if at is Fighter else (view.missile_pos(at, a) if at is Missile else at.pos)
		base = inv * p.direction_to(q)
		if c.arm == SeatOps.Arm.GUN and at is Fighter and sim.qte.is_empty():      # 尾砲：視線停在提前量上，扣扳機就打得到
			base = inv * c.lead_for(at)
	base = base.normalized()
	if _off == Vector2.ZERO:
		return base
	var side := base.cross(Vector3.UP)
	side = Vector3.RIGHT if side.length() < 0.05 else side.normalized()
	return base.rotated(side, _off.y).rotated(Vector3.UP, _off.x).normalized()


## 導引彈的準星黏在地面那一點，飛機動它也不動
func _pod_aim(c: SeatOps) -> void:
	if _hold_point != Vector3.ZERO and _idle_t > 0.02:
		_set_aim(c.eye.direction_to(c.focus.pos if c.focus is Ground and c.focus.alive() and _idle_t > 0.6 else _hold_point))
	elif _hold_point == Vector3.ZERO and c.focus is Ground:
		_set_aim(c.eye.direction_to(c.focus.pos))
	c.aim = _dir_of(_aim_yaw, _aim_pitch)
	_hold_point = sim.laser_at if _idle_t > 0.25 and sim.laser_at != Vector3.ZERO else c.eye + c.aim * maxf(c.eye.distance_to(sim.laser_at), 300.0)


## 第三人稱：沒盯人時跟在機尾；盯住目標時自己的飛機在前景、目標在畫面中央
func _third_shot(p: Vector3, body: Basis, real: float) -> void:
	var dir := body * _sight_dir
	_chase_dir = _chase_dir.slerp(dir, 1.0 - exp(-9.0 * real)).normalized() if _chase_dir.dot(dir) > -0.98 else dir
	var up := Vector3.UP.lerp(body.y, 0.55).normalized()
	if absf(up.dot(_chase_dir)) > 0.96:
		up = body.z
	var at := p - _chase_dir * 40.0 + up * 11.0
	if sim.crew.climbing:             # 飛機放低一點，別擋住要鎖的目標
		at = p - _chase_dir * 58.0 + up * 24.0
	at.y = maxf(at.y, Terrain.height(at) + 12.0)
	cam.global_position = at
	cam.global_basis = Basis.looking_at(_chase_dir, up)


## 身體跟著視線動：往側下方看就探出艙外，往後看就撐起身體越過椅背
func _lean_to(d: Vector3, real: float) -> void:
	if _eye == Vector3.ZERO:
		_eye = _back_eye()
	var side := absf(d.x)
	if d.y > -0.1 or side < 0.2:
		_side_to = 0.0
	elif d.y < -0.16 and side > 0.3:
		_side_to = signf(d.x)
	var back := smoothstep(0.1, 0.5, d.z)
	var want := _back_eye() + Vector3(_side_to * 0.64, 0.16 * absf(_side_to), -0.1 * absf(_side_to)) * (1.0 - back)
	if sim.crew.focus and _side_to == 0.0 and d.z < -0.8 and absf(d.x) < 0.3 and d.y < 0.12:      # 被燕子的頭擋住：歪頭從旁邊看過去
		want += Vector3(0.34 if d.x >= 0.0 else -0.34, 0.14, 0.0)
	want += Vector3(signf(d.x) * 0.42 * smoothstep(0.25, 0.6, side), 0.62, 0.1) * back
	_eye = _eye.lerp(want, 1.0 - exp(-7.0 * real))


## 機外短鏡頭：擊落王牌、硬把飛機拉回來的瞬間。玩家手上有事或有飛彈來就不演
func hero(secs: float) -> void:
	var m := sim.incoming(subject)
	if not back_seat or third or sim.rush != BattleSim.Rush.NONE or _hero_cd > 0.0 or _idle_t < 1.5 or sim.crew.trigger or sim.crew.arm == SeatOps.Arm.LASER or m and sim._time_to_hit(m) < secs + 1.5:
		return
	_hero_t = secs
	_hero_cd = 28.0
	_hero_side = 1.0 if randf() < 0.5 else -1.0


func _hero_shot(p: Vector3, real: float) -> void:
	var flat := Vector3(subject.track.x, subject.track.y * 0.5, subject.track.z).normalized()
	var right := flat.cross(Vector3.UP).normalized()
	var from := p - flat * 33.0 + right * _hero_side * (9.0 + _hero_t * 3.0) + Vector3.UP * 7.0
	cam.global_position = from
	cam.global_basis = Basis.looking_at(from.direction_to(p + flat * 8.0), Vector3.UP)
	cam.fov = 58.0
	_apply_shake(real)


## 正在演出或正在湊近螢幕，這時不畫準星
func busy() -> bool:
	return back_seat and (shot == Shot.HERO or shot == Shot.COCKPIT and _dive > 0.15)


func handle(e: Dictionary) -> void:
	if back_seat and e.type != "down":
		if e.type == "last_stand" and e.who == subject:
			_hero_cd = 0.0
			hero(1.8)
		elif e.type in ["kill", "kill_multi"] and e.who == subject and e.get("target") and BattleSim.is_ace(e.target):
			hero(1.7)
		return
	match e.type:
		"down":
			if e.who == subject:
				_spot = e.pos
				_begin(Shot.WRECK)
		"launch", "rifle":
			# 導播：偶爾跟著飛彈飛出去
			if mode == Mode.DIRECTOR and e.who == subject and _shot_t > 2.0 and not e.who.in_danger() and randf() < 0.55:
				_missile = sim.missiles[-1]
				_begin(Shot.MISSILE)
		"salvo":              # 飛彈齊射：鏡頭跟著其中一枚飛過去
			if mode == Mode.DIRECTOR:
				_missile = e.missile
				_begin(Shot.MISSILE)
		"stunt", "maneuver":  # 把起因和動作拍在同一個畫面
			var good: bool = e.type == "stunt" or randf() < 0.5
			var mine: bool = e.who.team == 0 or BattleSim.is_ace(e.who)
			if mode == Mode.DIRECTOR and good and mine and e.who.why != "" and shot not in [Shot.WRECK, Shot.STUNT] and _shot_t > 2.0 \
					and sim.time - _last_stunt > (6.0 if e.type == "stunt" else 14.0) and (follow == null or e.who == follow):
				_last_stunt = sim.time
				subject = e.who
				_cause = e.who.why_foe
				_cause_m = e.who.why_missile
				_begin(Shot.STUNT)
				why = e.who.why
				outcome = ""
				cause_at = _cause_m.pos if _cause_m else _cause.pos
				# 從兩者連線的側面拍；鏡位一開始就定好，途中不換邊，才看得懂誰在追誰
				var line := cause_at.direction_to(subject.pos)
				_cut_side = line.cross(Vector3.UP).normalized() * _side
				if _cut_side.length() < 0.5:
					_cut_side = Vector3.RIGHT
		"kill", "kill_multi":
			if mode == Mode.DIRECTOR and follow == null and e.who.team == 0 and shot != Shot.WRECK \
					and _shot_t > 2.0 and not subject.in_danger():
				_focus_on(e.who)


func _focus_on(f: Fighter) -> void:
	if f != subject or shot == Shot.WRECK:
		subject = f
		_begin(_choose_shot())


func _begin(s: Shot) -> void:
	shot = s
	_shot_t = 0.0
	_drag = Vector2.ZERO
	_side = 1.0 if randf() < 0.5 else -1.0
	_orbit = 0.0
	_miss_t = 0.0
	_snap = s != Shot.WRECK
	_gaze_t = 0.0
	head = Quaternion.IDENTITY
	_yaw = 0.0
	_pitch = 0.0
	_yaw_v = 0.0
	_pitch_v = 0.0
	_gaze = 0
	if s == Shot.FLYBY:
		# 架在航線前方，等飛機呼嘯而過
		_spot = subject.pos + subject.vel() * 1.5 + subject.basis.x * _side * 45.0 + Vector3.UP * 14.0
		_spot.y = maxf(_spot.y, Terrain.height(_spot) + 25.0)


func _choose_shot() -> Shot:
	if mode == Mode.COCKPIT:
		return Shot.COCKPIT
	if mode == Mode.CHASE:
		return Shot.DUEL
	if subject.threat and subject.threat.pos.distance_to(subject.pos) < 1500.0:
		return Shot.REAR if randf() < 0.7 else Shot.COCKPIT
	if subject.target and subject.target.pos.distance_to(subject.pos) < 1600.0:
		return Shot.DUEL
	var x := randf()
	if x < 0.45:
		return Shot.DUEL
	return Shot.SIDE if x < 0.75 else Shot.FLYBY


## 分數越高越值得拍
func _interest(f: Fighter) -> float:
	var s := randf() * 0.5
	if f.in_danger():
		s += 2.0
	if f.firing:
		s += 2.4
	if f.state == Fighter.State.STRIKE and f.goal and f.pos.distance_to(f.goal.pos) < 3200.0:
		s += 1.8
	if f.lock > 0.8:
		s += 1.0
	if f.target and f.target.pos.distance_to(f.pos) < 1500.0:
		s += 1.0
	if f.hp / f.max_hp < 0.35:
		s += 0.8
	return s


func _next_cut() -> void:
	if follow and follow.flying():
		subject = follow
	else:
		follow = null
		var best: Fighter
		var best_s := -1.0
		for f in sim.team_flying(0):
			var s := _interest(f)
			if s > best_s:
				best_s = s
				best = f
		if best == null:
			return
		subject = best
	_begin(_choose_shot())


## 目標甩掉了，或燃料用完自己掉下去
func _missile_missed() -> bool:
	if _missile.dead:
		return _missile.life <= 0.0
	return _missile.target == null and _missile.ground == null


func _should_cut() -> bool:
	match shot:
		Shot.WRECK: return _shot_t > 2.6
		Shot.STUNT: return not subject.flying() or _shot_t > 7.0 or _shot_t > 1.8 and subject.move == Fighter.Move.NONE and _shot_t > _orbit + 1.6
		Shot.MISSILE when _missile_missed():      # 沒打中就不用再看，留一瞬間看它擦身而過
			_miss_t += _dt
			return _miss_t > 0.3
		Shot.MISSILE: return _shot_t > 7.0 or (_missile.dead and _shot_t > _orbit + 0.9)
		Shot.FLYBY: return _shot_t > 3.2
	if not subject.flying():
		return true
	if mode != Mode.DIRECTOR:
		return false                # 追尾和座艙不會自己跳走
	match shot:
		Shot.SIDE: return _shot_t > 4.5
		Shot.REAR: return _shot_t > 3.0 and (subject.threat == null or _shot_t > 6.5)
		Shot.COCKPIT: return _shot_t > 5.0
	if _shot_t > 3.0 and subject.threat and subject.threat.pos.distance_to(subject.pos) < 1300.0:
		return true
	return _shot_t > 9.0 or (_shot_t > 5.0 and _interest(subject) < 0.8)


func update(dt: float, real: float, a: float) -> void:
	_dt = dt
	_shot_t += dt
	slow_t -= real
	_drag_idle += real
	if _drag_idle > 2.0:
		_drag = _drag.lerp(Vector2.ZERO, 1.0 - exp(-3.0 * real))
	if back_seat and subject.flying():
		shot = Shot.POD if sim.crew.arm == SeatOps.Arm.LASER and not sim.crew.climbing and sim.qte.is_empty() and _dive >= 1.0 else Shot.HERO if _hero_t > 0.0 else Shot.COCKPIT
	elif _should_cut() and not back_seat:
		_next_cut()
	var p := view.pose(subject, a)
	match shot:
		Shot.WRECK:
			_look(cam.global_position.direction_to(_spot), 4.0 * real)
			_place(cam.global_position, _axis, 50.0, real)
		Shot.COCKPIT, Shot.POD, Shot.HERO when back_seat:
			_seat_shot(p, dt, real, a)
		Shot.COCKPIT:
			_cockpit(p, dt, real, a)
		Shot.FLYBY:
			_look(_spot.direction_to(p), 1.0)
			_place(_spot, _axis, clampf(5000.0 / maxf(_spot.distance_to(p), 90.0), 14.0, 58.0), real)
		Shot.MISSILE:
			_missile_shot(real, a)
		Shot.SIDE:
			_orbit += dt * 0.22 * _side
			var dir := -subject.fwd().rotated(Vector3.UP, PI + (0.9 + _orbit) * _side)
			_look(Vector3(dir.x, -0.12, dir.z).normalized(), 3.0 * dt)
			_follow_cam(p, 72.0, 2.0, 56.0, real)
		Shot.STUNT:
			_stunt_shot(p, dt, real, a)
		Shot.REAR:
			# 從主角前方往回看：主角在前景，咬尾的敵機在後面
			var to := -subject.fwd()
			if subject.threat:
				to = p.direction_to(view.pose(subject.threat, a))
			_look(to, 4.0 * dt)
			_follow_cam(p, 66.0, 13.0, 54.0, real)
		_:
			var want := subject.path()
			var t := subject.target
			var duel := false
			if subject.state == Fighter.State.STRIKE and subject.goal and subject.egress_t <= 0.0:
				want = want.slerp(p.direction_to(subject.goal.pos), 0.6).normalized()
			elif t and t.flying():
				var d := t.pos.distance_to(subject.pos)
				# 導播模式完全跟著對手走；追尾模式只偏一部分，保留駕駛感
				var pull := (0.97 if d < 2600.0 else 0.7) if mode == Mode.DIRECTOR else (0.72 if sim.new_chase else 0.4)
				var to_t := p.direction_to(view.pose(t, a))
				duel = sim.new_chase and d < 3500.0 and want.angle_to(to_t) < 2.0
				if want.dot(to_t) > -0.95:
					want = want.slerp(to_t, pull).normalized()
			_look(want, (3.4 if duel else (2.4 if mode == Mode.DIRECTOR else 4.0)) * dt)
			# 過肩鏡位：自己在側下方，中間留給對手
			_shoulder = lerpf(_shoulder, 1.0 if duel else 0.0, 1.0 - exp(-3.0 * real))
			_follow_cam(p, 60.0 + clampf(subject.speed - 300.0, 0.0, 250.0) * 0.09 + _shoulder * 16.0, 13.0 + _shoulder * 8.0,
				56.0 + clampf((subject.speed - 250.0) / 300.0, 0.0, 1.0) * 18.0, real)


## 起因和主角同框：近的時候從側面拍全景，遠的時候主角在前景、起因在後方
func _stunt_shot(p: Vector3, dt: float, real: float, a: float) -> void:
	if subject.move != Fighter.Move.NONE:
		_orbit = _shot_t
	if _cause_m and not _cause_m.dead:
		cause_at = view.missile_pos(_cause_m, a)
	elif _cause and _cause.flying():
		cause_at = view.pose(_cause, a)
	if outcome == "":
		if _cause_m and (_cause_m.dead or _cause_m.target != subject):
			outcome = "甩開了！" if subject.hp > 0.0 else ""
		elif _cause and not _cause.flying():
			outcome = "擊落！"
		elif _cause and _shot_t > 1.0 and subject.fwd().dot(p.direction_to(cause_at)) > 0.75 and _cause.fwd().dot(cause_at.direction_to(p)) < 0.2:
			outcome = "攻守互換，換他被咬住"
	var gap := p.distance_to(cause_at)
	if gap < 750.0:
		var mid := p.lerp(cause_at, 0.42)
		var from := mid + _cut_side * clampf(gap * 0.95, 95.0, 640.0) + Vector3.UP * (24.0 + gap * 0.16)
		from.y = maxf(from.y, Terrain.height(from) + 20.0)
		_look(from.direction_to(mid), 5.0 * real)
		_place(from, _axis, 58.0, real)
	else:                             # 太遠：越過主角的肩膀看向起因
		var to := p.direction_to(cause_at)
		var from := p - to * 85.0 + _cut_side * 40.0 + Vector3.UP * 24.0
		from.y = maxf(from.y, Terrain.height(from) + 20.0)
		_look(from.direction_to(p.lerp(cause_at, 0.3)), 5.0 * real)
		_place(from, _axis, 50.0, real)


## 特技鏡頭前兩秒放慢，讓人看清楚來龍去脈；王牌時刻時間幾乎停住
func pace() -> float:
	if back_seat:
		return 0.16 if not sim.qte.is_empty() else 0.6 if sim.rush == BattleSim.Rush.CLIMB else 0.5 if slow_t > 0.0 else 1.0
	if shot != Shot.STUNT or mode != Mode.DIRECTOR:
		return 1.0
	return lerpf(0.4, 1.0, smoothstep(1.0, 2.2, _shot_t))


func _look(dir: Vector3, k: float) -> void:
	if _snap:
		_axis = dir
		_snap = false
	elif _axis.dot(dir) > -0.98:
		_axis = _axis.slerp(dir, 1.0 - exp(-k)).normalized()
	else:
		_axis = _axis.rotated(Vector3.UP, k)
	# 避免正上正下造成畫面翻轉
	_axis.y = clampf(_axis.y, -0.9, 0.9)
	_axis = _axis.normalized()


func _follow_cam(p: Vector3, dist: float, lift: float, fov: float, real: float) -> void:
	var dir := _axis.rotated(Vector3.UP, _drag.x)
	dir = dir.rotated(dir.cross(Vector3.UP).normalized(), clampf(_drag.y, -1.0, 1.0))
	if absf(dir.y) > 0.95:
		dir.y = 0.95 * signf(dir.y)
		dir = dir.normalized()
	var at := p - dir * dist + Vector3.UP * lift
	if shot == Shot.DUEL:
		at += dir.cross(Vector3.UP).normalized() * _side * 15.0 * _shoulder
	at.y = maxf(at.y, Terrain.height(at) + 15.0)
	_place(at, dir, fov, real)


## 導播鏡頭保持水平線，只有追尾模式會輕微跟著傾斜
func _place(at: Vector3, dir: Vector3, fov: float, real: float) -> void:
	var up := Vector3.UP
	if mode == Mode.CHASE and shot == Shot.DUEL:
		up = Vector3.UP.lerp(subject.basis.y, 0.3).normalized()
	cam.global_position = at
	cam.global_basis = Basis.looking_at(dir, up)
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-4.0 * real))
	_apply_shake(real)


func _apply_shake(real: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - real * 2.2)
		cam.rotate_object_local(Vector3.RIGHT, randf_range(-1, 1) * _shake * 0.018)
		cam.rotate_object_local(Vector3.UP, randf_range(-1, 1) * _shake * 0.018)


func _missile_shot(real: float, a: float) -> void:
	if _missile.dead:
		if _orbit == 0.0:
			_orbit = _shot_t        # 記下爆炸時刻，停留看結果
		_place(cam.global_position, _axis, 45.0, real)
		return
	var p := view.missile_pos(_missile, a)
	var dir := _missile.dir
	if _missile.ground:
		dir = p.direction_to(_missile.ground.pos)
	elif _missile.target:
		dir = p.direction_to(view.pose(_missile.target, a))
	_look(dir, 6.0 * real)
	_place(p - _axis * 42.0 + Vector3.UP * 7.0, _axis, 50.0, real)


# ---------------------------------------------------------------- 第一人稱

func _cockpit(p: Vector3, dt: float, real: float, a: float) -> void:
	var body := view.plane_basis(subject, a)
	_gaze_t -= dt
	if _gaze_t <= 0.0 or not _gaze_valid():
		_pick_gaze()
	var dir := Vector3.FORWARD
	var at := Vector3.ZERO
	match _gaze:
		1, 2: at = view.pose(_gaze_who, a)
		3: at = view.missile_pos(sim.incoming(subject), a)
		4: at = subject.goal.pos
	if _gaze > 0:
		dir = body.inverse() * p.direction_to(at)
	# 目標在頭頂附近時左右方向沒有意義，維持原本的轉向，免得來回甩
	var yaw := _yaw
	if Vector2(dir.x, dir.z).length() > 0.3:
		yaw = atan2(-dir.x, -dir.z)
		if absf(yaw) > 2.0 and signf(yaw) != signf(_yaw) and absf(_yaw) > 0.8:
			yaw = HEAD_YAW * signf(_yaw)          # 正後方：留在原來那一側，不要繞過去
	var reach := 2.05 if back_seat else HEAD_YAW
	yaw = clampf(yaw + _drag.x, -reach, reach)
	var pitch := clampf(asin(clampf(dir.y, -1.0, 1.0)) + _drag.y, -0.45, 1.25)
	# 臨界阻尼彈簧：起步和停下都平順
	var w := float(HEAD_SPEED.get(subject.persona, 5.0)) * 1.7
	var h := minf(real, 0.05)
	_yaw_v += ((yaw - _yaw) * w * w - 2.0 * w * _yaw_v) * h
	_pitch_v += ((pitch - _pitch) * w * w - 2.0 * w * _pitch_v) * h
	_yaw_v = clampf(_yaw_v, -7.0, 7.0)
	_yaw = clampf(_yaw + _yaw_v * h, -HEAD_YAW, HEAD_YAW)
	_pitch = clampf(_pitch + _pitch_v * h, -0.45, 1.25)
	head = Quaternion(Vector3.UP, _yaw) * Quaternion(Vector3.RIGHT, _pitch)
	# 往後看時身體逐漸向側邊傾，避開座椅頭枕
	var lean := Vector3(-signf(_yaw) * 0.26 * smoothstep(0.9, 2.1, absf(_yaw)), 0, 0)
	var g := clampf(-subject.accel / 60.0, 0.0, 1.0)
	var eye: Vector3 = (_back_eye() if back_seat else PlaneMeshBuilder.EYE) + lean + Vector3.DOWN * 0.03 * g
	cam.global_position = p + body * (eye * BattleView.PLANE_SCALE)
	cam.global_basis = body * Basis(head)
	cam.fov = lerpf(cam.fov, 66.0, 1.0 - exp(-6.0 * real))
	if subject.firing:
		_shake = maxf(_shake, 0.12)
	_apply_shake(real)


## 後座眼睛的位置；座機模型有雙座時用模型給的值
func _back_eye() -> Vector3:
	return (PlaneMeshBuilder as GDScript).get_script_constant_map().get("EYE_BACK", PlaneMeshBuilder.EYE)


func _gaze_valid() -> bool:
	match _gaze:
		1, 2: return _gaze_who != null and _gaze_who.flying()
		3: return sim.incoming(subject) != null
		4: return subject.goal != null and subject.state == Fighter.State.STRIKE
	return true


func _pick_gaze() -> void:
	var options: Array[Vector2] = [Vector2(0, 0.7)]       # (看哪裡, 權重)
	if sim.incoming(subject):
		options.append(Vector2(3, 5.0))
	if subject.threat:
		options.append(Vector2(2, 2.2))
	if subject.target and subject.target.flying():
		options.append(Vector2(1, 6.0 if subject.firing or subject.lock > 0.5 else 2.6))
	if subject.goal and subject.state == Fighter.State.STRIKE:
		options.append(Vector2(4, 2.0))
	var total := 0.0
	for o in options:
		total += o.y
	var x := randf() * total
	for o in options:
		x -= o.y
		if x <= 0.0:
			_gaze = int(o.x)
			_gaze_who = subject.target if _gaze == 1 else (subject.threat if _gaze == 2 else null)
			break
	# 菜鳥東張西望，老鳥看得穩
	var calm: float = 0.6 if subject.persona == "rookie" else 1.0
	_gaze_t = randf_range(1.0, 2.6) * calm * (0.6 if _gaze == 0 else 1.0)
	gazing_at = ["前方", "目標", "六點鐘", "飛彈", "機場"][_gaze]
