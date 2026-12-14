class_name LoungePage
extends PanelContainer
## 休息空間區：放鬆呼吸練習（吸氣 4 秒、停 4 秒、吐氣 6 秒）＋照顧小知識。

var running := false
var t := 0.0
var _circle: Control
var _phase: Label
var _tip: Label
var _btn: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Color(0.95, 0.97, 0.95), 0, 24))
	var v := Ui.vbox(self, 10)
	Ui.header(v, "休息一下", "跟著圓圈慢慢呼吸")
	_circle = Control.new()
	_circle.custom_minimum_size = Vector2(0, 250)
	_circle.draw.connect(_draw_circle)
	v.add_child(_circle)
	_phase = Ui.label(v, "按下開始", 34, Ui.TEAL)
	_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn = Ui.button(v, "開始呼吸練習", _toggle, 30)
	_tip = Ui.label(v, "", 22, Ui.MUTED, true)
	_tip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	Ui.button(v, "換一則照顧小知識", _new_tip, 24)
	_new_tip.call_deferred()


func _toggle() -> void:
	running = not running
	t = 0.0
	_btn.text = "停止" if running else "開始呼吸練習"
	if not running:
		_phase.text = "按下開始"


func _new_tip() -> void:
	var qs: Array = App.main.quiz_bank.get("questions", [])
	if qs.is_empty():
		return
	var q: Dictionary = qs[randi() % qs.size()]
	var e := str(q.get("e", ""))
	_tip.text = "照顧小知識：" + (e if e != "" else str(q.q))


func _process(dt: float) -> void:
	if running:
		t = fmod(t + dt, 14.0)
		if t < 4.0:
			_phase.text = "吸氣… %d" % (4 - int(t))
		elif t < 8.0:
			_phase.text = "停住… %d" % (8 - int(t))
		else:
			_phase.text = "慢慢吐氣… %d" % (14 - int(t))
	_circle.queue_redraw()


func _draw_circle() -> void:
	var r := 60.0
	if running:
		if t < 4.0:
			r = lerpf(60.0, 115.0, t / 4.0)
		elif t < 8.0:
			r = 115.0
		else:
			r = lerpf(115.0, 60.0, (t - 8.0) / 6.0)
	var c := _circle.size * 0.5
	_circle.draw_circle(c, r + 8.0, Color(0.6, 0.82, 0.78, 0.35))
	_circle.draw_circle(c, r, Color(0.3, 0.66, 0.62))
