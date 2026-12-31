extends SceneTree
## 跑分 App 的自動檢查：縮短時間跑完整個流程並截圖。
## godot -s tests/bench_test.gd -- <輸出資料夾>

func _initialize() -> void:
	var bad := 0
	var font: Font = load("res://assets/fonts/NotoSansTC-subset.ttf")
	var missing := ""
	for ch in FileAccess.get_file_as_string("res://scripts/bench.gd"):
		if ch.unicode_at(0) > 0x2000 and not font.has_char(ch.unicode_at(0)) and ch not in missing:
			missing += ch
	print("原始碼裡字型沒有的字（含註解）： ", missing)
	var app: Node = load("res://bench.tscn").instantiate()
	app.quick = true
	root.add_child(app)
	await _shot("bench_home")
	app._begin()
	while app._live or app._panel == null:
		await process_frame
	await process_frame
	await _shot("bench_result")
	print(app.text())
	bad += _check(app.results.size() == 4 and app.total() > 0, "四個戰場都有分數")
	bad += _check(app.probes.size() == 7 and app.probes.min() > 0.0, "逐項檢查都有數據")
	bad += _check(root.scaling_3d_scale == 1.0, "檢查後恢復原本畫質")
	app._begin_soak()
	while app.soak.size() < 10:
		await process_frame
	await process_frame
	await _shot("bench_soak")
	bad += _check("耐久每 30 秒" in app.text(), "耐久測試有結果")
	app._begin()
	await create_timer(0.3).timeout
	app._stop()
	bad += _check(app._panel != null and not app._live, "可以中途停止")
	quit(1 if bad else 0)


func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_cmdline_user_args()[0], name])


func _check(ok: bool, what: String) -> int:
	print("PASS " if ok else "FAIL ", what)
	return 0 if ok else 1
