class_name LiftPage
extends PanelContainer
## 樓層面板（樓梯口）：直接到各樓層／各區域。


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Color(0.2, 0.22, 0.24), 0, 18))
	var v := Ui.vbox(self, 10)
	var t := Ui.label(v, "樓層導覽", 36, Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for f in [2, 1, 0]:
		var b := Ui.button(v, "%dF　%s" % [f + 1, Lay.FLOORS[f].substr(3)], App.main.go_spot.bind(Lay.FLOOR_SPOT[f]), 30)
		b.custom_minimum_size.y = 84
	Ui.button(v, "觀景台", App.main.go_spot.bind("balcony"), 26, Color(0.3, 0.45, 0.35))
	Ui.button(v, "主選單", func(): App.main.toggle_menu(), 26, Color(0.4, 0.42, 0.45))
