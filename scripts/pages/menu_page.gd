class_name MenuPage
extends PanelContainer
## 主選單：地點導覽、語音導覽、設定、程式更新、關於。電腦模式在右側抽屜，VR 模式浮在眼前。

var _body: VBoxContainer
var _upd: Label
var _upd_btn: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 22))
	var v := Ui.vbox(self, 10)
	var top := Ui.hbox(v)
	Ui.label(top, "主選單", 38, Ui.INK)
	Ui.spacer(top)
	Ui.button(top, "✕ 關閉", func(): App.main.toggle_menu(false), 24, Color(0.45, 0.48, 0.5))
	var tabs := Ui.hbox(v, 8)
	for t in [["go", "地點"], ["set", "設定"], ["upd", "更新"], ["about", "關於"]]:
		Ui.button(tabs, t[1], _show.bind(t[0]), 24).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := Ui.scroll(v)
	_body = Ui.vbox(sc, 10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Updater.checked.connect(_on_checked)
	Updater.failed.connect(func(m): if _upd: _upd.text = m)
	Updater.progress.connect(func(r, t): if _upd: _upd.text = "%s（%d%%）" % [t, int(r * 100)])
	_show.call_deferred("go")


func _show(tab: String) -> void:
	Ui.clear(_body)
	_upd = null
	match tab:
		"go": _go()
		"set": _settings()
		"upd": _update()
		"about": _about()


func _go() -> void:
	Ui.button(_body, "▶ 語音導覽（帶你逛一圈）", func(): App.main.toggle_menu(false); App.main.start_tour(), 28, Ui.WARM)
	for f in 3:
		Ui.label(_body, Lay.FLOORS[f], 28, Ui.TEAL)
		var g := GridContainer.new()
		g.columns = 2
		_body.add_child(g)
		for id in Lay.SPOTS:
			var s: Dictionary = Lay.SPOTS[id]
			if int(s.floor) != f:
				continue
			var b := Ui.button(g, s.name, func(): App.main.toggle_menu(false); App.main.go_spot(id), 24)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _row(label: String) -> HBoxContainer:
	var h := Ui.hbox(_body)
	var l := Ui.label(h, label, 24)
	l.custom_minimum_size.x = 260
	return h


func _slider(label: String, a: float, b: float, step: float, key: String) -> void:
	var h := _row(label)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = step
	s.value = float(App.settings[key])
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.y = 40
	var val := Ui.label(h, "%.2f" % s.value, 22, Ui.MUTED)
	s.value_changed.connect(func(x):
		App.settings[key] = x
		val.text = "%.2f" % x
		App.save())
	h.add_child(s)
	h.move_child(val, -1)


func _toggle(label: String, key: String) -> void:
	var h := _row(label)
	var cb := CheckButton.new()
	cb.button_pressed = bool(App.settings[key])
	cb.toggled.connect(func(on):
		App.settings[key] = on
		App.save())
	h.add_child(cb)


func _settings() -> void:
	_slider("音量", 0.0, 1.0, 0.05, "volume")
	_slider("音樂音量", 0.0, 1.0, 0.05, "music_volume")
	_toggle("公共空間背景音樂", "bgm_on")
	_slider("背景音樂音量", 0.0, 1.0, 0.05, "bgm_volume")
	_toggle("允許分享畫面給管理電腦" + ("（Quest 測試中）" if App.is_mobile() else ""), "share_on")
	_toggle("真人語音", "voice_on")
	_toggle("顯示字幕", "subtitles")
	_toggle("眼控點選（VR）", "gaze_click")
	_slider("眼控停留秒數", 0.6, 2.5, 0.1, "dwell")
	_slider("移動速度", 1.0, 4.0, 0.1, "move_speed")
	_slider("快速轉向角度", 15.0, 90.0, 15.0, "snap_turn")
	_toggle("臉部／眨眼用模擬資料", "sim_face")
	Ui.label(_body, "沒有 Quest Pro 時，可開啟「模擬資料」在三樓感測實驗室測試眨眼與表情。", 20, Ui.MUTED, true)


func _update() -> void:
	Ui.label(_body, "目前版本：%s（%s）" % [Updater.current_version(), Updater.platform_name()], 26)
	_upd = Ui.label(_body, "按下按鈕檢查是否有新版本。", 24, Ui.MUTED, true)
	Ui.button(_body, "檢查更新", func(): _upd.text = "檢查中…"; Updater.check(), 28)
	_upd_btn = Ui.button(_body, "立即更新", func(): Updater.apply_update(), 28, Ui.WARM)
	_upd_btn.visible = Updater.has_update
	if Updater.has_update:
		_upd.text = "有新版本 %s\n%s" % [Updater.latest, Updater.notes]


func _on_checked(has: bool, latest: String, notes: String) -> void:
	if _upd == null:
		return
	_upd.text = ("有新版本 %s\n%s" % [latest, notes]) if has else "已是最新版本（%s）。" % latest
	if _upd_btn:
		_upd_btn.visible = has


func _about() -> void:
	Ui.label(_body, App.APP_NAME, 34, Ui.INK)
	Ui.label(_body, "版本 " + App.APP_VERSION, 24, Ui.MUTED)
	Ui.label(_body, App.CREDIT, 24, Ui.INK)
	Ui.label(_body, "為長期照顧服務人員設計的 VR 學習中心。支援 Meta Quest Pro：手把雷射、搖桿移動、瞬移、眼動追蹤（眼控點選、眼動反應遊戲）、臉部表情與眨眼偵測（概念參考 metaface-utilities，MIT）。", 22, Ui.INK, true)
	Ui.label(_body, "目前模式：" + ("VR 頭戴裝置" if App.xr else "電腦模式（W A S D 走動、右鍵拖曳轉頭、左鍵點選或瞬移）"), 22, Ui.TEAL, true)
	Ui.label(_body, "天空與材質：Poly Haven（CC0）。照護影片：資料助秘長照服務員技術士 CAI。題庫：資料助秘照顧服務員學科測驗。", 20, Ui.MUTED, true)
	if not App.xr and not OS.has_feature("web"):
		Ui.button(_body, "離開程式", func(): get_tree().quit(), 26, Ui.BAD)
