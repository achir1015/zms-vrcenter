class_name QuizPage
extends PanelContainer
## 學科測驗區：照顧服務員學科題庫（887 題文字題＋解說），可選單元與題數，作答後立即看解說。

var qs: Array = []
var i := 0
var score := 0
var unit_code := ""
var _body: VBoxContainer
var _bar: ProgressBar


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 26))
	var v := Ui.vbox(self, 12)
	Ui.header(v, "學科測驗區", "照顧服務員學科題庫＋解說")
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 26
	_bar.show_percentage = false
	v.add_child(_bar)
	var sc := Ui.scroll(v)
	_body = Ui.vbox(sc, 12)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu.call_deferred()


func _menu() -> void:
	_bar.value = 0
	Ui.clear(_body)
	var bank: Dictionary = App.main.quiz_bank
	var all: Array = bank.get("questions", [])
	Ui.label(_body, "題庫共 %d 題。選擇範圍，開始測驗：" % all.size(), 28, Ui.INK, true)
	var g := GridContainer.new()
	g.columns = 3
	_body.add_child(g)
	var b0 := Ui.button(g, "全部單元", _start.bind("", 20), 24, Ui.WARM)
	b0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var units: Dictionary = bank.get("units", {})
	for code in units:
		var n := all.filter(func(q): return q.u == code).size()
		if n == 0:
			continue
		var b := Ui.button(g, "%s（%d）" % [units[code], n], _start.bind(code, 10), 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.label(_body, "全部單元每次 20 題，單一單元每次 10 題；選項順序每次會打亂。", 22, Ui.MUTED, true)


func _start(code: String, n: int) -> void:
	unit_code = code
	var all: Array = App.main.quiz_bank.get("questions", [])
	var pool := all.filter(func(q): return code == "" or q.u == code)
	pool.shuffle()
	qs = []
	for q in pool.slice(0, n):
		var order := [0, 1, 2, 3]
		order.shuffle()
		qs.append({"q": q.q, "o": order.map(func(k): return q.o[k]), "a": order.find(int(q.a) - 1), "e": q.e})
	i = 0
	score = 0
	_show()


func _show() -> void:
	Ui.clear(_body)
	_bar.max_value = qs.size()
	_bar.value = i
	if i >= qs.size():
		var pct := int(round(100.0 * score / maxf(qs.size(), 1)))
		Ui.label(_body, "測驗完成！", 42, Ui.OK)
		Ui.label(_body, "答對 %d／%d　得分 %d" % [score, qs.size(), pct], 36, Ui.INK)
		Ui.label(_body, "（學科測驗 60 分及格）" if pct >= 60 else "再加油！可以先到各單元複習。", 26, Ui.MUTED)
		App.record("quiz", "學科測驗 %d 題" % qs.size(), score, qs.size())
		Snd.play("chime")
		Ui.button(_body, "再測一次", _menu, 30)
		return
	var q: Dictionary = qs[i]
	Ui.label(_body, "第 %d／%d 題" % [i + 1, qs.size()], 26, Ui.TEAL)
	Ui.label(_body, str(q.q), 30, Ui.INK, true)
	for k in 4:
		var b := Ui.button(_body, "(%d) %s" % [k + 1, q.o[k]], _answer.bind(k), 26, Color(0.22, 0.36, 0.42))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		b.custom_minimum_size.y = 64


func _answer(k: int) -> void:
	var q: Dictionary = qs[i]
	var ok := k == int(q.a)
	if ok:
		score += 1
	Snd.play("success" if ok else "fail")
	Ui.clear(_body)
	Ui.label(_body, "✔ 答對了！" if ok else "✘ 答錯了", 38, Ui.OK if ok else Ui.BAD)
	Ui.label(_body, str(q.q), 26, Ui.INK, true)
	Ui.label(_body, "正確答案：(%d) %s" % [int(q.a) + 1, q.o[int(q.a)]], 28, Ui.OK, true)
	if str(q.e) != "":
		Ui.label(_body, "解說：" + str(q.e), 24, Ui.MUTED, true)
	i += 1
	Ui.button(_body, "下一題 ▶" if i < qs.size() else "看成績", _show, 30)
