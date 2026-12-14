class_name BlinkPage
extends PanelContainer
## Quest Pro 感測實驗室 ② 眨眼紀錄（Blink Logs）：閉眼／睜眼事件與眨眼時間（毫秒），可調整門檻。
## 眨眼可以當作「免手按鈕」：眼控使用者眨兩下＝確認（示範）。

var _closed_col: VBoxContainer
var _blink_col: VBoxContainer
var _count: Label
var _thr: Label
var _max: Label
var _last_n := -1
var _double: Label
var _last_blink := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Color(0.17, 0.18, 0.2), 0, 22))
	var v := Ui.vbox(self, 8)
	var t := Ui.label(v, "眨眼紀錄 Blink Logs", 36, Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count = Ui.label(v, "", 26, Color(1, 0.85, 0.4))
	_double = Ui.label(v, "快速眨兩下＝確認（免手操作示範）", 22, Color(0.75, 0.85, 0.9))
	var h := Ui.hbox(v, 10)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_closed_col = Ui.vbox(h, 4)
	_closed_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blink_col = Ui.vbox(h, 4)
	_blink_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thr = Ui.label(v, "", 22, Color(0.9, 0.9, 0.9))
	var s1 := _slider(v, 0.2, 0.9, float(Face.blink_params[0][1]), func(x):
		for p in Face.blink_params:
			p[1] = x)
	s1.name = "thr"
	_max = Ui.label(v, "", 22, Color(0.9, 0.9, 0.9))
	_slider(v, 0.2, 1.5, Face.max_closed, func(x): Face.max_closed = x)
	Face.blinked.connect(_on_blink)


func _slider(parent: Node, a: float, b: float, val: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = 0.05
	s.value = val
	s.custom_minimum_size.y = 36
	s.value_changed.connect(cb)
	parent.add_child(s)
	return s


func _on_blink(_ms: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_blink < 0.7:
		_double.text = "✔ 偵測到快速眨兩下（確認）"
		Snd.play("success", 0.5)
		_last_blink = 0.0
	else:
		_last_blink = now
		Snd.play("blink", 0.3)


func _process(_dt: float) -> void:
	_count.text = "眨眼次數：%d　　目前：%s" % [Face.blink_count, "閉眼" if Face.is_closed() else "睜眼"]
	_thr.text = "閉眼門檻（左右眼閉合）：%.2f" % float(Face.blink_params[0][1])
	_max.text = "眨眼最長閉眼時間：%.2f 秒" % Face.max_closed
	if Face.blink_log.size() == _last_n and _last_n >= 0:
		return
	_last_n = Face.blink_log.size()
	Ui.clear(_closed_col)
	Ui.clear(_blink_col)
	var n1 := 0
	var n2 := 0
	for e in Face.blink_log:
		if e.kind == "blink":
			if n2 < 10:
				Ui.label(_blink_col, "眨眼事件：%.1f 毫秒" % float(e.ms), 20, Color(0.55, 0.75, 1.0))
				n2 += 1
		elif n1 < 10:
			var closed: bool = e.kind == "closed"
			Ui.label(_closed_col, "閉眼事件" if closed else "睜眼事件", 20, Color(0.4, 0.9, 0.5) if closed else Color(1.0, 0.45, 0.45))
			n1 += 1
