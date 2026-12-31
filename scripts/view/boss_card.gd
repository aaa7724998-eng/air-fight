class_name BossCard
extends Control
## 王牌登場名牌：斜切橫幅滑入，旁邊是座機的即時模型。約四秒後自己消失，不接收觸控。

const LIFE := 4.4
const SIZE := Vector2(800, 178)
const NATION_OF := {1: 0, 2: 2, 3: 3, 4: 4, 5: 5}

var _t := 0.0
var _nick := ""
var _line := ""
var _nation := ""
var _home := 0
var _tone := Color.WHITE
var _font: Font
var _shot := SubViewport.new()
var _plane := Node3D.new()


## id 是 Fighter.boss（1~5）
static func present(parent: Node, id: int) -> BossCard:
	var card := BossCard.new()
	card._fill(id)
	parent.add_child(card)
	return card


func _fill(id: int) -> void:
	var who: Dictionary = Campaign.BOSSES[NATION_OF[id]]
	_nick = who.nick
	_home = NATION_OF[id]
	_line = who.desc
	_nation = "%s　王牌飛行員" % Campaign.NATIONS[NATION_OF[id]].name
	var look: Array = PlaneMeshBuilder.BOSSES[10 + id]
	_tone = (look[6] as Color)
	_shot.size = Vector2i(420, 230)
	_shot.own_world_3d = true
	_shot.transparent_bg = true
	_shot.msaa_3d = Viewport.MSAA_2X
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.7, 0.82)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	_shot.add_child(we)
	for d: Array in [[Vector3(-38, 35, 0), 1.5, Color(1.0, 0.96, 0.9)], [Vector3(-10, -150, 0), 0.9, _tone]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = d[0]
		sun.light_energy = d[1]
		sun.light_color = d[2]
		_shot.add_child(sun)
	for mesh: Mesh in [PlaneMeshBuilder.build(true, _tone, false, 0, false, false, 10 + id), PlaneMeshBuilder.build_canopy()]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		_plane.add_child(mi)
	_shot.add_child(_plane)
	var cam := Camera3D.new()
	cam.fov = 29.0
	cam.position = Vector3(0, 13.0, 27.0)
	cam.rotation.x = -0.44
	_shot.add_child(cam)
	add_child(_shot)


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font = load("res://assets/fonts/NotoSansTC-subset.ttf")


func _process(dt: float) -> void:
	_t += dt
	_plane.rotation = Vector3(0.0, -2.05 - _t * 0.2, sin(_t * 0.9) * 0.2)
	queue_redraw()
	if _t > LIFE:
		queue_free()


func _draw() -> void:
	var come := 1.0 - pow(1.0 - clampf(_t / 0.45, 0.0, 1.0), 3.0)
	var go := pow(clampf((_t - LIFE + 0.45) / 0.45, 0.0, 1.0), 2.0)
	var show := come * (1.0 - go)
	if show <= 0.0:
		return
	var at := Vector2((size.x - SIZE.x) * 0.5 - (1.0 - come) * 240.0 + go * 240.0, 128.0)
	var cut := 46.0
	var w := SIZE.x
	var h := SIZE.y
	var band := PackedVector2Array([at + Vector2(cut, 0), at + Vector2(w, 0), at + Vector2(w - cut, h), at + Vector2(0, h)])
	var fade := PackedColorArray([Color(0.02, 0.035, 0.06, 0.94 * show), Color(0.02, 0.035, 0.06, 0.55 * show), Color(0.02, 0.035, 0.06, 0.35 * show), Color(0.02, 0.035, 0.06, 0.94 * show)])
	draw_polygon(band, fade)
	# 上下細邊與左側識別條
	var run := clampf((_t - 0.15) / 0.6, 0.0, 1.0)
	draw_line(at + Vector2(cut, 0), at + Vector2(lerpf(cut, w, run), 0), Color(_tone, 0.9 * show), 2.5, true)
	draw_line(at + Vector2(w - cut, h), at + Vector2(lerpf(w - cut, 0, run), h), Color(_tone, 0.9 * show), 2.5, true)
	draw_colored_polygon([at + Vector2(cut, 0), at + Vector2(cut + 13, 0), at + Vector2(13, h), at + Vector2(0, h)], Color(_tone, show))
	# 座機
	var sway := (1.0 - clampf((_t - 0.1) / 0.7, 0.0, 1.0)) * 70.0
	draw_texture_rect(_shot.get_texture(), Rect2(at + Vector2(w - 430 + sway, -26), Vector2(420, 230)), false, Color(1, 1, 1, show))
	# 文字
	var ink := clampf((_t - 0.25) / 0.35, 0.0, 1.0) * (1.0 - go)
	if ink > 0.5:
		Flag.draw(self, Rect2(at + Vector2(66, 22), Vector2(36, 24)), _home)
	draw_string(_font, at + Vector2(114, 42), _nation, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(_tone.lerp(Color.WHITE, 0.35), ink))
	draw_string_outline(_font, at + Vector2(54, 112), _nick, HORIZONTAL_ALIGNMENT_LEFT, -1, 66, 8, Color(0, 0, 0, 0.55 * ink))
	draw_string(_font, at + Vector2(54, 112), _nick, HORIZONTAL_ALIGNMENT_LEFT, -1, 66, Color(1, 1, 1, ink))
	draw_string(_font, at + Vector2(40, 153), _line, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(1, 1, 1, 0.85 * ink))
	# 掃過一道光
	var gleam := (_t - 0.5) / 0.55
	if gleam > 0.0 and gleam < 1.0:
		var x := lerpf(0.0, w - 40.0, gleam)
		draw_colored_polygon([at + Vector2(x + cut * (1.0 - x / w), 0), at + Vector2(x + 34 + cut * (1.0 - x / w), 0), at + Vector2(x + 34 - cut * x / w, h), at + Vector2(x - cut * x / w, h)], Color(1, 1, 1, 0.13 * (1.0 - gleam)))
