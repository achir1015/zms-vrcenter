class_name MediaPage
extends PanelContainer
## 護理影音學習教室：8 支寫實 AI 照護影片（技術士 CAI），可跳段落，看完做 5 題測驗。

var unit: Dictionary = {}
var _body: VBoxContainer
var _title: Label
var _q := 0
var _score := 0


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 24))
	var v := Ui.vbox(self, 10)
	Ui.header(v, "護理影音學習教室", "寫實照護故事影片＋影片後測驗")
	_title = Ui.label(v, "", 28, Ui.TEAL, true)
	var sc := Ui.scroll(v)
	_body = Ui.vbox(sc, 10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu.call_deferred()


func _scr() -> VideoScreen:
	return App.main.rooms.screens.get("media_screen")


func _menu() -> void:
	_title.text = "選一支影片開始學習"
	Ui.clear(_body)
	for u in App.main.skill_units:
		var b := Ui.button(_body, "▶ %s　%s\n　「%s」約 %d 分鐘" % [u.id, u.title, u.story, int(float(u.duration) / 60.0 + 0.5)], play_unit.bind(u), 24, Color(0.2, 0.35, 0.42))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT


func play_unit(u: Dictionary) -> void:
	unit = u
	_scr().play(u.video, "%s　%s" % [u.id, u.title])
	_title.text = "%s　%s" % [u.id, u.title]
	Ui.clear(_body)
	Ui.label(_body, str(u.summary), 24, Ui.INK, true)
	var h := Ui.hbox(_body)
	Ui.button(h, "⏯ 暫停／繼續", func(): _scr().toggle_pause(), 26)
	Ui.button(h, "⏹ 停止", func(): _scr().stop(), 26, Color(0.45, 0.48, 0.5))
	Ui.label(_body, "段落（點一下跳到該段）", 24, Ui.MUTED)
	var g := GridContainer.new()
	g.columns = 5
	_body.add_child(g)
	var scenes: Array = u.get("scenes", [])
	for i in scenes.size():
		Ui.button(g, "第%d段" % (i + 1), func(): _scr().seek(float(scenes[i])), 22, Color(0.3, 0.42, 0.48))
	Ui.button(_body, "✍ 看完了，做 5 題測驗", _quiz_start, 28, Ui.WARM)
	Ui.button(_body, "← 回影片列表", _menu, 24, Color(0.45, 0.48, 0.5))


func _quiz_start() -> void:
	_q = 0
	_score = 0
	_quiz_show()


func _quiz_show() -> void:
	var qs: Array = unit.quiz
	Ui.clear(_body)
	if _q >= qs.size():
		Ui.label(_body, "測驗完成：答對 %d／%d" % [_score, qs.size()], 34, Ui.OK)
		App.record("media", "%s 影片測驗" % unit.title, _score, qs.size())
		Snd.play("chime")
		Ui.button(_body, "← 回影片列表", _menu, 26)
		return
	var q: Dictionary = qs[_q]
	var multi := str(q.get("type", "single")) == "multi"
	Ui.label(_body, "第 %d／%d 題%s" % [_q + 1, qs.size(), "（複選）" if multi else ""], 26, Ui.TEAL)
	Ui.label(_body, str(q.q), 28, Ui.INK, true)
	var picked := {}
	var opts: Array = q.options
	var btns := []
	for i in opts.size():
		var b := Ui.button(_body, "%s. %s" % ["ABCD"[i], opts[i]], func(): pass, 24, Color(0.22, 0.36, 0.42))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		b.toggle_mode = multi
		btns.append(b)
		if multi:
			b.toggled.connect(func(on): picked[i] = on)
		else:
			b.pressed.connect(func(): _check([i], q))
	if multi:
		Ui.button(_body, "送出答案", func():
			var sel := []
			for k in picked:
				if picked[k]:
					sel.append(k)
			sel.sort()
			_check(sel, q), 26, Ui.WARM)


func _check(sel: Array, q: Dictionary) -> void:
	var ans: Array = q.answer.duplicate()
	ans.sort()
	var ok := sel == ans
	if ok:
		_score += 1
	Snd.play("success" if ok else "fail")
	Ui.clear(_body)
	Ui.label(_body, "答對了！" if ok else "答錯了", 34, Ui.OK if ok else Ui.BAD)
	var right := []
	for a in ans:
		right.append("ABCD"[int(a)] + ". " + str(q.options[int(a)]))
	Ui.label(_body, "正確答案：" + "；".join(right), 24, Ui.INK, true)
	Ui.label(_body, str(q.get("explain", "")), 24, Ui.MUTED, true)
	_q += 1
	Ui.button(_body, "下一題 ▶", _quiz_show, 28)
