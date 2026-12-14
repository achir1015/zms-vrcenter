class_name FaceDebugPage
extends PanelContainer
## Quest Pro 感測實驗室 ① 表情除錯器（Face Expression Debugger）：32 項臉部表情即時數值。

var bars: Array = []      # [[ft_name, ProgressBar, Label]]
var _src: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Color(0.17, 0.18, 0.2), 0, 22))
	var v := Ui.vbox(self, 8)
	var t := Ui.label(v, "表情除錯器 Face Expression Debugger", 34, Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_src = Ui.label(v, "", 22, Color(0.75, 0.85, 0.9), true)
	var h := Ui.hbox(v, 10)
	Ui.button(h, "切換：模擬資料／Quest Pro", func():
		App.settings.sim_face = not App.settings.sim_face
		App.save(), 22, Color(0.35, 0.3, 0.55))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 4)
	g.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(g)
	for e in Face.SHOWN:
		var row := Ui.hbox(g, 6)
		var l := Ui.label(row, e[1], 20, Color(0.9, 0.9, 0.9))
		l.custom_minimum_size.x = 190
		var pb := ProgressBar.new()
		pb.max_value = 1.0
		pb.step = 0.01
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(240, 22)
		row.add_child(pb)
		var val := Ui.label(row, "0.00", 18, Color(0.8, 0.8, 0.8))
		val.custom_minimum_size.x = 56
		bars.append([e[0], pb, val])


func _process(_dt: float) -> void:
	_src.text = "資料來源：" + Face.source_text()
	for b in bars:
		var w := Face.weight(b[0])
		(b[1] as ProgressBar).value = w
		(b[2] as Label).text = "%.2f" % w
