class_name StepBoard
extends PanelContainer
## 病床上方的大看板：顯示目前步驟（大字，整間教室都看得到）。

var _t: Label
var _b: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Color(0.12, 0.22, 0.26), 0, 30))
	var v := Ui.vbox(self, 14)
	_t = Ui.label(v, "護理實作3D教室", 52, Color(1, 0.85, 0.4), true)
	_b = Ui.label(v, "", 40, Color.WHITE, true)


func show_text(t: String, body: String) -> void:
	_t.text = t
	_b.text = body
